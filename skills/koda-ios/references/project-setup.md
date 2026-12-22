# Xcode-проект и структура iOS-приложения

Настройка проекта определяет, какие устройства поддерживаются, как собираются конфигурации, какие возможности доступны приложению и как проходит подпись. Сначала изучи существующий проект, затем меняй только необходимые цели и настройки.

## Шаг 1. Инвентаризация проекта

```sh
ls -la
find . -maxdepth 3 -name '*.xcodeproj' -o -name '*.xcworkspace' -o -name 'Package.swift' -o -name '*.xcconfig'
xcodebuild -list -project App.xcodeproj
xcodebuild -showBuildSettings -scheme App | grep -E 'IPHONEOS_DEPLOYMENT_TARGET|PRODUCT_BUNDLE_IDENTIFIER|TARGETED_DEVICE_FAMILY|SWIFT_VERSION|CODE_SIGN_STYLE|DEVELOPMENT_TEAM|SUPPORTED_PLATFORMS'
```

Проверь:

- цели приложения, модульных и UI-тестов, расширений и виджетов;
- общие схемы и test plans;
- `Info.plist`, файлы `.entitlements`, `PrivacyInfo.xcprivacy`;
- `Package.resolved` и версии Swift-пакетов;
- каталоги `Assets.xcassets`, строковые каталоги `*.xcstrings`, модели данных и миграции;
- CI, `fastlane/`, скрипты сборки и конфигурации подписи.

Не меняй `project.pbxproj` вручную, если задачу решает Xcode или `xcodebuild`: ручные правки легко повреждают ссылки на файлы и настройки.

## Шаг 2. Определи цели и границы модулей

Типовая структура приложения:

```text
App/
  App.swift
  AppDelegate.swift
  SceneDelegate.swift
  Info.plist
  App.entitlements
  PrivacyInfo.xcprivacy
Features/
  Catalog/
  Profile/
Core/
  Networking/
  Storage/
  DesignSystem/
Shared/
  Models/
Resources/
  Assets.xcassets
  Localizable.xcstrings
Tests/
  UnitTests/
UITests/
Extensions/
  WidgetExtension/
  ShareExtension/
```

Правила:

- Разделяй приложение на функциональные модули или Swift-пакеты, если код используется несколькими целями или расширениями. Не копируй файлы между целями.
- Общий код для приложения и расширений выноси в Swift-пакет или framework. Проверь, что API доступны в расширениях: часть фреймворков и фоновых возможностей там недоступна.
- Цель приложения отвечает за запуск и композицию зависимостей; бизнес-логика и сеть не должны зависеть от `UIApplication`.
- Тестовые цели подключай к основному коду через `@testable import`; UI-тесты запускай как отдельную цель.
- Идентификатор пакета (`PRODUCT_BUNDLE_IDENTIFIER`) задавай в обратном DNS-формате и не меняй после публикации без необходимости: он связан с App ID, ключами, push и универсальными ссылками.

## Шаг 3. Настрой основные build settings

| Настройка                            | Назначение                                                                                                    |
|--------------------------------------|---------------------------------------------------------------------------------------------------------------|
| `IPHONEOS_DEPLOYMENT_TARGET`         | Минимальная версия iOS. Не завышай без требования продукта и не используй API новее без проверки доступности. |
| `TARGETED_DEVICE_FAMILY`             | `1` — iPhone, `2` — iPad, `1,2` — универсальное приложение.                                                   |
| `SUPPORTED_PLATFORMS`                | Обычно `iphoneos iphonesimulator`; не добавляй лишние платформы без необходимости.                            |
| `PRODUCT_BUNDLE_IDENTIFIER`          | Идентификатор приложения и расширений; у расширения он должен быть продолжением идентификатора приложения.    |
| `DEVELOPMENT_TEAM`                   | Команда Apple Developer. Не храни чужие или личные данные в репозитории, если проект использует CI.           |
| `CODE_SIGN_STYLE`                    | `Automatic` для локальной разработки, `Manual` для воспроизводимой подписи в CI.                              |
| `SWIFT_VERSION`                      | Режим языка Swift, принятый в проекте.                                                                        |
| `SWIFT_STRICT_CONCURRENCY`           | Уровень строгой проверки конкурентности; меняй осознанно и отдельной задачей.                                 |
| `MARKETING_VERSION`                  | Версия для пользователя, например `2.4.0`.                                                                    |
| `CURRENT_PROJECT_VERSION`            | Номер сборки; увеличивай перед каждой загрузкой в App Store Connect.                                          |
| `GENERATE_INFOPLIST_FILE`            | Если `YES`, часть ключей задаётся через `INFOPLIST_KEY_*`; не дублируй их в `Info.plist`.                     |
| `ASSETCATALOG_COMPILER_APPICON_NAME` | Имя набора иконок приложения.                                                                                 |
| `DEBUG_INFORMATION_FORMAT`           | Для релиза `dwarf-with-dsym`, чтобы сохранять символы для краш-логов.                                         |

