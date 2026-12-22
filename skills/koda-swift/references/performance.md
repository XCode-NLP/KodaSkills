# Производительность: Instruments, память и энергопотребление

Руководство задаёт порядок профилирования приложений и пакетов на Swift и SwiftUI: от выбора сборки до разбора памяти, зависаний, запуска и энергопотребления.

Документация: [Improving your app's performance](https://developer.apple.com/documentation/xcode/improving-your-app-s-performance), [MetricKit](https://developer.apple.com/documentation/metrickit), [xctrace(1)](https://keith.github.io/xcode-man-pages/xctrace.1.html).

## Шаг 1. Подготовь измерение

- Профилируй сборку `Release` с отладочными символами (dSYM): замеры на `Debug` искажены отсутствием оптимизаций и включёнными проверками.
- Энергопотребление, hitches и зависания измеряй на реальном устройстве; симулятор подходит только для быстрой оценки CPU и памяти.
- Зафиксируй сценарий (какие экраны, сколько данных, какая сеть) и сохраняй базовый результат, чтобы сравнивать после правок.
- Для SwiftPM-приложений собирай через `swift build -c release`, для Xcode — `xcodebuild build -configuration Release -derivedDataPath ...`.
- Сначала измерь, потом меняй: правка без замера до и после не считается оптимизацией.

## Шаг 2. Запусти Instruments через xctrace

```sh
xcrun xctrace list devices
xcrun xctrace list templates
xcrun xctrace list instruments

# Запись CPU-профиля запущенного приложения
xcrun xctrace record \
  --template 'Time Profiler' \
  --device <UDID> \
  --time-limit 30s \
  --output .build/profile.trace \
  --launch -- /path/to/MyApp.app/MyApp

# Присоединение к запущенному процессу
xcrun xctrace record --template 'Allocations' --attach <pid> --time-limit 20s --output .build/alloc.trace

# Разбор записи
xcrun xctrace export .build/profile.trace --toc
xcrun xctrace export .build/profile.trace --xpath '/trace-toc/run[@number="1"]/data/table[@schema="time-profile"]'
xcrun xctrace show .build/profile.trace --track 'Time Profiler' --calltree '<имя детали>' --format json
xcrun xctrace triage .build/profile.trace --style hangs
```

- Названия шаблонов и инструментов смотри в `list templates` и `list instruments`: они зависят от версии Xcode. В наборе Apple есть `Time Profiler`, `Allocations`, `Leaks`, `Zombies`, `App Launch`, `Hangs`, `Animation Hitches`, `SwiftUI`, `System Trace`, `Network`, `File Activity`, а также шаблоны энергопотребления.
- `--time-limit` ограничивает запись, `--launch -- <путь> <аргументы>` запускает приложение, `--attach <pid|имя>` подключается к уже работающему процессу, `--all-processes` пишет все процессы.
- `triage --style hangs` разбирает зависания, если в записи есть инструменты `Hangs` и `Time Profiler`; для этого используй шаблон с ними.
- `xctrace show` и `export` удобны для агента: JSON и XPath дают машинно-читаемый результат без открытия Instruments.
- Для символикации укажи dSYM: `xcrun xctrace symbolicate --input profile.trace --dsym path/to/MyApp.app.dSYM`.

## Шаг 3. Шаблоны и что искать

| Шаблон или инструмент     | Для чего                           | На что смотреть                                                                            |
|---------------------------|------------------------------------|--------------------------------------------------------------------------------------------|
| `Time Profiler`           | нагрузка на CPU                    | самые тяжёлые стеки, «Invert Call Tree» и «Hide System Libraries», вызовы в `body` SwiftUI |
| `Allocations`             | память                             | постоянные и временные выделения, рост между поколениями, крупные буферы и изображения     |
| `Leaks`                   | утечки                             | циклы удержания, объекты без освобождения, `Timer` и замыкания                             |
| `Zombies`                 | обращения к освобождённым объектам | падения после `dealloc` в ObjC-коде и мостах                                               |
| `App Launch`              | время запуска                      | `dyld`, статические инициализаторы, работа в `didFinishLaunching`                          |
| `Hangs`                   | зависания интерфейса               | главный поток блокирован дольше допустимого                                                |
| `Animation Hitches`       | пропуски кадров                    | тяжёлые вычисления в кадре, оверлеи, сложные слои                                          |
| `SwiftUI`                 | обновления представлений           | лишние вызовы `body`, обновления из-за нестабильных идентификаторов                        |
| Шаблоны энергопотребления | расход батареи                     | частые пробуждения, таймеры, геолокация, сеть                                              |
| `System Trace`            | потоки и блокировки                | ожидания мьютексов, переключения контекста, I/O                                            |
| `Network`                 | сетевые запросы                    | размеры, дублирование, ожидания                                                            |

- Не оптимизируй по одному скриншоту: подтверждай гипотезу вызовом в стеке и замером после правки.
- Сохраняй трассы вне репозитория: `.trace` — тяжёлый бинарный артефакт.

## Шаг 4. Память

- Ищи циклы удержания: замыкания, захватывающие `self` без `[weak self]`, сильные делегаты, `Timer` с target, `NotificationCenter.addObserver(forName:object:queue:using:)` с захватом `self`, `Task`, удерживающие `self` дольше нужного.
- Проверяй освобождение через `deinit` (в отладке) и через `Allocations` с поколениями: объект должен исчезать после закрытия экрана.
- Для больших изображений уменьшай разрешение до размера отображения (downsampling через `CGImageSourceCreateThumbnailAtIndex` с `kCGImageSourceThumbnailMaxPixelSize`), а не храни оригинал.
- Для кэшей используй `NSCache` с `totalCostLimit` и `countLimit`; не держи неограниченные словари в памяти.
- В циклах с Objective-C-объектами (массивы, строки, изображения) используй `autoreleasepool { }`, чтобы временные объекты освобождались сразу.
- Проверяй пики памяти на профилировании: рост после закрытия экранов — признак утечки или кэша без границ.

## Шаг 5. Энергопотребление и сеть

- Своди сетевые запросы в батчи и отменяй лишние; частые короткие запросы расходуют радио больше, чем редкие крупные.
- Уменьшай частоту и точность обновлений геолокации, используй отсроченные обновления; отключай ненужные фоновые режимы и таймеры.
- Таймеры и `Task.sleep` в фоне останавливай при уходе в фон; проверяй `scenePhase` (см. [SwiftUI](swiftui.md)).
- Учитывай `ProcessInfo.processInfo.isLowPowerModeEnabled` и `thermalState`: снижай частоту анимаций и обновлений в экономичном режиме.
- В продакшене снимай метрики через MetricKit: подпишись на `MXMetricManager.shared` как `MXMetricManagerSubscriber` и обрабатывай `didReceive(_ payloads: [MXMetricPayload])` и `didReceive(_ payloads: [MXDiagnosticPayload])`.

## Шаг 6. Запуск и SwiftUI

- Время запуска измеряй шаблоном `App Launch` и тестом с `XCTApplicationLaunchMetric` (см. [тестирование](testing.md)).
- Сокращай число динамических библиотек и зависимостей, убирай тяжёлую работу из статических инициализаторов и `application(_:didFinishLaunchingWithOptions:)`.
- В SwiftUI ищи лишние перерисовки: `Self._printChanges()` в `body`, инструмент `SwiftUI` в Instruments, нестабильные `id` в списках, вычисления в `body`.
- Отмечай важные операции интервалами через `OSSignposter` и смотри их на дорожке Points of Interest в Instruments.
- Правила списков и состояния разобраны в [руководстве по SwiftUI](swiftui.md).

## Чек-лист перед сдачей

- [ ] Замер выполнен на `Release`-сборке с dSYM, сценарий и базовый результат зафиксированы.
- [ ] Трасса записана через `xctrace` или Instruments и разобрана до конкретного стека или метрики.
- [ ] Для изменений памяти проверены циклы удержания, пик и возврат к исходному уровню.
- [ ] Энергопотребление и сеть проверены на реальном устройстве; фоновые задачи отменяются.
- [ ] После правки выполнено повторное измерение с тем же сценарием.
