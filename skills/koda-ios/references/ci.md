# CI для iOS-приложения

Непрерывная интеграция iOS-проекта требует macOS-раннера с Xcode, стабильной схемы, симулятора, подписи для архива и защиты секретов. Локальные команды и `xcodebuild` описаны в навыке `koda-swift` ([сборка](../../koda-swift/references/xcode-build.md), [CI](../../koda-swift/references/ci.md)); здесь — практическая настройка пайплайна.

## Шаг 1. Подготовь проект к CI

- Храни общие схемы в `xcshareddata/xcschemes`, а не только в пользовательских данных Xcode.
- Зафиксируй версии Swift-пакетов в `Package.resolved`.
- Не используй `-allowProvisioningUpdates` без необходимости в CI: подпись должна быть воспроизводимой.
- Убери из репозитория сертификаты, профили, `.p12`, `.mobileprovision` и ключи.
- Проверь, что `xcodebuild -list` и `xcodebuild -showdestinations` работают на чистой машине.
- Для тестов используй test plans и фиксированные названия симуляторов или `OS=latest`.

## Шаг 2. Выбери раннер и Xcode

- GitHub Actions: `runs-on: macos-15` или актуальный macOS-раннер; выбери Xcode через `sudo xcode-select -s /Applications/Xcode_<версия>.app` или `xcodes`.
- GitLab CI: macOS-раннер с установленным Xcode и симуляторами.
- Xcode Cloud: если проект размещён в App Store Connect и нужен встроенный пайплайн Apple.
- Зафиксируй версию Xcode в матрице и обновляй её вместе с проектом. Не полагайся на Xcode по умолчанию на раннере.

```yaml
name: iOS CI

on:
  push:
    branches: [main]
  pull_request:

jobs:
  build-and-test:
    runs-on: macos-15
    steps:
      - uses: actions/checkout@v4

      - name: Select Xcode
        run: sudo xcode-select -s /Applications/Xcode_16.app

      - name: Show version
        run: xcodebuild -version && xcrun simctl list runtimes

      - name: Resolve packages
        run: xcodebuild -resolvePackageDependencies -project App.xcodeproj -scheme App

      - name: Build and test
        run: |
          xcodebuild test \
            -project App.xcodeproj \
            -scheme App \
            -destination 'platform=iOS Simulator,name=iPhone 16,OS=latest' \
            -resultBundlePath build/TestResults.xcresult \
            -enableCodeCoverage YES
```

Название симулятора и версия Xcode в примере приведены для ориентира: проверь доступные значения на раннере через `xcrun simctl list devices available`.

## Шаг 3. Кэширование

- Кэшируй DerivedData, `.build`, Swift Package Manager cache и `~/Library/Caches/org.swift.swiftpm`, если это ускоряет сборку.
- Ключ кэша привязывай к `Package.resolved`, версии Xcode и `project.pbxproj`.
- Не кэшируй секреты, сертификаты и профили подписи.
- Очищай кэш при обновлении Xcode или Swift-пакетов, если появляются странные ошибки.

```yaml
      - name: Cache SwiftPM
        uses: actions/cache@v4
        with:
          path: |
            ~/Library/Caches/org.swift.swiftpm
            ~/Library/Developer/Xcode/DerivedData
          key: ${{ runner.os }}-xcode-${{ hashFiles('**/Package.resolved', '**/*.xcodeproj/project.pbxproj') }}
```

## Шаг 4. Линтеры и статический анализ

```sh
swiftlint lint --strict --reporter xcode
swiftformat --lint .
```

- Запускай линтеры отдельным шагом и делай их ошибки блокирующими, если проект это поддерживает.
- Не включай автоисправление в CI без явного шага, который создаёт коммит или патч.
- Проверяй, что предупреждения компилятора не превращаются в игнорируемые; для критичных целей можно использовать `SWIFT_TREAT_WARNINGS_AS_ERRORS`.
- Для зависимостей запускай аудит и проверку лицензий, если они настроены.

## Шаг 5. Подпись и архив

Для сборки на симулятор подпись не нужна. Для архива и TestFlight:

- создай сертификат и профили для приложения и расширений;
- импортируй сертификат и профиль в CI из секретов;
- используй `xcodebuild archive` с `CODE_SIGN_STYLE=Manual`, `DEVELOPMENT_TEAM`, `PROVISIONING_PROFILE_SPECIFIER` или `ExportOptions.plist`;
- загрузи архив через App Store Connect API, Transporter или `xcodebuild -exportArchive` с `destination=upload`;
- не печатай в логах содержимое сертификатов, профилей и ключей.

```sh
security create-keychain -p "$KEYCHAIN_PASSWORD" build.keychain
security default-keychain -s build.keychain
security unlock-keychain -p "$KEYCHAIN_PASSWORD" build.keychain
security import distribution.p12 -k build.keychain -P "$P12_PASSWORD" -T /usr/bin/codesign
security set-key-partition-list -S apple-tool:,apple: -s -k "$KEYCHAIN_PASSWORD" build.keychain

xcodebuild archive \
  -project App.xcodeproj \
  -scheme App \
  -configuration Release \
  -destination 'generic/platform=iOS' \
  -archivePath build/App.xcarchive \
  -allowProvisioningUpdates

xcodebuild -exportArchive \
  -archivePath build/App.xcarchive \
  -exportOptionsPlist ExportOptions.plist \
  -exportPath build/export \
  -allowProvisioningUpdates
```

Правила:

- Секреты храни в GitHub Secrets, GitLab CI Variables или другом защищённом хранилище; не выводи их в логах.
- Ограничь доступ к задаче подписи и загрузки: она должна запускаться только из защищённых веток или по тегу.
- Проверяй срок действия сертификатов и профилей в CI; уведомляй заранее.
- Для загрузки используй App Store Connect API key с минимальными правами и ротацией.
- Не используй личный Apple ID и пароль в CI.

## Шаг 6. Тесты и артефакты

- Запускай unit- и UI-тесты на симуляторе; для UI-тестов выделяй отдельный job или последовательный шаг.
- Сохраняй `.xcresult`, скриншоты и логи при падении.
- Публикуй отчёт о покрытии, если проект его использует.
- Для релизных сборок сохраняй архив и `dSYM` как артефакт с ограниченным сроком хранения.
- Не публикуй артефакты с секретами и персональными данными.

## Шаг 7. Матрица и расписание

- Проверяй минимальную и актуальную версии iOS, если проект их поддерживает.
- Запускай полный набор тестов на pull request и релизных ветках; для ночных сборок можно добавить UI-тесты и Instruments-проверки.
- Обновляй Xcode и симуляторы по расписанию, но фиксируй версию в CI, чтобы сборки были воспроизводимыми.
- Проверяй, что новый Xcode не ломает сборку и не меняет поведение API.

## Чек-лист перед сдачей

- [ ] Проект имеет общие схемы, зафиксированные `Package.resolved` и воспроизводимую команду `xcodebuild test`.
- [ ] CI выбирает нужную версию Xcode и доступный симулятор; названия не захардкожены без проверки.
- [ ] Кэш настроен по `Package.resolved` и версии Xcode; секреты в кэш не попадают.
- [ ] Линтеры и тесты запускаются в CI; результаты и `.xcresult` сохраняются при падении.
- [ ] Подпись и загрузка в TestFlight выполняются только в защищённой задаче с секретами.
- [ ] Сертификаты, профили и ключи не хранятся в репозитории и не выводятся в логах.
- [ ] Архив и `dSYM` сохраняются для релизных сборок; после обновления Xcode пайплайн проверен.
