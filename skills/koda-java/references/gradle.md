# Gradle: сборка, зависимости и публикация

Руководство для проектов на Gradle: обёртка, Kotlin DSL, каталог версий, toolchain, кэширование и публикация.

## Обёртка и версии

Используй `./gradlew` из репозитория. Версия Gradle закреплена в `gradle/wrapper/gradle-wrapper.properties`. Проверь совместимость Gradle с JDK по [матрице совместимости](https://docs.gradle.org/current/userguide/compatibility.html): Gradle запускается на одной JVM, а компилировать проект может на другой через toolchain.

Команды:

```bash
./gradlew --version
./gradlew tasks
./gradlew build
./gradlew check
./gradlew dependencies
./gradlew dependencyInsight --dependency jackson-databind --configuration runtimeClasspath
./gradlew test --tests 'com.example.ServiceTest'
./gradlew clean build --no-daemon
```

Для CI предпочитай `--no-daemon` и `--console=plain`; для локальной разработки daemon полезен.

## Kotlin DSL и структура

- Предпочитай `build.gradle.kts` и `settings.gradle.kts` (Kotlin DSL с типобезопасностью). Groovy DSL допустим в существующих проектах, не переписывай без причины.
- Подключай плагины через блок `plugins { ... }` с версиями, а не через legacy `apply plugin`.
- Общие настройки подпроектов выноси в convention-плагины (`buildSrc/` или `build-logic/`), а не копируй между модулями.
- Используй `settings.gradle.kts`: `pluginManagement`, `dependencyResolutionManagement` с `repositoriesMode.set(RepositoriesMode.FAIL_ON_PROJECT_REPOS)`, чтобы репозитории были в одном месте.

## Версии и зависимости

- Каталог версий `gradle/libs.versions.toml` — единый источник версий:

```toml
[versions]
jackson = "<актуальная версия из Maven Central>"

[libraries]
jackson-databind = { module = "com.fasterxml.jackson.core:jackson-databind", version.ref = "jackson" }

[plugins]
spotless = { id = "com.diffplug.spotless", version = "<актуальная версия плагина>" }
```

- BOM и платформы подключай через `platform()`:

```kotlin
dependencies {
    implementation(platform("org.junit:junit-bom:<версия>"))
    testImplementation("org.junit.jupiter:junit-jupiter")
}
```

- Для библиотек используй `java-library` и разделяй `api` (публичный API) и `implementation` (внутренние зависимости).
- Не дублируй одну зависимость с разными версиями; разрешай конфликты через платформы, `constraints` или `resolutionStrategy` осознанно.
- Проверяй транзитивные зависимости через `dependencies` и `dependencyInsight`.
- Для воспроизводимости можно включить `dependencyLocking` и закоммитить файлы блокировки; решай это вместе с командой.

## Toolchain и компиляция

Toolchain задаёт JDK для компиляции и тестов независимо от JDK, на котором запущен Gradle:

```kotlin
java {
    toolchain {
        languageVersion.set(JavaLanguageVersion.of(21))
    }
}

tasks.withType<JavaCompile>().configureEach {
    options.release.set(21)
    options.compilerArgs.addAll(listOf("-Xlint:all,-processing", "-parameters"))
}
```

- `options.release` ограничивает API целевой версией; не смешивай его с `sourceCompatibility`/`targetCompatibility` без понимания разницы.
- Если toolchain не установлен, Gradle может попытаться скачать JDK (при настроенных `toolchainResolver`); в закрытых средах укажи локальные JDK.
- Настройки тестов: `tasks.test { useJUnitPlatform() }`, см. [тестирование](testing.md).

## Кэши и производительность

- Configuration cache: запусти `./gradlew help --configuration-cache` и исправь несовместимости, затем включи в `gradle.properties`: `org.gradle.configuration-cache=true`.
- Build cache: `org.gradle.caching=true`; не кэшируй задачи с побочными эффектами и секретами.
- Параллельная сборка: `org.gradle.parallel=true`, `org.gradle.workers.max` по числу ядер.
- В CI кэшируй `~/.gradle/caches`, `~/.gradle/wrapper` по хэшу `gradle-wrapper.properties`, `libs.versions.toml` и скриптов сборки.
- Не отключай кэш глобально ради «чистоты»: используй `clean` точечно.

## Публикация

- Плагин `maven-publish`: публикации (`MavenPublication`), `groupId`/`artifactId`/`version`, POM-метаданные (лицензия, SCM, разработчики).
- Для библиотек публикуй `sourcesJar` и `javadocJar`.
- Подписи — плагин `signing` с GPG-ключом из секретов CI.
- Репозитории публикации задавай в `publishing.repositories`, учётные данные берите из переменных окружения/`gradle.properties` вне репозитория.
- Версии без `SNAPSHOT` не перезаписывай; проверь артефакты перед публикацией (`./gradlew publishToMavenLocal` и осмотр POM).

## Проверка результата

- [ ] Сборка идёт через `./gradlew`, версия Gradle и плагинов закреплена.
- [ ] Версии зависимостей централизованы (каталог версий/платформы), дубликатов нет.
- [ ] Toolchain и `options.release` соответствуют целевой JDK.
- [ ] `./gradlew check` проходит, конфигурационный кэш не ломается.
- [ ] Секреты не хранятся в `gradle.properties` и build-скриптах.
