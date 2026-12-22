---
name: koda-ios
description: "Используй при разработке, сборке, тестировании, публикации и аудите безопасности iOS-приложений: Xcode-проект и схемы, жизненный цикл и сцены, SwiftUI и UIKit, разрешения и приватность, хранение данных, сеть и фоновые задачи, push-уведомления, расширения и виджеты, подпись, TestFlight и App Store, CI."
license: MIT
metadata:
  author: koda
  version: "1.0.0"
  tags: [ios, swift, xcode, мобильные, безопасность]
---

# Разработка iOS-приложений

Навык покрывает платформенную разработку под iOS: конфигурацию Xcode-проекта, жизненный цикл приложения, разрешения и приватность, хранение данных, сеть и фоновые задачи, push-уведомления, расширения, подпись, публикацию и CI. Язык Swift, SwiftUI, Swift Package Manager, `xcodebuild`, тестирование и профилирование разобраны в навыке `koda-swift`: ссылайся на него и не дублируй его материалы. Администрирование macOS и подпись приложений для Mac — в навыке `koda-macos`.

## Шаг 1. Определи окружение и версии

```sh
xcodebuild -version
xcodebuild -showsdks
xcrun simctl list runtimes
xcrun simctl list devices available
swift --version
```

Сопоставь вывод с файлами проекта:

- `*.xcodeproj/project.pbxproj` — `IPHONEOS_DEPLOYMENT_TARGET`, `PRODUCT_BUNDLE_IDENTIFIER`, `DEVELOPMENT_TEAM`, `CODE_SIGN_STYLE`, `SWIFT_VERSION`, `TARGETED_DEVICE_FAMILY`, `SUPPORTED_PLATFORMS`;
- `*.xcworkspace`, общие схемы в `*.xcodeproj/xcshareddata/xcschemes/*.xcscheme`, файлы `.xcconfig`, `Info.plist`, `*.entitlements`, `PrivacyInfo.xcprivacy`;
- `Package.swift`, `Package.resolved`, `*.xcodeproj/project.xcworkspace/xcshareddata/swiftpm/Package.resolved` и подключённые Swift-пакеты;
- `*.xcdatamodeld`, `*.xcdatamodel`, `*.xcassets`, строковые каталоги `*.xcstrings`, `Assets.xcassets`, `LaunchScreen.storyboard` или `UILaunchScreen`;
- CI-конфигурацию и файлы `fastlane/`, если они есть.

**Правило:** используй только API, доступные при текущем `IPHONEOS_DEPLOYMENT_TARGET` и версии SDK. Новые API закрывай проверкой `if #available(iOS ...)` или атрибутом `@available`. Не бери версии Xcode, iOS и библиотек из памяти: сверяй их по [Xcode release notes](https://developer.apple.com/documentation/xcode-release-notes), [developer.apple.com/documentation](https://developer.apple.com/documentation/), [Apple Developer Support](https://developer.apple.com/support/) и [App Store Review Guidelines](https://developer.apple.com/app-store/review/guidelines/).

## Шаг 2. Выбери раздел

| Задача                                                                                 | Материал                                                        |
|----------------------------------------------------------------------------------------|-----------------------------------------------------------------|
| Xcode-проект, цели, схемы, `.xcconfig`, `Info.plist`, зависимости, структура каталогов | [project-setup.md](references/project-setup.md)                 |
| Жизненный цикл приложения, сцены, состояние, фон, многозадачность                      | [lifecycle.md](references/lifecycle.md)                         |
| Навигация, SwiftUI и UIKit, доступность, локализация, адаптивная вёрстка               | [ui-ux.md](references/ui-ux.md)                                 |
| `UserDefaults`, Keychain, файлы, Core Data, SwiftData, App Groups, iCloud              | [data-storage.md](references/data-storage.md)                   |
| `URLSession`, ATS, фоновые загрузки, `BGTaskScheduler`, push-уведомления               | [networking-background.md](references/networking-background.md) |
| Разрешения, `Info.plist`, Privacy Manifest, ATT, приватность в App Store               | [permissions-privacy.md](references/permissions-privacy.md)     |
| Keychain, ATS, `WKWebView`, универсальные ссылки, расширения, аудит зависимостей       | [security.md](references/security.md)                           |
| Подпись, профили, архивация, TestFlight, App Store Connect, ревью                      | [signing-release.md](references/signing-release.md)             |
| Расширения, виджеты, Live Activities, App Intents, App Clips                           | [extensions-widgets.md](references/extensions-widgets.md)       |
| XCTest, XCUITest, симуляторы, отладка, Instruments, логи и краш-логи                   | [testing-debug.md](references/testing-debug.md)                 |
| Время запуска, зависания, память, энергопотребление, размер приложения                 | [performance.md](references/performance.md)                     |
| `xcodebuild`, fastlane, GitHub Actions, кэширование, подпись в CI, TestFlight          | [ci.md](references/ci.md)                                       |

## Ключевые правила

- Проверяй сценарий на симуляторе и на реальном устройстве: камера, push, фон, биометрия, производительность и энергопотребление на симуляторе недостоверны.
- Запрашивай разрешения в контексте действия, а не при запуске; добавляй понятные строки `NS*UsageDescription` и обрабатывай отказ без блокировки приложения.
- Объявляй Privacy Manifest `PrivacyInfo.xcprivacy`, причины доступа к required reason API и собираемые данные; не включай отслеживание без ATT.
- Храни секреты только в Keychain с подходящим классом доступности; не используй `UserDefaults`, `Info.plist`, `@AppStorage`, исходники и логи.
- Включай ATS по умолчанию; не отключай `NSAllowsArbitraryLoads` в релизе. Закрепление сертификатов (pinning) применяй только с планом ротации.
- Не выполняй сеть, диск и тяжёлые вычисления на главном потоке; отменяй задачи при уходе экрана.
- Фоновая работа допустима только в разрешённых режимах: `BGTaskScheduler`, background `URLSession`, push, location, audio и другие объявленные возможности; проверяй лимиты на устройстве.
- Подписывай сборки автоматически локально и явно в CI; сертификаты, профили и ключи не коммить, а передавай через секреты CI.
- Перед релизом проверяй архив, `Info.plist`, Privacy Manifest, App Privacy в App Store Connect, экспортное шифрование и отсутствие отладочных настроек.
- Не ослабляй проверки безопасности ради удобства: `WKWebView`, универсальные ссылки, App Groups и Keychain Sharing требуют валидации входных данных и минимальных привилегий.

## Проверка результата

Выполни сборку и тесты проекта: `xcodebuild -list`, затем `xcodebuild build` и `xcodebuild test` для нужной схемы и симулятора. Запусти `swiftlint lint --strict`, `swiftformat --lint` или линтеры проекта, если они настроены. Для релизной задачи проверь `xcodebuild archive`, валидацию экспорта и загрузку в TestFlight. В отчёте отделяй ошибки от предупреждений и рекомендаций, перечисляй затронутые файлы и проверки, которые выполнить не удалось (например, из-за отсутствия подписи или устройства).

## Смежные навыки

- `koda-swift` — язык Swift, SwiftUI, Swift Package Manager, `xcodebuild`, XCTest, Instruments, Keychain, `URLSession` и CI.
- `koda-macos` — macOS, подпись и нотаризация приложений для Mac, launchd и администрирование.
- `koda-android` — Android-приложения; используй для кроссплатформенных проектов и общих требований к мобильному продукту.