Проверь итоговые значения:

```sh
xcodebuild -showBuildSettings -scheme App | grep -E 'MARKETING_VERSION|CURRENT_PROJECT_VERSION|INFOPLIST|ASSETCATALOG'
```

Не отключай `ENABLE_USER_SCRIPT_SANDBOXING` и другие ограничения сборки без причины: скрипты сборки получают доступ к файлам проекта, поэтому должны быть проверены.

## Шаг 4. Используй `.xcconfig` для конфигураций

Для окружений `Debug`, `Release`, `Staging` заведи отдельные `.xcconfig` или конфигурации схемы:

```text
Config/Debug.xcconfig
Config/Release.xcconfig
Config/Shared.xcconfig
```

В `.xcconfig` храни только несекретные параметры: идентификатор пакета, домен API, имя схемы, настройки логирования. Секреты и ключи подписи в репозиторий не попадают. Если значение должно отличаться в CI, передавай его через окружение или сгенерированный файл, который исключён из Git.

Проверь, что `xcconfig` подключён к нужной конфигурации цели, а не только к проекту: настройки цели имеют приоритет.

## Шаг 5. Настрой схемы и test plans

- Общие схемы храни в `xcshareddata/xcschemes`, чтобы CI видел те же схемы, что и разработчик.
- В схеме `Run` задавай аргументы запуска и переменные окружения для отладки, но не храни в них реальные секреты.
- Для тестов используй test plan: отдельные наборы unit- и UI-тестов, порядок запуска, параметры покрытия и локализации.
- Проверяй, что `xcodebuild -list` показывает нужные схемы и конфигурации.

## Шаг 6. Подключи зависимости

- Предпочитай Swift Package Manager. Фиксируй версии в `Package.resolved` и коммить его для приложений.
- Проверяй источники пакетов, лицензии, активность сопровождения и наличие Privacy Manifest у сторонних SDK.
- Не подключай бинарные зависимости без проверки подписи, источника и обновлений.
- Не дублируй библиотеку ради одной функции: сначала проверь системные фреймворки.
- После обновления зависимостей запусти сборку и тесты на минимальной и актуальной версиях iOS из матрицы проекта.

## Шаг 7. Проверь `Info.plist` и entitlements

Современный Xcode может генерировать `Info.plist`, но ключи должны быть явными и проверяемыми. Обрати внимание на:

- `CFBundleDisplayName`, `CFBundleIdentifier`, `CFBundleShortVersionString`, `CFBundleVersion`;
- `UILaunchScreen` или `UILaunchStoryboardName`;
- `UISupportedInterfaceOrientations` и вариант для iPad;
- `UIApplicationSceneManifest` при использовании сцен;
- `UIBackgroundModes` только для реально используемых режимов;
- `NS*UsageDescription` для каждого запрашиваемого разрешения;
- `ITSAppUsesNonExemptEncryption` для декларации экспортного шифрования;
- `LSApplicationQueriesSchemes` только для необходимых URL-схем;
- `CFBundleURLTypes` для собственных URL-схем;
- `BGTaskSchedulerPermittedIdentifiers` для фоновых задач.

Capabilities и entitlements должны соответствовать возможностям приложения: Associated Domains, Push Notifications, App Groups, Keychain Sharing, Sign in with Apple, HealthKit, Background Modes. Не включай возможность «на будущее»: она расширяет поверхность атаки и требует объяснения при ревью. Пример — в [`assets/app.entitlements`](../assets/app.entitlements).

## Чек-лист перед сдачей

- [ ] Проверены цели, схемы, конфигурации, минимальная версия iOS и поддерживаемые устройства.
- [ ] `PRODUCT_BUNDLE_IDENTIFIER`, версия и номер сборки заданы корректно для всех целей и расширений.
- [ ] Секреты не хранятся в `.xcconfig`, `Info.plist`, `project.pbxproj` и исходниках.
- [ ] Зависимости зафиксированы в `Package.resolved`, проверены источники и Privacy Manifest.
- [ ] `Info.plist` содержит только необходимые ключи и разрешения; entitlements соответствуют возможностям приложения.
- [ ] `xcodebuild -list` и `xcodebuild -showBuildSettings` не выявляют неожиданных значений.
