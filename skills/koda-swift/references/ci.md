# Линтеры, миграции и CI

## Шаг 1. Проверь окружение

```sh
swift --version
xcodebuild -version
xcodebuild -showsdks
xcrun simctl list runtimes
which swiftlint swiftformat
```

Версию Xcode и рантаймов симуляторов сверяй с документацией Apple и выбранным образом CI (см. [сборку Xcode](xcode-build.md)).
Не фиксируй в навыке конкретные номера версий: бери их из `Package.swift`, `*.pbxproj`, `Package.resolved` и матрицы CI.

## Шаг 2. Линтеры и форматирование

`SwiftLint` и `SwiftFormat` обычно подключаются как SPM-плагины или отдельные шаги CI.

```sh
swiftlint lint --strict --reporter xcode
swiftlint lint --quiet
swiftformat --lint .
swiftformat .
```

- `swiftlint lint` только сообщает о проблемах, `--fix` меняет файлы — не применяй автоисправление в CI.
- `swiftformat --lint` возвращает ненулевой код при расхождении форматирования.
- Конфигурация — `.swiftlint.yml` и `.swiftformat` в корне; проверь, какие правила уже настроены, прежде чем менять.
- Если линтеры подключены как плагины SwiftPM, не дублируй их отдельным шагом CI без причины.
- Исключения (`swiftlint:disable`) допустимы точечно и с пояснением, а не на весь файл без оснований.

## Шаг 3. Матрица сборок

Минимальный набор проверок для пакета:

```sh
swift build --configuration debug
swift test --parallel --enable-code-coverage
swift test -c release
```

Для приложения через Xcode:

```sh
xcodebuild build -scheme App -destination 'generic/platform=iOS Simulator' \
  -derivedDataPath .build/dd | xcbeautify
xcodebuild test -scheme App -destination 'platform=iOS Simulator,name=iPhone 17' \
  -derivedDataPath .build/dd -resultBundlePath .build/test.xcresult | xcbeautify
```

- Запускай проверки для всех платформ из `Package.swift` (`platforms:`) и для минимальной поддерживаемой версии ОС.
- Для пакетов без Xcode используй Linux-образ Swift и проверяй кроссплатформенные таргеты, если они заявлены.
- Собирай release-конфигурацию отдельно: она выявляет ошибки оптимизации и предупреждения, скрытые в debug.
- Для нескольких схем или приложений в монорепозитории перебирай их в матрице, а не одной командой.

## Шаг 4. Кэширование и воспроизводимость

- Кэшируй `.build`, `SourcePackages` и `DerivedData` с ключом по `Package.resolved`, версии Xcode и `*.xcodeproj`; при смене ключа кэш должен сбрасываться.
- Не кэшируй сертификаты, профили подписи и ключи API между задачами.
- Зафиксируй `Package.resolved` в репозитории; в CI используй `-clonedSourcePackagesDirPath` или `swift package resolve` до сборки.
- Указывай `-derivedDataPath` в рабочем каталоге, чтобы сборка не зависела от локального DerivedData и легко архивировалась.
- Отключай сетевые обновления пакетов в CI (`swift build --disable-automatic-resolution` или фиксированный `Package.resolved`).

## Шаг 5. GitHub Actions

Пример конвейера для пакета:

```yaml
name: ci

on:
  push:
    branches: [main]
  pull_request:

jobs:
  build:
    runs-on: macos-latest
    steps:
      - uses: actions/checkout@v4
      - name: Версия Swift
        run: swift --version
      - name: Сборка и тесты
        run: |
          set -o pipefail
          swift build
          swift test --parallel --enable-code-coverage
      - name: Линтеры
        run: |
          swiftlint lint --strict --reporter github-actions-logging
          swiftformat --lint .
```

- Для приложений выбирай `runs-on` с нужной версией Xcode (`xcode-select -s /Applications/Xcode_<версия>.app`) и проверяй `xcodebuild -version`.
- Для подписи используй секреты репозитория и временную связку ключей; не выводи сертификаты и пароли в лог.
- Для релизов и TestFlight подключай ключ App Store Connect через секреты, а не интерактивный вход.
- Кэшируй зависимости через `actions/cache` с ключом по `Package.resolved` и версии Xcode.

## Шаг 6. GitLab CI

```yaml
stages: [check]

swift:
  stage: check
  tags: [macos]
  script:
    - swift --version
    - set -o pipefail
    - swift build
    - swift test --parallel --enable-code-coverage
    - swiftlint lint --strict
    - swiftformat --lint .
  cache:
    key:
      files: [Package.resolved]
    paths: [.build]
```

Теги раннеров (`macos`) и образы задаются инфраструктурой проекта; сверь их с доступными раннерами.

## Шаг 7. Миграции

Порядок обновления зависит от проекта, но общий принцип такой:

1. Зафиксируй текущие версии Swift, Xcode, минимальной ОС и зависимостей.
2. Обнови инструменты сборки (Xcode, SwiftPM), затем зависимости по одной, проверяя сборку и тесты.
3. Переводи режим языка постепенно: включай строгую конкурентность (`SWIFT_STRICT_CONCURRENCY`), затем режим Swift 6 для таргетов по очереди.
4. Исправляй предупреждения до ошибок: `@Sendable`, изоляция акторов, `nonisolated`, устаревшие API.
5. Обновляй `platforms:` и `@available` только после проверки, что минимальная версия ОС действительно поднята.
6. Устаревшие API ищи через предупреждения компилятора и `swift package diagnose-api-breaking-changes` для библиотек.

## Шаг 8. Аудит зависимостей

```sh
swift package show-dependencies
swift package resolve
```

- Сверяй пакеты из `Package.resolved` с GitHub Advisories и NVD.
- Проверяй, что зависимости закреплены версиями или диапазонами с верхней границей, а не ветками.
- Помни, что плагины и макросы SwiftPM выполняют код при сборке: подключай только доверенные источники и проверяй их репозитории.
- Для уязвимостей и версий используй официальные источники, а не память: swift.org, GitHub Advisories, NVD, документация Apple.

## Чек-лист перед слиянием

- [ ] Сборка и тесты проходят в debug и release для минимальной поддерживаемой платформы.
- [ ] `swiftlint lint --strict` и `swiftformat --lint .` не дают ошибок.
- [ ] `Package.resolved` обновлён и закоммичен; новых зависимостей из веток нет.
- [ ] Секреты подписи и ключи API передаются только через секреты CI.
- [ ] Кэш CI не содержит сертификатов и профилей подписи.
- [ ] Изменения в режиме языка и минимальной версии ОС отражены в `Package.swift` и `*.pbxproj`.
