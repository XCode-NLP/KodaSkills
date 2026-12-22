# Конкурентность в Swift

Руководство описывает структурированную конкурентность, акторов, изоляцию и переход на строгий режим Swift 6. Примеры требуют режима языка Swift 6, если не указано иное.

Документация: [Swift Concurrency](https://www.swift.org/documentation/concurrency/), [Concurrency](https://developer.apple.com/documentation/swift/concurrency), [Миграция на Swift 6](https://www.swift.org/migration/).

## Шаг 1. Определи режим изоляции проекта

Проверь:
- `Package.swift` → `swiftLanguageModes`, `swiftSettings` (`.swiftLanguageMode`, `.defaultIsolation`, `.enableUpcomingFeature`);
- `*.xcodeproj/project.pbxproj` → `SWIFT_VERSION`, `SWIFT_STRICT_CONCURRENCY`, `SWIFT_DEFAULT_ACTOR_ISOLATION`, `SWIFT_APPROACHABLE_CONCURRENCY`;
- `swift package describe` и `swift build` — предупреждения компилятора о конкурентности.

Значения настроек:
- `SWIFT_STRICT_CONCURRENCY` (`minimal`, `targeted`, `complete`) действует в режиме языка Swift 5 и постепенно ужесточает проверки; в режиме Swift 6 полная проверка включена по умолчанию.
- `SWIFT_DEFAULT_ACTOR_ISOLATION` (`MainActor` или `nonisolated`) задаёт изоляцию по умолчанию. В новых проектах Xcode 26 по умолчанию `MainActor`; в пакетах это `.defaultIsolation(MainActor.self)` (Swift 6.2 и новее).
- `SWIFT_APPROACHABLE_CONCURRENCY = YES` включает набор upcoming-фич, облегчающих миграцию: `NonisolatedNonsendingByDefault`, `InferIsolatedConformances`, `InferSendableFromCaptures`, `DisableOutwardActorInference`, `GlobalActorIsolatedTypesUsability`.

```swift
// Package.swift, Swift 6.2+
swiftSettings: [
    .swiftLanguageMode(.v6),
    .defaultIsolation(MainActor.self),
    .enableUpcomingFeature("NonisolatedNonsendingByDefault"),
]
```

**Правило:** сначала выясни, где выполняется код (главный актор, свой актор, `nonisolated`), и только потом добавляй обходы вида `@unchecked Sendable` или `nonisolated(unsafe)`.

## async/await и структурированные задачи

- `async let` — для фиксированного числа параллельных операций; результат забирается через `try await`.
- `withTaskGroup` и `withThrowingTaskGroup` — для динамического списка задач; время жизни дочерних задач ограничено родительской.
- `withDiscardingTaskGroup` — когда результаты не нужны (например, фоновые обработчики), чтобы не копить их в памяти.
- Не запускай сотни задач разом: ограничивай параллелизм (например, обрабатывай элементы батчами или через семафор на акторе).
- `Task.sleep(for:)` (iOS 16+) принимает `Duration`; при отмене задачи бросает `CancellationError`.

```swift
func loadAll(ids: [Int], api: ApiClient) async throws -> [Item] {
    try await withThrowingTaskGroup(of: Item.self) { group in
        for id in ids {
            group.addTask { try await api.item(id: id) }
        }
        var items: [Item] = []
        for try await item in group {
            items.append(item)
        }
        return items
    }
}

func loadProfileAndSettings(api: ApiClient) async throws -> (Profile, Settings) {
    async let profile = api.profile()
    async let settings = api.settings()
    return try await (profile, settings)
}
```

## Отмена задач

- Проверяй отмену в циклах и перед тяжёлыми шагами: `try Task.checkCancellation()` или `Task.isCancelled`.
- `Task.sleep` и `URLSession` отменяются автоматически при отмене родительской задачи; не глотай `CancellationError` через `try?` в цикле — иначе цикл продолжит работу.
- Для ресурсов, требующих освобождения при отмене, используй `withTaskCancellationHandler(operation:onCancel:)`.
- Неструктурированная `Task { }` наследует приоритет и `TaskLocal`, но не отменяется автоматически — храни её handle и вызывай `cancel()`.
- `Task.detached` не наследует приоритет, `TaskLocal` и актор вызывающего кода; применяй только когда это явно нужно.

```swift
func syncUntilCancelled(store: SyncStore) async {
    while !Task.isCancelled {
        do {
            try await store.syncNextBatch()
        } catch is CancellationError {
            return
        } catch {
            logger.error("Сбой синхронизации: \(error, privacy: .public)")
            try? await Task.sleep(for: .seconds(5))
        }
    }
}
```

## Акторы и изоляция

- `actor` защищает изменяемое состояние; доступ снаружи — только через `await`.
- Неизменяемые `let`-свойства `Sendable`-типов и методы, не трогающие состояние, помечай `nonisolated`.
- Помни о реентерабельности: между двумя `await` состояние актора мог изменить другой вызов. Перепроверяй инварианты после каждого `await`.
- `@MainActor` — для UI-состояния и моделей, связанных с интерфейсом; блокирующие вычисления с главного актора выноси через `nonisolated`-функцию или `@concurrent` (Swift 6.2+).
- `MainActor.run { }` — точечный переход на главный актор из фонового контекста; `MainActor.assumeIsolated { }` — только когда уже известно, что код на главном акторе (иначе аварийное завершение).
- `@globalActor` объявляет собственный глобальный актор, если нужна отдельная последовательная очередь.

```swift
actor TokenStore {
    private var token: String?

    func save(_ newToken: String) {
        token = newToken
    }

    func current() -> String? {
        token
    }

    nonisolated func isConfigured(_ value: String) -> Bool {
        !value.isEmpty
    }
}

@MainActor
final class CheckoutModel {
    private(set) var state: CheckoutState = .idle
    private let payments: PaymentService

    init(payments: PaymentService) {
        self.payments = payments
    }

    func submit(_ order: Order) async {
        state = .processing
        do {
            let receipt = try await payments.pay(order)
            state = .paid(receipt)
        } catch {
            state = .failed(error.localizedDescription)
        }
    }
}
```

## Sendable и передача значений

- `struct` и `enum` с `Sendable`-полями соответствуют `Sendable` автоматически (для публичных типов в библиотеках указывай явно).
- Класс может быть `Sendable`, только если он `final` и хранит лишь неизменяемое `Sendable`-состояние, либо защищён актором.
- Замыкания, передаваемые между контекстами, помечай `@Sendable`.
- Параметр `sending` (Swift 6.0) передаёт владение значением в другой контекст; применяй для не-`Sendable` типов, которые дальше не используются вызывающим.
- `@unchecked Sendable` и `nonisolated(unsafe)` — крайние меры: оставляй комментарий с обоснованием и покрывай такой код тестами.
- Для старых модулей без аннотаций используй `@preconcurrency import`, пока зависимость не обновлена.

```swift
struct Payload: Sendable {
    let id: Int
    let title: String
}

func handle(_ payload: sending Payload) async {
    // Владение передано: вызывающий больше не использует payload
    await store.append(payload)
}
```

## Связка с колбэками и потоками

- `withCheckedThrowingContinuation` и `withCheckedContinuation` превращают колбэк в `async`; `resume` вызывается ровно один раз по каждому пути выполнения.
- `AsyncStream` и `AsyncThrowingStream` оборачивают последовательности событий (делегаты, уведомления, таймеры); не забудь `finish()` и освобождение ресурсов.
- `withCheckedContinuation` из `DispatchQueue` — допустимый мост для legacy-API, но не для нового кода.

```swift
func fetchLegacy(completion: @escaping (Result<Data, Error>) -> Void) { /* ... */ }

func fetch() async throws -> Data {
    try await withCheckedThrowingContinuation { continuation in
        fetchLegacy { result in
            continuation.resume(with: result)
        }
    }
}

func progress() -> AsyncStream<Int> {
    AsyncStream { continuation in
        Task {
            for step in 1...3 {
                try? await Task.sleep(for: .seconds(1))
                continuation.yield(step)
            }
            continuation.finish()
        }
    }
}
```

## TaskLocal и контекст

- `@TaskLocal` передаёт контекст (идентификатор запроса, трассировку) вниз по дереву задач без ручной передачи параметров.
- Значение задаётся через `$name.withValue(_:operation:)` и действует только внутри операции; в `Task.detached` не наследуется.

```swift
enum Trace {
    @TaskLocal static var requestID: String?
}

func handleRequest() async {
    await Trace.$requestID.withValue("req-42") {
        await repository.load()
    }
}
```

## Частые ошибки

- `DispatchSemaphore.wait()` и `DispatchGroup.wait()` на главном потоке — гарантированный дедлок; используй `async`-API.
- Запуск `Task { }` из `body` SwiftUI при каждой перерисовке — утечки и гонки; используй `.task` (см. [SwiftUI](swiftui.md)).
- Ожидание `group.next()` без ограничения числа добавленных задач — неограниченный параллелизм и пик памяти.
- `@unchecked Sendable` без обоснования и без блокировки — скрытая гонка данных.
- Проглатывание отмены (`try? await Task.sleep`) в бесконечном цикле — задача не завершается после `cancel()`.
- Блокирующий ввод-вывод и тяжёлые вычисления на `@MainActor` — зависания интерфейса и предупреждения Instruments о hangs.

## Чек-лист перед сдачей

- [ ] Режим языка и настройки строгой конкурентности проверены; сборка не содержит новых предупреждений о конкурентности.
- [ ] Параллельные операции оформлены структурированно (`async let`, `TaskGroup`) с ограничением параллелизма.
- [ ] Отмена обрабатывается явно; `CancellationError` не проглатывается.
- [ ] Изменяемое общее состояние защищено актором или `@MainActor`; реентерабельность учтена.
- [ ] `@unchecked Sendable`, `nonisolated(unsafe)` и `@preconcurrency import` применены только при обоснованной необходимости.
- [ ] Асинхронный код покрыт тестами без `sleep` на реальном времени (см. [тестирование](testing.md)).
