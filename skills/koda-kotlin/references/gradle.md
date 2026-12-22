# Gradle и Kotlin DSL

Руководство описывает сборку Kotlin-проектов на Gradle: обёртку, каталог версий, плагины, опции компилятора, зависимости, Kotlin Multiplatform, публикацию и воспроизводимость. Перед правками определи версии Gradle, Kotlin и JDK командой `./gradlew -v` и сверь совместимость с [матрицей совместимости Gradle](https://docs.gradle.org/current/userguide/compatibility.html) и [релизами Kotlin](https://kotlinlang.org/docs/releases.html). Не фиксируй версии в навыке: бери их из проекта и первоисточников.

## Шаг 1. Инвентаризация сборки

```bash
./gradlew -v
./gradlew projects
./gradlew tasks --all
```

Проверь:

- `gradle/wrapper/gradle-wrapper.properties` — версия Gradle и `distributionSha256Sum`;
- `settings.gradle.kts` — плагины, репозитории, список модулей;
- `gradle/libs.versions.toml` — версии Kotlin, плагинов и библиотек;
- `build.gradle.kts` каждого модуля — плагины, `compilerOptions`, `dependencies`, `test`;
- `gradle.properties` — параметры JVM, кэш, configuration cache, `kotlin.code.style`;
- CI — какие задачи и на каких JDK запускаются.

Если в проекте есть собственные задачи (`./gradlew check`, `./gradlew verify`), используй их, а не придумывай новые.

## Обёртка Gradle

- Всегда запускай сборку через `./gradlew` (в Windows — `gradlew.bat`), а не через системный `gradle`.
- Фиксируй версию в `gradle/wrapper/gradle-wrapper.properties` и коммить `gradlew`, `gradlew.bat`, `gradle/wrapper/gradle-wrapper.jar`.
- Указывай `distributionSha256Sum` для `distributionUrl` и обновляй обёртку штатной командой:

```bash
./gradlew wrapper --gradle-version <версия> --gradle-distribution-sha256-sum <сумма>
```

- В CI проверяй целостность обёртки (например, действием `gradle/actions/wrapper-validation`).

## `settings.gradle.kts`

```kotlin
pluginManagement {
    repositories {
        gradlePluginPortal()
        mavenCentral()
        google()
    }
}

dependencyResolutionManagement {
    repositoriesMode.set(RepositoriesMode.FAIL_ON_PROJECT_REPOS)
    repositories {
        mavenCentral()
        google()
    }
}

rootProject.name = "my-app"
include(":core", ":app")
```

- `FAIL_ON_PROJECT_REPOS` запрещает объявлять репозитории в модулях — проще контролировать источники зависимостей.
- Подключай только доверенные HTTPS-репозитории; не используй `jcenter()` и `allowInsecureProtocol = true`.
- Версии плагинов задавай через каталог версий или `plugins { id(...) version ... }` в корне; не размазывай версии по модулям.

## Каталог версий `gradle/libs.versions.toml`

```toml
[versions]
kotlin = "<версия>"
coroutines = "<версия>"
junit = "<версия>"

[libraries]
kotlinx-coroutines-core = { module = "org.jetbrains.kotlinx:kotlinx-coroutines-core", version.ref = "coroutines" }
kotlinx-coroutines-test = { module = "org.jetbrains.kotlinx:kotlinx-coroutines-test", version.ref = "coroutines" }
junit-jupiter = { module = "org.junit.jupiter:junit-jupiter", version.ref = "junit" }

[bundles]
testing = ["kotlinx-coroutines-test", "junit-jupiter"]

[plugins]
kotlin-jvm = { id = "org.jetbrains.kotlin.jvm", version.ref = "kotlin" }
kotlin-multiplatform = { id = "org.jetbrains.kotlin.multiplatform", version.ref = "kotlin" }
kotlin-serialization = { id = "org.jetbrains.kotlin.plugin.serialization", version.ref = "kotlin" }
```

- Алиасы пиши через дефис: `kotlinx-coroutines-core` доступен как `libs.kotlinx.coroutines.core`, `kotlin-jvm` — как `libs.plugins.kotlin.jvm`.
- Версия из `[versions]` читается как `libs.versions.kotlin.get()`.
- Подключение: `implementation(libs.kotlinx.coroutines.core)`, `testImplementation(libs.bundles.testing)`, `alias(libs.plugins.kotlin.jvm)`.
- Для Kotlin-плагинов с общим `version.ref` используй `alias(libs.plugins.kotlin.jvm)` и `alias(libs.plugins.kotlin.serialization)`; не смешивай каталог с ручными координатами в одном модуле.

## Плагины

- `kotlin("jvm")` — Kotlin/JVM; `kotlin("android")` — Android-модуль вместе с Android Gradle Plugin; `kotlin("multiplatform")` — KMP.
- Плагины компилятора: `kotlin("plugin.serialization")`, `kotlin("plugin.allopen")`, `kotlin("plugin.noarg")`, `kotlin("plugin.compose")` (компилятор Compose с Kotlin 2.0 поставляется плагином Kotlin).
- Инструменты качества: `org.jlleitschuh.gradle.ktlint`, `io.gitlab.arturbosch.detekt`, `org.jetbrains.kotlinx.kover`, `jacoco`.
- Публикация: `maven-publish`, при необходимости `signing`.
- Применяй плагины в блоке `plugins { }`, а не через `buildscript { classpath(...) }`: так проще контролировать версии и совместимость.

## JDK, `jvmTarget` и опции компилятора

- Цепочка инструментов задаётся в `kotlin { jvmToolchain(<версия>) }` или `java { toolchain { languageVersion.set(JavaLanguageVersion.of(<версия>)) } }`. Цепочка инструментов должна совпадать с `jvmTarget` и версией JDK в CI.
- Опции компилятора задавай в типизированном DSL `compilerOptions { }` на трёх уровнях: расширение `kotlin { }`, цель (`jvm { }`, `androidTarget { }`) и задача (`compileKotlin`). Уровень ниже переопределяет уровень выше.
- Блок `kotlinOptions { }` устарел с Kotlin 2.0 — переводи его на `compilerOptions { }`.

```kotlin
import org.jetbrains.kotlin.gradle.dsl.JvmTarget

kotlin {
    explicitApi()
    compilerOptions {
        jvmTarget.set(JvmTarget.fromTarget("17"))
        allWarningsAsErrors.set(true)
        progressiveMode.set(true)
    }
}
```

- Полезные опции: `allWarningsAsErrors` (в CI — обязательно), `progressiveMode` (раньше миграции на новую версию), `optIn` (вместо ручных `-opt-in`), `languageVersion`/`apiVersion` (для постепенного перехода), `jvmTarget`, `jvmDefault` (вместо `-Xjvm-default`), `freeCompilerArgs` (только для того, что не выражено типизированным DSL).
- `explicitApi()` или `explicitApi = ExplicitApiMode.Strict` — обязательные модификаторы видимости и типы в публичном API библиотеки; `explicitApiWarning()` — режим предупреждений. Эквивалент для CLI: `-Xexplicit-api=strict|warning`.
- Для Java-вызовов из Kotlin учитывай `-Xjsr305=strict` (аннотации JSR-305 трактуются как строгие nullability); добавляй через `freeCompilerArgs.add("-Xjsr305=strict")`, если проект использует такие аннотации.

## Зависимости

- Конфигурации: `implementation` (не попадает в публичный API), `api` (только для библиотек, где тип входит в публичный API), `compileOnly`, `runtimeOnly`, `testImplementation`, `testRuntimeOnly`.
- Предпочитай KSP вместо kapt: KSP работает с Kotlin-моделью напрямую и быстрее; kapt оставляй для непереведённых процессоров.
- Для согласованных версий используй BOM: `implementation(platform(libs.some.bom))`; не дублируй версии вручную.
- Тестовые зависимости подключай как `testImplementation(kotlin("test"))` или явные артефакты JUnit 5/Kotest; корутинные тесты — только `testImplementation(libs.kotlinx.coroutines.test)`.
- Разбирай граф зависимостей:

```bash
./gradlew dependencies --configuration runtimeClasspath
./gradlew dependencyInsight --dependency <имя> --configuration runtimeClasspath
```

- Не используй динамические версии (`+`, `latest.release`, `SNAPSHOT`) в приложениях; `resolutionStrategy.force` и `exclude` применяй точечно и с комментарием.
- Зависимости и плагины фиксируй: см. [безопасность](security-audit.md#шаг-3-цепочка-поставок-и-зависимости).

## Kotlin Multiplatform (KMP)

```kotlin
plugins {
    alias(libs.plugins.kotlin.multiplatform)
}

kotlin {
    jvm()
    iosArm64()
    iosSimulatorArm64()

    sourceSets {
        commonMain.dependencies {
            implementation(libs.kotlinx.coroutines.core)
        }
        commonTest.dependencies {
            implementation(kotlin("test"))
        }
    }
}
```

- Цели объявляются функциями (`jvm()`, `js { browser() }`, `wasmJs()`, `iosArm64()`, `macosArm64()`, `linuxX64()`, `mingwX64()`). Android-цель подключается через плагин `com.android.kotlin.multiplatform.library`; вариант `androidTarget` используется в проектах на прежних версиях Android Gradle Plugin — сверься с документацией своей версии.
- Общий код в `commonMain`, платформенные реализации — в `jvmMain`, `iosMain`, `nativeMain` и т.д. Иерархия наборов исходников задаётся шаблоном по умолчанию; не дублируй зависимости по всем платформам.
- `expect`/`actual` применяй для платформенных API. В `commonMain` нельзя использовать `java.*` и JVM-специфичные библиотеки: выбирай мультиплатформенные (`kotlinx.*`) или прячь за `expect`.
- Тесты: `commonTest` с `kotlin("test")`; платформенные тесты — в соответствующих наборах. Учитывай, что не все JVM-библиотеки (MockK, JUnit) доступны в общем коде.
- Фреймворки для iOS и JVM-артефакты публикуй через `maven-publish`; для Kotlin/Native следи за размером бинарника и настройками `binaries.framework { }`.

## Публикация

- Применяй `maven-publish` в модуле-библиотеке. Для Kotlin/JVM публикация собирается из компонента `java`:

```kotlin
plugins {
    `maven-publish`
}

publishing {
    publications {
        create<MavenPublication>("maven") {
            from(components["java"])
        }
    }
}
```

- В KMP плагин сам создаёт публикации по целям и корневую `kotlinMultiplatform`; донастрой `pom` через `publications.withType<MavenPublication> { pom { ... } }`.
- Координаты (`groupId`, `artifactId`, `version`), лицензия, SCM и описание в `pom` обязательны для публичных библиотек.
- Подпись артефактов — через `signing`; ключи и пароли бери из переменных окружения или `~/.gradle/gradle.properties`, но не из файлов проекта.
- Публикацию в репозиторий настраивай отдельной задачей/профилем и запускай в CI только по тегу или ручному запуску.

## Воспроизводимость и гигиена сборки

- В `gradle.properties`:

```properties
org.gradle.jvmargs=-Xmx2g -Dfile.encoding=UTF-8
org.gradle.parallel=true
org.gradle.caching=true
org.gradle.configuration-cache=true
kotlin.code.style=official
```

  `org.gradle.configuration-cache=true` может конфликтовать с плагинами — включай и проверяй `./gradlew help`; при ошибке исправляй несовместимость, а не отключай кэш навсегда.

- Проверяй метаданные проверки зависимостей: `gradle/verification-metadata.xml` и `./gradlew --write-verification-metadata sha256 help` (подробнее — в [аудите безопасности](security-audit.md)).
- Фиксируй транзитивные зависимости через `dependencyLocking { lockAllConfigurations() }` и `./gradlew dependencies --write-locks`, если политика проекта это требует.
- Для диагностики используй `--warning-mode all`, `--stacktrace`, `--info`, `--profile`; для ускорения — точечные задачи (`./gradlew :core:test`), а не `clean build`.
- Не отключай проверку актуальности задач (`outputs.upToDateWhen { false }`) и не печатай отладочную информацию через `println` в логике сборки — используй логгер Gradle и ленивые `providers`.

## Полезные команды

```bash
./gradlew -v                                  # версии Gradle, Kotlin, JVM
./gradlew projects                            # список модулей
./gradlew tasks --all                         # все задачи
./gradlew :module:compileKotlin               # компиляция модуля
./gradlew :module:test                        # тесты модуля
./gradlew check                               # проверки модуля
./gradlew build                               # сборка и проверки
./gradlew dependencies --configuration runtimeClasspath
./gradlew dependencyInsight --dependency <имя> --configuration runtimeClasspath
./gradlew --warning-mode all help             # предупреждения об устаревании Gradle
./gradlew --refresh-dependencies              # только при необходимости обновить кэш
```

## Контрольный список

- [ ] Сборка идёт через `./gradlew`, версия Gradle и сумма обёртки зафиксированы.
- [ ] Версии плагинов и библиотек заданы в каталоге версий или в одном месте.
- [ ] `compilerOptions` используется вместо устаревшего `kotlinOptions`.
- [ ] `jvmTarget` совпадает с версией JDK и цепочкой инструментов.
- [ ] Репозитории только доверенные, HTTPS, без динамических версий.
- [ ] Для библиотеки включён `explicitApi()`, для CI — `allWarningsAsErrors`.
- [ ] Сборка воспроизводима: обёртка, проверка зависимостей, при необходимости lock-файлы.
