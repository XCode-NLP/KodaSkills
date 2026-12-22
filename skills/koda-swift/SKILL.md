---
name: koda-swift
description: "Используй при разработке, рефакторинге, сборке, тестировании, профилировании и аудите безопасности проектов на Swift и SwiftUI: идиомы языка, Swift Package Manager, Xcode и xcodebuild, состояние и навигация SwiftUI, Swift Testing и XCTest, Instruments, Keychain, URLSession и CI."
license: MIT
metadata:
  author: koda
  version: "1.0.0"
  tags: [swift, swiftui, xcode, ios, безопасность]
---

# Разработка на Swift и SwiftUI

Сначала определи версии инструментов и платформы проекта, затем открывай только нужные материалы из `references/`. Для платформенных задач iOS — жизненного цикла приложения, разрешений и приватности, хранения данных, push-уведомлений, расширений, подписи, TestFlight и App Store — используй навык `koda-ios` и не дублируй его здесь.

## Шаг 1. Определи версию Swift, Xcode и платформы

```bash
swift --version
xcodebuild -version
xcodebuild -showsdks
xcrun --sdk iphonesimulator --show-sdk-path
```

Сверь полученное с файлами проекта:
- `Package.swift` — первая строка `// swift-tools-version:` и `platforms:`; для открытого пакета подойдут `swift package tools-version` и `swift package describe`;
- `*.xcodeproj/project.pbxproj` — `SWIFT_VERSION` (режим языка 5 или 6), `IPHONEOS_DEPLOYMENT_TARGET` или `MACOSX_DEPLOYMENT_TARGET`, `SWIFT_STRICT_CONCURRENCY`, `SWIFT_DEFAULT_ACTOR_ISOLATION`, `SWIFT_APPROACHABLE_CONCURRENCY`;
- `*.xcworkspace`, общие схемы в `*.xcodeproj/xcshareddata/xcschemes/*.xcscheme`, файлы `.xcconfig`;
- `Package.resolved` (в том числе в `*.xcodeproj/project.xcworkspace/xcshareddata/swiftpm/`);
- CI-конфигурацию (`.github/workflows`, `.gitlab-ci.yml`): версию Xcode и рантаймы симуляторов.

**Правило:** используй только синтаксис и API, доступные в режиме языка (`SWIFT_VERSION`, `swiftLanguageModes`) и не новее минимальной версии платформы. API новее минимальной версии закрывай проверкой `if #available(...)` или атрибутом `@available(...)`.

Версии и уязвимости не бери из памяти: сверяй по [swift.org](https://www.swift.org/), [Xcode release notes](https://developer.apple.com/documentation/xcode-release-notes), [developer.apple.com/documentation](https://developer.apple.com/documentation/), [GitHub Advisories](https://github.com/advisories) и [NVD](https://nvd.nist.gov/).

## Шаг 2. Выбери раздел

| Задача                                                                                    | Материал                                               |
|-------------------------------------------------------------------------------------------|--------------------------------------------------------|
| Типы, optionals, протоколы, generics, `Result`, `Codable`, property wrappers, макросы     | [references/language.md](references/language.md)       |
| `async/await`, `actor`, `Sendable`, `Task`, structured concurrency, строгий режим Swift 6 | [references/concurrency.md](references/concurrency.md) |
| `Package.swift`, зависимости, плагины, бинарные таргеты, версионирование                  | [references/spm.md](references/spm.md)                 |
| `xcodebuild`, схемы, конфигурации, `xcrun`, симуляторы, подпись, `xcbeautify`             | [references/xcode-build.md](references/xcode-build.md) |
| SwiftUI: состояние, навигация, жизненный цикл, списки, доступность, превью                | [references/swiftui.md](references/swiftui.md)         |
| XCTest, Swift Testing, UI-тесты, снапшоты, покрытие                                       | [references/testing.md](references/testing.md)         |
| Instruments, профилирование, память, энергопотребление, запуск                            | [references/performance.md](references/performance.md) |
| Keychain, ATS и TLS, секреты, валидация ввода, десериализация, аудит зависимостей         | [references/security.md](references/security.md)       |
| Сеть: `URLSession`, конфигурация, повторы, фоновые загрузки                               | [references/networking.md](references/networking.md)   |
| Миграции и CI: SwiftLint, SwiftFormat, матрица сборок                                     | [references/ci.md](references/ci.md)                   |

## Ключевые правила

- Предпочитай value-типы (`struct`, `enum`), а `class` — только для идентичности, наследования или `@Observable`.
- Не разворачивай optional через `!` и не используй `try!`; применяй `guard let`, `if let` и `try?` осознанно.
- Проверяй изоляцию и `Sendable` до добавления `@unchecked Sendable` и `nonisolated(unsafe)`.
- В SwiftUI один владелец состояния: `@State` для принадлежащей модели, `@Binding` для передачи вниз, `@Environment` для общего контекста.
- Секреты храни только в Keychain; не используй для них `UserDefaults`, `@AppStorage`, `Info.plist` и исходники.
- Зависимости и бинарные таргеты проверяй по `Package.resolved`, GitHub Advisories и NVD; плагины и макросы выполняют код при сборке.

## Проверка результата

Собери проект и запусти тесты способом, принятым в проекте (`swift build`, `swift test`, `xcodebuild build`, `xcodebuild test`), затем выполни линтеры. В отчёте отделяй ошибки от предупреждений и рекомендаций, перечисляй затронутые файлы и проверки, которые выполнить не удалось.
