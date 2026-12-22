# Xcode и сборка из командной строки

Руководство описывает сборку, тестирование, работу с симуляторами и подпись проектов через `xcodebuild` и `xcrun`. Для командной строки Xcode должен быть выбран активным инструментом (`xcode-select -p`).

Документация: [xcodebuild(1)](https://keith.github.io/xcode-man-pages/xcodebuild.1.html), [Xcode release notes](https://developer.apple.com/documentation/xcode-release-notes), [Проверка результатов тестов](https://developer.apple.com/documentation/xcode/running-tests-and-interpreting-results).

## Шаг 1. Определи версии и инструменты

```sh
xcode-select -p
xcodebuild -version
xcodebuild -showsdks
xcrun --sdk iphoneos --show-sdk-path
xcrun --sdk iphonesimulator --show-sdk-path
```

- Если активен только Command Line Tools, `xcodebuild` не запустится: переключись на Xcode (`xcode-select --switch /Applications/Xcode.app`) или используй `swift build` для пакетов.
- Версию Swift в проекте смотри в `SWIFT_VERSION` и в выводе `xcodebuild -showBuildSettings`.

## Шаг 2. Изучи проект и схемы

```sh
xcodebuild -list -project App.xcodeproj
xcodebuild -list -workspace App.xcworkspace
xcodebuild -showdestinations -scheme App -project App.xcodeproj
xcodebuild -showTestPlans -scheme App -project App.xcodeproj
xcodebuild -showBuildSettings -scheme App -configuration Release
```

- Для рабочей области (`*.xcworkspace`) обязательно указывай и `-workspace`, и `-scheme`.
- Схемы, доступные CI, лежат в `*.xcodeproj/xcshareddata/xcschemes/` или `*.xcworkspace/xcshareddata/xcschemes/`; пользовательские схемы в `xcuserdata` в репозиторий не попадают.
- `-showdestinations` печатает доступные симуляторы и устройства — используй вывод, а не угадывай имя симулятора.
- Конфигурации сборки (`Debug`, `Release`, собственные) и `.xcconfig` проверяй через `-showBuildSettings`: значения из `.xcconfig` и командной строки переопределяют проект.

## Шаг 3. Сборка

```sh
xcodebuild build \
  -scheme App \
  -configuration Debug \
  -destination 'platform=iOS Simulator,name=iPhone 17' \
  -derivedDataPath .build/DerivedData
```

- Для сборки без конкретного устройства используй обобщённое назначение: `-destination 'generic/platform=iOS Simulator'` или `-destination 'generic/platform=iOS'`.
- Формат назначения: `platform=iOS Simulator,name=iPhone 17,OS=26.0` (ключ `OS` необязателен, по умолчанию последняя поддерживаемая версия), для macOS — `platform=macOS,arch=arm64`.
- `-derivedDataPath` задаёт отдельную папку производных данных: удобно для кэша в CI и чистой сборки.
- Переопределение настроек: `CODE_SIGNING_ALLOWED=NO` для сборки без подписи, `SWIFT_TREAT_WARNINGS_AS_ERRORS=YES` и т.п. Пиши их после действия, отдельными аргументами `КЛЮЧ=ЗНАЧЕНИЕ`.
- `-quiet` сокращает вывод; `-showBuildTimingSummary` печатает сводку времени по фазам сборки.
- `-destination-timeout <секунды>` ограничивает ожидание поиска устройства (по умолчанию 30 секунд).

## Шаг 4. Тесты

```sh
xcodebuild test \
  -scheme App \
  -destination 'platform=iOS Simulator,name=iPhone 17' \
  -derivedDataPath .build/DerivedData \
  -resultBundlePath .build/Test.xcresult \
  -enableCodeCoverage YES
```

- `-resultBundlePath` требует, чтобы путь не существовал: удаляй старый `.xcresult` перед запуском.
- `-only-testing:AppTests/PriceTests/testTotal` и `-skip-testing:AppUITests` ограничивают набор; идентификатор имеет вид `TestTarget[/TestClass[/TestMethod]]`.
- `-testPlan <имя>` выбирает план тестирования из схемы; список планов даёт `-showTestPlans`.
- `-parallel-testing-enabled YES` и `-maximum-parallel-testing-workers <N>` управляют параллельным запуском; `-retry-tests-on-failure` с `-test-iterations <N>` помогает только для действительно нестабильных тестов и не заменяет исправление причины.
- Двухшаговый сценарий: `xcodebuild build-for-testing ...`, затем `xcodebuild test-without-building -xctestrun <файл> -destination ...`.
- Для UI-тестов на симуляторе заранее выбери устройство из `-showdestinations`; рантайм симулятора влияет на снапшоты и шрифты.

## Шаг 5. Разбор результатов и покрытия

```sh
xcrun xcresulttool get test-results summary --path .build/Test.xcresult
xcrun xccov view --report .build/Test.xcresult
xcrun xccov view --report --json .build/Test.xcresult > coverage.json
```

- `xcresulttool get test-results summary` печатает сводку в JSON; `--format json` можно указывать явно, если нужен машинный разбор.
- Покрытие по файлам и функциям даёт `xccov view --report`; для порогов в CI разбирай JSON и сравнивай с целевым значением.
- Подробности по типам и тестам доступны в подкомандах `xcresulttool get test-results` (смотри `xcrun xcresulttool get test-results --help` в установленной версии Xcode).

## Шаг 6. Пакеты в Xcode-проекте

```sh
xcodebuild -resolvePackageDependencies -scheme App -project App.xcodeproj
xcodebuild -resolvePackageDependencies -scheme App -project App.xcodeproj \
  -clonedSourcePackagesDirPath .build/SourcePackages
```

- Разрешённые версии хранятся в `*.xcodeproj/project.xcworkspace/xcshareddata/swiftpm/Package.resolved`; коммить этот файл.
- `-clonedSourcePackagesDirPath` выносит клон зависимостей в отдельную папку — удобно кэшировать в CI.
- Xcode требует подтверждения плагинов и макросов. Флаги `-skipPackagePluginValidation` и `-skipMacroValidation` отключают эту проверку: применяй только в доверенной CI и только для проверенных зависимостей (см. [безопасность](security.md)).

## Шаг 7. Симуляторы и устройства

```sh
xcrun simctl list devices available
xcrun simctl boot "iPhone 17"
xcrun simctl bootstatus <UDID> -b
xcrun simctl openurl booted "myapp://orders/42"
xcrun simctl io booted screenshot screenshot.png
xcrun simctl shutdown all
xcrun devicectl list devices
```

- `bootstatus <UDID> -b` загружает симулятор, если он не запущен, и ждёт готовности — это правильный барьер в CI перед установкой и тестами.
- `simctl erase <UDID>` возвращает симулятор к чистому состоянию; `simctl list devices available` показывает только устройства с установленным рантаймом.
- Физические устройства в Xcode 15 и новее перечисляет `xcrun devicectl list devices`.

## Шаг 8. Подпись и архивация

```sh
security find-identity -v -p codesigning
xcodebuild archive \
  -scheme App \
  -configuration Release \
  -destination 'generic/platform=iOS' \
  -archivePath .build/App.xcarchive
xcodebuild -exportArchive \
  -archivePath .build/App.xcarchive \
  -exportPath .build/export \
  -exportOptionsPlist ExportOptions.plist
```

- Проверь настройки подписи в `-showBuildSettings`: `CODE_SIGN_STYLE`, `DEVELOPMENT_TEAM`, `CODE_SIGN_IDENTITY`, `PROVISIONING_PROFILE_SPECIFIER`.
- Для автоматической подписи в CI добавь `-allowProvisioningUpdates`; для доступа к Apple Developer без интерактивного входа используй ключ App Store Connect (`-authenticationKeyPath`, `-authenticationKeyID`, `-authenticationKeyIssuerID`).
- Секреты подписи (сертификаты, ключи, пароли) не хранятся в репозитории и не попадают в логи сборки: передавай их через переменные окружения и секреты CI (см. [безопасность](security.md)).
- `ExportOptions.plist` описывает способ экспорта (App Store, ad-hoc, development); его содержимое сверяй с актуальной документацией Xcode.

## Шаг 9. Санитайзеры и диагностика

```sh
xcodebuild test -scheme App -destination 'platform=iOS Simulator,name=iPhone 17' \
  -enableAddressSanitizer YES
xcodebuild test -scheme App -destination 'platform=iOS Simulator,name=iPhone 17' \
  -enableThreadSanitizer YES
```

- `-enableAddressSanitizer YES`, `-enableThreadSanitizer YES`, `-enableUndefinedBehaviorSanitizer YES` включают соответствующие санитайзеры для действия схемы; они замедляют работу, поэтому не являются обычными флагами ежедневной сборки.
- Профилирование — отдельный процесс, см. [производительность](performance.md).

## Шаг 10. Читаемый вывод и CI

```sh
set -o pipefail
xcodebuild build -scheme App -destination 'generic/platform=iOS Simulator' \
  | xcbeautify
```

- `xcbeautify` форматирует вывод `xcodebuild` и `swift test`; `--renderer github-actions` добавляет аннотации GitHub Actions, есть рендереры `teamcity` и `azure-devops-pipelines`.
- Для параллельного тестирования и многострочных потоков используй небуферизованный вывод: `NSUnbufferedIO=YES xcodebuild ... 2>&1 | xcbeautify`.
- Без `set -o pipefail` конвейер вернёт код `xcbeautify`, а не `xcodebuild`, и ошибка сборки потеряется.
- Готовый конвейер CI собран в [руководстве по CI](ci.md).

## Чек-лист перед сдачей

- [ ] Версия Xcode и SDK проверены; команды используют общие схемы и существующие назначения из `-showdestinations`.
- [ ] Сборка воспроизводится с `-derivedDataPath` и не зависит от локального DerivedData.
- [ ] Тесты запущены с `-resultBundlePath`, покрытие снято и разобрано через `xccov`.
- [ ] `Package.resolved` закоммичен; проверка плагинов и макросов отключена только при обоснованной необходимости.
- [ ] Подпись настроена без хранения секретов в репозитории; `-allowProvisioningUpdates` и ключ API используются только в доверенной CI.
- [ ] Вывод сборки читается через `xcbeautify`, конвейер использует `set -o pipefail`.
