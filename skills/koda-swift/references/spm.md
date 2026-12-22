# Swift Package Manager

Руководство описывает устройство `Package.swift`, управление зависимостями, плагины, бинарные таргеты и версионирование пакетов.

Документация: [Swift Package Manager](https://www.swift.org/documentation/package-manager/), [репозиторий SwiftPM](https://github.com/swiftlang/swift-package-manager), [SE-0394: макросы в SwiftPM](https://github.com/swiftlang/swift-evolution/blob/main/proposals/0394-swiftpm-expression-macros.md).

## Шаг 1. Определи версию инструментов и окружение

```sh
swift --version
swift package tools-version
swift package describe
swift package dump-package
```

- Первая строка `Package.swift` — `// swift-tools-version: 6.0`. Она задаёт версию API манифеста и минимальный инструментарий, а не версию языка: режим языка задаётся отдельно (`swiftLanguageModes`).
- Менять tools-version лучше командой `swift package tools-version --set-current` (или `--set 6.0`), а не вручную.
- `swift package dump-package` печатает разобранный манифест в JSON — удобно для проверки после правок.

## Структура пакета

```swift
// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "PaymentsKit",
    platforms: [
        .iOS(.v17),
        .macOS(.v14),
    ],
    products: [
        .library(name: "PaymentsKit", targets: ["PaymentsKit"]),
    ],
    dependencies: [
        .package(url: "https://github.com/apple/swift-log.git", from: "1.6.0"),
    ],
    targets: [
        .target(
            name: "PaymentsKit",
            dependencies: [
                .product(name: "Logging", package: "swift-log"),
            ],
            resources: [.process("Resources")],
            swiftSettings: [
                .enableUpcomingFeature("ExistentialAny"),
            ]
        ),
        .testTarget(
            name: "PaymentsKitTests",
            dependencies: ["PaymentsKit"]
        ),
    ],
    swiftLanguageModes: [.v6]
)
```

- Каталоги по умолчанию: `Sources/<TargetName>` и `Tests/<TargetName>`; нестандартные задаются параметром `path:`, исключения — `exclude:`, явный список файлов — `sources:`.
- Доступные значения `platforms` (`.v17`, `.v18`, `.v26` и т.д.) зависят от версии инструментов: используй те, что компилирует установленный Swift.
- `swift package init --type library` и `--type executable` создают заготовку пакета.

## Зависимости и `Package.resolved`

```swift
dependencies: [
    // 1.6.0 ..< 2.0.0 (upToNextMajor)
    .package(url: "https://github.com/apple/swift-log.git", from: "1.6.0"),
    // Явный диапазон
    .package(url: "https://github.com/org/repo.git", "1.2.0"..<"1.4.0"),
    // Точная версия
    .package(url: "https://github.com/org/repo.git", exact: "1.2.3"),
    // Ветка и конкретный коммит — для временной привязки
    .package(url: "https://github.com/org/repo.git", branch: "main"),
    .package(url: "https://github.com/org/repo.git", revision: "abc1234"),
    // Локальный пакет
    .package(path: "../LocalKit"),
]
```

- `Package.resolved` фиксирует выбранные версии и ревизии. В приложениях и исполняемых продуктах его коммитят; в библиотеках решение принимает команда, но для воспроизводимых CI-сборок фиксация тоже полезна.
- В Xcode-проекте файл лежит в `*.xcodeproj/project.xcworkspace/xcshareddata/swiftpm/Package.resolved`.
- `swift package resolve` вычисляет версии, `swift package update` обновляет их в пределах заявленных требований.
- Для воспроизводимой сборки используй `--force-resolved-versions` (синонимы: `--only-use-versions-from-resolved-file`, `--disable-automatic-resolution`): команда завершится ошибкой, если `Package.resolved` устарел.
- `branch:` и `revision:` не дают автоматических обновлений и повышают риск неожиданных изменений — фиксируй их только осознанно.
- Временная правка зависимости: `swift package edit <package>` переводит её в редактируемый режим, `swift package unedit <package>` возвращает обычное состояние.

## Продукты и таргеты

- Виды продуктов: `.library(name:type:targets:)` (`type` — `.automatic`, `.static`, `.dynamic`), `.executable(name:targets:)`, `.plugin(name:targets:)`.
- Виды таргетов: `.target` (обычный), `.executableTarget`, `.testTarget`, `.binaryTarget`, `.plugin`, `.macro`, `.systemLibrary`.
- Зависимость на таргет своего пакета — строкой `"TargetName"`, на продукт чужого пакета — `.product(name:package:)`; условие платформы или trait задаётся через `.when(platforms:)` и `.when(traits:)`.
- Ресурсы подключаются через `resources: [.process("Resources")]` (обработка по типу файла) или `.copy(...)` (копирование как есть); в коде они доступны через `Bundle.module`.

## Настройки сборки

```swift
// swift-tools-version: 6.2
swiftSettings: [
    .define("DEBUG_LOGGING"),
    .swiftLanguageMode(.v6),
    .enableUpcomingFeature("ExistentialAny"),
    .defaultIsolation(MainActor.self),
    .strictMemorySafety(),
    .treatAllWarnings(as: .error),
    .interoperabilityMode(.Cxx),
],
linkerSettings: [
    .linkedFramework("Security"),
    .linkedLibrary("sqlite3"),
],
```

- `.defaultIsolation(MainActor.self)`, `.strictMemorySafety()` и `.treatAllWarnings(as:)` требуют tools-version 6.2 и новее; на более старом манифесте они недоступны. То же касается значений `platforms` и других API, появившихся в новых версиях инструментов.
- `.enableExperimentalFeature("...")` включает экспериментальные возможности компилятора; имена флагов уточняй по заметкам к релизу Swift, а не угадывай.
- `.unsafeFlags([...])` допустим только в корневом пакете или локальной зависимости: пакет с `unsafeFlags` нельзя использовать как версионную зависимость.
- Аналогично устроены `cSettings` и `cxxSettings`: `define`, `headerSearchPath`, `unsafeFlags`, `enableWarning`, `disableWarning`, `treatWarning(_:as:)`, `treatAllWarnings(as:)`.
- Настройки можно ограничить условием: `.define("DEBUG", .when(configuration: .debug))` или `.when(platforms: [.iOS])`.
- `swift package add-dependency`, `add-target`, `add-product`, `add-setting` меняют манифест штатным образом — удобно для аккуратных правок.

## Бинарные таргеты

```swift
.binaryTarget(
    name: "CryptoSDK",
    url: "https://example.com/CryptoSDK-1.2.3.xcframework.zip",
    checksum: "SHA256-хэш-архива"
)
```

- Удалённый бинарный таргет требует `url` (HTTPS) и `checksum`; локальный — `path` к `.xcframework` в репозитории.
- Хэш считается командой `swift package compute-checksum path/to/CryptoSDK.xcframework.zip` и меняется при каждом обновлении архива.
- Бинарные таргеты поддерживают платформы Apple и требуют `.xcframework`; исходники и публичный API проверить нельзя, поэтому такую зависимость проверяй особенно тщательно (см. [безопасность](security.md)).

## Плагины

```swift
targets: [
    .plugin(name: "LintPlugin", capability: .buildTool()),
    .plugin(
        name: "FormatPlugin",
        capability: .command(
            intent: .sourceCodeFormatting(),
            permissions: [.writeToPackageDirectory(reason: "Форматирует исходники пакета")]
        )
    ),
    .target(
        name: "PaymentsKit",
        plugins: [.plugin(name: "LintPlugin")]
    ),
]
```

- `capability: .buildTool()` — плагин участвует в сборке таргета; `capability: .command(intent:permissions:)` — команда, запускаемая вручную.
- Готовые значения `intent`: `.documentationGeneration()`, `.sourceCodeFormatting()`, `.custom(verb:description:)`.
- Разрешения: `.writeToPackageDirectory(reason:)` и `.allowNetworkConnections(scope:reason:)`; без них плагин работает в песочнице без записи и сети.
- Список доступных команд: `swift package plugin --list`. Запуск: `swift package plugin <команда>` с явными разрешениями `--allow-writing-to-package-directory` или `--allow-writing-to-directory <путь>`, при необходимости `--allow-network-connections`.
- Плагин — это исполняемый код, который запускается при сборке или по команде. Не подключай плагины из непроверенных источников и не отключай проверку доверия в Xcode без необходимости.

## Макросы

- Для объявления `.macro` в манифесте импортируй `CompilerPluginSupport`.
- Реализация макроса собирается как исполняемый плагин компилятора и зависит от `SwiftSyntaxMacros` и `SwiftCompilerPlugin`.
- Версии `swift-syntax` и Swift согласованы по мажорному номеру (600 — Swift 6.0, 604 — Swift 6.4); сверяй актуальные теги в [репозитории swift-syntax](https://github.com/swiftlang/swift-syntax).

```swift
import CompilerPluginSupport

dependencies: [
    .package(url: "https://github.com/swiftlang/swift-syntax.git", from: "600.0.0"),
],
targets: [
    .macro(
        name: "AppMacros",
        dependencies: [
            .product(name: "SwiftSyntaxMacros", package: "swift-syntax"),
            .product(name: "SwiftCompilerPlugin", package: "swift-syntax"),
        ]
    ),
    .target(name: "AppCore", dependencies: ["AppMacros"]),
    .testTarget(
        name: "AppMacrosTests",
        dependencies: [
            "AppMacros",
            .product(name: "SwiftSyntaxMacrosTestSupport", package: "swift-syntax"),
        ]
    ),
]
```

## Версионирование и совместимость

- Пакеты версионируются по SemVer; SwiftPM читает теги вида `1.2.3` (префикс `v` тоже допускается).
- Ломающие изменения публичного API проверяй командой `swift package diagnose-api-breaking-changes <treeish>` (например, против тега предыдущего релиза); опции `--products`, `--targets` и `--baseline-dir` ограничивают область сравнения.
- Для стабильности ABI библиотек используй `-enable-library-evolution` через `unsafeFlags` или настройку `BUILD_LIBRARY_FOR_DISTRIBUTION` в Xcode и помечай публичные типы `@frozen`, а мелкие методы — `@inlinable`.
- Traits (Swift 6.1+) позволяют включать части функциональности по запросу; список активных traits смотри командой `swift package show-traits`.

## Полезные команды

| Задача                 | Команда                                                                            |
|------------------------|------------------------------------------------------------------------------------|
| Сборка и тесты         | `swift build`, `swift build -c release`, `swift build --build-tests`, `swift test` |
| Выбор тестов           | `swift test --filter <regex>`, `swift test --skip <regex>`                         |
| Покрытие               | `swift test --enable-code-coverage`, `swift test --show-codecov-path`              |
| Зависимости            | `swift package resolve`, `update`, `show-dependencies`, `describe`, `dump-package` |
| Очистка                | `swift package clean`, `purge-cache`, `reset`                                      |
| Санитайзеры            | `swift build --sanitize address` (также `thread`, `undefined`, `scudo`, `fuzzer`)  |
| Проверка импортов      | `swift build --explicit-target-dependency-import-check error`                      |
| Инвентарь зависимостей | `swift package generate-sbom` (доступность и форматы смотри в `--help`)            |

- `-Xswiftc`, `-Xcc`, `-Xlinker` передают флаги компилятору и линкеровщику; не заменяй ими настройки, которые выражаются через `swiftSettings`.
- `--swift-sdk` и `--triple` нужны для кросс-компиляции и SDK-платформ.

## Чек-лист перед сдачей

- [ ] `swift package dump-package` проходит без ошибок, `swift build` и `swift test` успешны.
- [ ] `Package.resolved` закоммичен для приложений и исполняемых продуктов; CI использует `--force-resolved-versions` или эквивалент.
- [ ] Новые зависимости добавлены с осмысленным диапазоном версий, а не с веткой или коммитом без обоснования.
- [ ] В `swiftSettings` нет лишних `.unsafeFlags`; предупреждения трактуются как ошибки, если это принято в проекте.
- [ ] Бинарные таргеты имеют корректный `checksum`, а плагины и макросы — только из доверенных источников.
- [ ] Для библиотек проверены ломающие изменения API перед релизом.
