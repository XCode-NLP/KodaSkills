# Сеть, фоновые задачи и push-уведомления в iOS

Сетевой код iOS-приложения должен учитывать ограничения энергии, нестабильную связь, App Transport Security, фоновые лимиты и доставку push-уведомлений. Базовые сведения о `URLSession` и `async/await` — в навыке `koda-swift` ([сеть](../../koda-swift/references/networking.md), [конкурентность](../../koda-swift/references/concurrency.md)).

## Шаг 1. Настрой `URLSession`

- Используй `URLSessionConfiguration.default` для обычных запросов, `.ephemeral` для приватных сессий и `.background(withIdentifier:)` для загрузок, которые должны продолжиться в фоне.
- Задавай `timeoutIntervalForRequest`, `timeoutIntervalForResource`, `waitsForConnectivity` и `httpMaximumConnectionsPerHost` осознанно.
- Не создавай новую `URLSession` на каждый запрос: используй общий экземпляр или пул.
- В `async/await` отменяй задачи при уходе экрана (`Task` и `task` модификатор SwiftUI); обрабатывай `CancellationError` отдельно от сетевых ошибок.
- Проверяй HTTP-статус, `Content-Type`, размер ответа и схему URL; не доверяй данным сервера без валидации.
- Для повторов используй экспоненциальную задержку с джиттером и ограничением числа попыток; не повторяй неидемпотентные операции без ключа идемпотентности.

## Шаг 2. App Transport Security

По умолчанию ATS требует HTTPS с современным TLS. Не отключай его глобально:

- не задавай `NSAllowsArbitraryLoads = true` в релизе;
- исключения для конкретных доменов добавляй только при крайней необходимости и с обоснованием;
- проверяй `NSIncludesSubdomains`, если исключение должно распространяться на поддомены;
- для локальных разработческих серверов используй отдельную конфигурацию или `NSAllowsLocalNetworking`, не перенося её в продакшен;
- для доступа к локальной сети запроси разрешение и добавь `NSLocalNetworkUsageDescription`.

Закрепление сертификатов (certificate pinning) реализуй через `URLSessionDelegate` и `SecTrustEvaluateWithError`, но только если есть план ротации ключей и резервный сертификат. Без плана ротации pinning может сломать приложение после смены сертификата.

## Шаг 3. Фоновые загрузки

Для больших файлов и загрузок, которые должны пережить уход приложения в фон, используй background `URLSession`:

```swift
let configuration = URLSessionConfiguration.background(
    withIdentifier: "com.example.app.downloads",
)
configuration.sessionSendsLaunchEvents = true
configuration.isDiscretionary = false
let session = URLSession(configuration: configuration, delegate: delegate, delegateQueue: nil)
```

Правила:

- Обрабатывай события завершения в `URLSessionDelegate` и `application(_:handleEventsForBackgroundURLSession:completionHandler:)`; вызывай `completionHandler` после сохранения состояния.
- Не создавай новую background-сессию с тем же идентификатором, пока старая активна.
- Сохраняй `taskIdentifier` и метаданные, чтобы сопоставить завершённую загрузку с файлом.
- Проверяй свободное место и отменяй ненужные задачи.
- Для загрузок на сервер используй `uploadTask(with:fromFile:)` или потоковую загрузку, а не загрузку всего файла в память.

## Шаг 4. `BGTaskScheduler`

Для периодического обновления и обработки используй `BGTaskScheduler`:

```swift
BGTaskScheduler.shared.register(
    forTaskWithIdentifier: "com.example.app.refresh",
    using: nil,
) { task in
    guard let refreshTask = task as? BGAppRefreshTask else {
        task.setTaskCompleted(success: false)
        return
    }
    handleRefresh(refreshTask)
}

let request = BGAppRefreshTaskRequest(identifier: "com.example.app.refresh")
request.earliestBeginDate = Date(timeIntervalSinceNow: 15 * 60)
try BGTaskScheduler.shared.submit(request)
```

Правила:

- Идентификаторы задач объяви в `Info.plist` в `BGTaskSchedulerPermittedIdentifiers` и в `UIBackgroundModes` (`fetch`, `processing`).
- Планируй задачи при переходе в фон и после завершения предыдущей; не рассчитывай на точное время выполнения.
- Устанавливай expiration handler и завершай задачу через `setTaskCompleted(success:)` до истечения времени.
- Не выполняй в фоновой задаче бесконечную работу и не блокируй главный поток.
- Проверяй выполнение на реальном устройстве: симулятор не отражает реальные ограничения и расписание.

## Шаг 5. Push-уведомления

### Регистрация и разрешение

- Запроси разрешение через `UNUserNotificationCenter.requestAuthorization(options:)` в подходящий момент, а не при первом запуске.
- Зарегистрируй приложение для удалённых уведомлений в `didFinishLaunching` или после запроса разрешения.
- Получи device token в `application(_:didRegisterForRemoteNotificationsWithDeviceToken:)` и передай его на сервер по защищённому каналу.
- Обрабатывай `didFailToRegisterForRemoteNotificationsWithError` и отсутствие разрешения.

### Payload и обработка

- Не передавай в push пароли, токены и персональные данные в открытом виде: уведомления проходят через инфраструктуру Apple и могут отображаться на экране блокировки.
- Для тихих уведомлений используй `content-available: 1`, но не рассчитывай на их доставку как на надёжный транспорт.
- Настрой `UNUserNotificationCenterDelegate`: `willPresent` для показа в foreground, `didReceive` для перехода по уведомлению.
- Для rich-уведомлений и изменения содержимого используй Notification Service Extension; для кастомного интерфейса — Notification Content Extension.
- Проверяй `aps-environment` entitlement и сертификаты APNs; для сервера используй ключ APNs с ротацией и ограниченными правами.
- Не логируй device token и содержимое уведомлений.

### Локальные уведомления

- Используй `UNNotificationRequest` с `UNTimeIntervalNotificationTrigger`, `UNCalendarNotificationTrigger` или `UNLocationNotificationTrigger`.
- Отменяй запланированные уведомления при изменении настроек пользователя.
- Учитывай лимит количества запланированных уведомлений и часовой пояс.

## Шаг 6. Сетевая диагностика и энергия

- Используй `NWPathMonitor` для отслеживания доступности сети, но не блокируй запросы до появления сети.
- Кэшируй ответы с учётом `Cache-Control` и `ETag`; не отключай кэш без причины.
- Группируй запросы и откладывай необязательные загрузки при Low Power Mode и ограниченном трафике.
- Проверяй сетевые операции в Instruments (Network, Energy) и на реальном устройстве.
- Не используй `reachability` как замену обработке ошибок сети.

## Чек-лист перед сдачей

- [ ] ATS включён; исключений `NSAllowsArbitraryLoads` в релизе нет, локальные исключения отделены от продакшена.
- [ ] `URLSession` настроен с таймаутами, отменой задач и повторами с задержкой; ошибки обрабатываются явно.
- [ ] Фоновые загрузки используют background `URLSession` и корректно обрабатывают события завершения.
- [ ] `BGTaskScheduler` настроен с идентификаторами в `Info.plist`, expiration handler и проверен на устройстве.
- [ ] Push-уведомления запрашивают разрешение в контексте, device token передаётся безопасно, payload не содержит секретов.
- [ ] Сетевой код проверен в Instruments и при плохой связи; энергопотребление не растёт без необходимости.
