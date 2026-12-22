# CI для Java-проектов

Руководство по настройке сборки, проверок и кэширования в CI для Maven и Gradle.

## Общие правила

- Используй ту же JDK и ту же обёртку сборщика, что и локально; не полагайся на предустановленную версию JDK в образе агента.
- Запускай те же команды, что и разработчик: `./mvnw verify` или `./gradlew check`.
- Порядок шагов: быстрые проверки (формат, компиляция) → тесты → тяжёлые проверки (SpotBugs, PMD, Dependency-Check, Testcontainers).
- Кэшируй `~/.m2/repository` или `~/.gradle/caches` по хэшу файлов сборки.
- Сохраняй отчёты тестов и анализа как артефакты; не проглатывай ошибки через `|| true`.
- В pull request из форков не раскрывай секреты; ограничивай права токена (`permissions: contents: read`).
- Для внешних действий фиксируй мажорную версию или SHA, проверяй поставщика.

## GitHub Actions

Пример для Maven:

```yaml
name: ci

on:
  push:
    branches: [main]
  pull_request:

permissions:
  contents: read

jobs:
  build:
    runs-on: ubuntu-latest
    steps:
      - uses: actions/checkout@v4

      - uses: actions/setup-java@v4
        with:
          distribution: temurin
          java-version: "21"
          cache: maven

      - name: Build and verify
        run: ./mvnw -B -ntp verify

      - name: Upload test reports
        if: always()
        uses: actions/upload-artifact@v4
        with:
          name: test-reports
          path: "**/target/surefire-reports/**"
```

Для Gradle замени шаги на:

```yaml
      - uses: actions/setup-java@v4
        with:
          distribution: temurin
          java-version: "21"
          cache: gradle

      - name: Build and check
        run: ./gradlew --no-daemon --console=plain check
```

- Матрица JDK (`strategy.matrix.java: [21, 25]`) полезна для библиотек, если проект заявляет поддержку нескольких версий.
- Версию JDK можно брать из файла: `java-version-file: .java-version` (поддерживается в `actions/setup-java@v4`).
- Для Testcontainers на `ubuntu-latest` Docker доступен; на других раннерах проверь наличие Docker.
- Отдельный ночной запуск уместен для OWASP Dependency-Check: база уязвимостей обновляется часто, а скан долгий. Передавай ключ NVD через `secrets.NVD_API_KEY` и `-DnvdApiKeyEnvironmentVariable=NVD_API_KEY`.
- Кэш Maven/Gradle из `setup-java` достаточен для большинства случаев; не кэшируй `target/` и `build/` целиком между разными коммитами.

## GitLab CI

```yaml
image: eclipse-temurin:21-jdk

variables:
  GRADLE_USER_HOME: "$CI_PROJECT_DIR/.gradle"

cache:
  key:
    files:
      - gradle/wrapper/gradle-wrapper.properties
      - gradle/libs.versions.toml
  paths:
    - .gradle/caches
    - .gradle/wrapper

verify:
  script:
    - ./gradlew --no-daemon --console=plain check
  artifacts:
    when: always
    reports:
      junit: "**/build/test-results/test/*.xml"
```

Для Maven замени кэш на `.m2/repository` (`MAVEN_OPTS: "-Dmaven.repo.local=$CI_PROJECT_DIR/.m2/repository"`) и команду на `./mvnw -B -ntp verify`.

## Проверки перед слиянием

Минимальный набор для Java-проекта:

- [ ] Компиляция с `--release`/toolchain и предупреждениями.
- [ ] Форматирование и стиль (`spotless:check`/`spotlessCheck` или `checkstyle:check`).
- [ ] Статический анализ (Error Prone, SpotBugs, PMD — что принято в проекте).
- [ ] Модульные тесты и интеграционные тесты (при наличии Docker).
- [ ] Покрытие JaCoCo с согласованным порогом.
- [ ] Аудит зависимостей (Dependency-Check/OSV/Grype) — на PR или по расписанию.
- [ ] Сборка Docker-образа (если есть) с теми же версиями JDK и без секретов в слоях.
