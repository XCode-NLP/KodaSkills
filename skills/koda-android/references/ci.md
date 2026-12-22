# CI для Android-проектов

Руководство описывает конвейер сборки Android-приложения в GitHub Actions и GitLab CI: кэш Gradle, линтеры, тесты, сборка AAB, эмулятор и секреты подписи. Пример workflow — в [assets/github-actions-android.yml](../assets/github-actions-android.yml).

Перед настройкой проверь, что уже есть в проекте: версию JDK (`.java-version`, `gradle.properties`, `jvmToolchain`), задачи Gradle, наличие `gradlew`, конфигурацию подписи и требования команды.

## Общие принципы

- Конвейер должен воспроизводить локальную сборку: те же задачи, JDK и переменные окружения.
- Разделяй быстрые проверки (lint, unit-тесты) и долгие (инструментальные тесты, сборка release) по отдельным заданиям.
- Кэшируй Gradle и Android SDK, но не кэшируй результаты сборки между разными ветками без необходимости.
- Секреты передавай только в защищённые задания и не выводи в лог; маскируй значения.
- Фиксируй мажорные версии действий или коммиты (SHA) — это снижает риск подмены зависимости в цепочке поставок.
- Ограничивай права токена (`permissions: contents: read`), если публикация не требуется.

## GitHub Actions

Пример полного workflow — в [assets/github-actions-android.yml](../assets/github-actions-android.yml). Ключевые шаги:

```yaml
jobs:
  build:
    runs-on: ubuntu-latest
    steps:
      - uses: actions/checkout@v4
      - uses: actions/setup-java@v4
        with:
          distribution: temurin
          java-version-file: .java-version
      - uses: gradle/actions/setup-gradle@v4
      - run: ./gradlew :app:lintDebug :app:testDebugUnitTest
      - run: ./gradlew :app:bundleRelease
```

- JDK задавай из файла проекта (`.java-version`) или матрицы, а не «последней версией»: версия должна совпадать с `jvmToolchain`.
- `gradle/actions/setup-gradle` кэширует зависимости и обёртку; ключ кэша учитывает `gradle/wrapper/gradle-wrapper.properties` и файлы сборки.
- `actions/setup-java` с `cache: gradle` тоже работает, но не дублируй два механизма кэширования.
- Задачи запускай через `./gradlew`, а не через системный `gradle`.
- Отчёты lint и тестов сохраняй артефактами (`app/build/reports/`), чтобы разбирать падения без перезапуска.
- Для инструментальных тестов поднимай эмулятор отдельным заданием (см. ниже) или используй Gradle Managed Devices.

## GitLab CI

```yaml
stages:
  - check
  - build
  - test

variables:
  GRADLE_USER_HOME: "$CI_PROJECT_DIR/.gradle"

check:
  stage: check
  image: <образ с JDK и Android SDK>
  script:
    - ./gradlew :app:lintDebug :app:testDebugUnitTest
  artifacts:
    when: always
    reports:
      junit: app/build/test-results/testDebugUnitTest/*.xml
    paths:
      - app/build/reports/
```

- Выбирай образ с установленным Android SDK и JDK или устанавливай `cmdline-tools` в `before_script` и принимай лицензии.
- Кэшируй `$GRADLE_USER_HOME` и `~/.android` по ключу из файлов Gradle; не кэшируй `app/build`.
- Артефакты: AAB, `mapping.txt`, отчёты lint и тестов; срок хранения задавай явно.
- Защищённые переменные для keystore и паролей доступны только защищённым веткам и тегам.
- Для эмулятора нужен исполнитель с KVM (Linux) или macOS с аппаратной виртуализацией; помечай задания тегами.
- `interruptible: true` для проверок и `resource_group` для релизных заданий, чтобы не запускать две публикации одновременно.

## Кэш Gradle и Android SDK

- Включай в `gradle.properties`: `org.gradle.caching=true`, `org.gradle.configuration-cache=true`, `org.gradle.parallel=true`.
- В CI используй `--build-cache`, если включён удалённый кэш; локальный кэш ускоряет повторные запуски.
- Ключ кэша Gradle: `gradle/wrapper/gradle-wrapper.properties`, `gradle/libs.versions.toml`, `**/*.gradle.kts`, `gradle.properties`.
- Android SDK и образы эмулятора кэшируй отдельно, если CI не предоставляет предустановленный SDK.
- Не кэшируй `~/.gradle/caches` без привязки к версии Gradle и не восстанавливай кэш от несовместимой версии.

## Секреты подписи

- В GitHub Actions храни keystore в base64 в секрете (`ANDROID_KEYSTORE_BASE64`) и декодируй в файл в исполнителе:

```yaml
- name: Decode keystore
  env:
    ANDROID_KEYSTORE_BASE64: ${{ secrets.ANDROID_KEYSTORE_BASE64 }}
  run: echo "$ANDROID_KEYSTORE_BASE64" | base64 --decode > "$RUNNER_TEMP/upload-keystore.jks"
```

- Пароли, алиас и путь передавай через переменные окружения задания; в `build.gradle.kts` читай их из `System.getenv(...)`.
- Удаляй временный keystore после сборки, не загружай его в артефакты.
- Для публикации в Play Console используй сервисный аккаунт с минимальными правами и JSON-ключ в секрете; не храни ключ в репозитории.
- В GitLab CI аналогично используй защищённые переменные и `file`-переменные для keystore.

## Проверки и задачи

- Минимум для каждого pull request: `./gradlew :app:lintDebug :app:testDebugUnitTest`, проверка detekt/ktlint по проекту.
- Сборка release: `./gradlew :app:bundleRelease` с подписью из секретов; для pull request допустима сборка без подписи (`assembleRelease` с `-PskipSigning` или отдельный вариант).
- Инструментальные тесты: `./gradlew :app:connectedDebugAndroidTest` на эмуляторе или задача Gradle Managed Devices.
- Публикация: только по тегу или ручному запуску, после зелёных проверок; загружай AAB в внутренний трек, `mapping.txt` — в Play Console.
- Не публикуй автоматически в production без явного подтверждения: используй поэтапную выкладку и ручной шаг.
- Сохраняй отчёты о тестах и lint даже при падении (`if: always()`), чтобы ошибки были видны в интерфейсе CI.
- Проверяй, что кэш и артефакты не содержат секретов и персональных данных.

## Контрольный список

- [ ] JDK и задачи совпадают с локальной сборкой, используется `./gradlew`.
- [ ] Кэш Gradle настроен и привязан к версии Gradle и файлам сборки.
- [ ] Lint и unit-тесты запускаются на каждом изменении, отчёты сохраняются.
- [ ] Инструментальные тесты вынесены на эмулятор или Managed Devices.
- [ ] Keystore и пароли в секретах, временные файлы удаляются, артефакты не содержат ключей.
- [ ] Публикация в Play запускается вручную или по тегу, с поэтапной выкладкой.
