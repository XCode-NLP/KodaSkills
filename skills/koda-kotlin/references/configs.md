# Примеры конфигураций Kotlin-проекта

Здесь собраны готовые фрагменты конфигураций. Адаптируй их под существующий проект, а не копируй вслепую: версии бери из `gradle/libs.versions.toml`, плагины — из уже используемого набора. Актуальные версии инструментов сверяй с Maven Central и документацией.

## `.editorconfig` для ktlint

```ini
root = true

[*]
charset = utf-8
end_of_line = lf
insert_final_newline = true
indent_style = space
indent_size = 4
trim_trailing_whitespace = true

[*.{kt,kts}]
max_line_length = 120
ktlint_code_style = ktlint_official
```

- `ktlint_code_style` принимает `ktlint_official`, `intellij_idea` или `android_studio`. Выбери один и не меняй без причины.
- Не отключай правила без записи причины; список отключений держи рядом с правилом.
- Копия файла лежит в [assets/.editorconfig](../assets/.editorconfig).

## `config/detekt/detekt.yml`

```yaml
build:
  maxIssues: 0
  excludeCorrectable: false

config:
  validation: true
  warningsAsErrors: false

complexity:
  LongParameterList:
    functionThreshold: 6
    constructorThreshold: 7
  TooManyFunctions:
    thresholdInFiles: 15

style:
  MaxLineLength:
    maxLineLength: 120
  MagicNumber:
    ignoreNumbers: ['-1', '0', '1', '2']
```

- Подключай через `buildUponDefaultConfig = true`, чтобы сохранить остальные правила detekt.
- Для унаследованного кода добавь `baseline` и не пополняй его новыми нарушениями.
- Копия файла лежит в [assets/detekt.yml](../assets/detekt.yml).

## `gradle.properties`

```properties
org.gradle.jvmargs=-Xmx2g -Dfile.encoding=UTF-8
org.gradle.parallel=true
org.gradle.caching=true
org.gradle.configuration-cache=true
kotlin.code.style=official
```

- `org.gradle.configuration-cache=true` может конфликтовать со старыми плагинами; проверяй `./gradlew help` после включения.
- Секреты в `gradle.properties` проекта не храни: только в `~/.gradle/gradle.properties` или переменных окружения.
- Копия файла лежит в [assets/gradle.properties](../assets/gradle.properties).

## `gradle/libs.versions.toml`

```toml
[versions]
kotlin = "<версия Kotlin>"
coroutines = "<версия kotlinx.coroutines>"
serialization = "<версия kotlinx.serialization>"
junit = "<версия JUnit 5>"
mockk = "<версия MockK>"
turbine = "<версия Turbine>"
ktlint = "<версия плагина ktlint>"
detekt = "<версия плагина detekt>"
kover = "<версия Kover>"

[libraries]
kotlinx-coroutines-core = { module = "org.jetbrains.kotlinx:kotlinx-coroutines-core", version.ref = "coroutines" }
kotlinx-coroutines-test = { module = "org.jetbrains.kotlinx:kotlinx-coroutines-test", version.ref = "coroutines" }
kotlinx-serialization-json = { module = "org.jetbrains.kotlinx:kotlinx-serialization-json", version.ref = "serialization" }
junit-jupiter = { module = "org.junit.jupiter:junit-jupiter", version.ref = "junit" }
mockk = { module = "io.mockk:mockk", version.ref = "mockk" }
turbine = { module = "app.cash.turbine:turbine", version.ref = "turbine" }

[bundles]
testing = ["kotlinx-coroutines-test", "junit-jupiter", "mockk", "turbine"]

[plugins]
kotlin-jvm = { id = "org.jetbrains.kotlin.jvm", version.ref = "kotlin" }
kotlin-multiplatform = { id = "org.jetbrains.kotlin.multiplatform", version.ref = "kotlin" }
kotlin-serialization = { id = "org.jetbrains.kotlin.plugin.serialization", version.ref = "kotlin" }
ktlint = { id = "org.jlleitschuh.gradle.ktlint", version.ref = "ktlint" }
detekt = { id = "io.gitlab.arturbosch.detekt", version.ref = "detekt" }
kover = { id = "org.jetbrains.kotlinx.kover", version.ref = "kover" }
```

- Не оставляй угловые скобки в реальном файле: подставь версии из Maven Central и Gradle Plugin Portal.
- Версии плагинов качества и Kotlin проверяй на совместимость с целевой версией Gradle.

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

## `build.gradle.kts` модуля Kotlin/JVM

```kotlin
import org.jetbrains.kotlin.gradle.dsl.JvmTarget

plugins {
    alias(libs.plugins.kotlin.jvm)
    alias(libs.plugins.kotlin.serialization)
    alias(libs.plugins.ktlint)
    alias(libs.plugins.detekt)
    alias(libs.plugins.kover)
    `maven-publish`
}

kotlin {
    explicitApi()
    jvmToolchain(17)
    compilerOptions {
        jvmTarget.set(JvmTarget.fromTarget("17"))
        allWarningsAsErrors.set(true)
        progressiveMode.set(true)
    }
}

dependencies {
    implementation(libs.kotlinx.coroutines.core)
    implementation(libs.kotlinx.serialization.json)

    testImplementation(kotlin("test"))
    testImplementation(libs.bundles.testing)
}

tasks.test {
    useJUnitPlatform()
}

detekt {
    buildUponDefaultConfig = true
    config.setFrom(files("config/detekt/detekt.yml"))
    baseline = file("config/detekt/baseline.xml")
}

kover {
    reports {
        verify {
            rule {
                minBound(80)
            }
        }
    }
}

publishing {
    publications {
        create<MavenPublication>("maven") {
            from(components["java"])
        }
    }
}
```

- Если в проекте уже используется `spotless` или другой форматтер, не добавляй ktlint одновременно с ним.
- `baseline` в detekt подключай только при наличии унаследованного кода; для нового модуля он не нужен.
- `explicitApi()` и `maven-publish` нужны библиотеке, а не приложению.
- Проверь, что задачи `ktlintCheck`, `detekt`, `koverVerify` действительно входят в `check`: `./gradlew check --dry-run`.

## `build.gradle.kts` модуля KMP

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
            implementation(libs.kotlinx.serialization.json)
        }
        commonTest.dependencies {
            implementation(kotlin("test"))
            implementation(libs.kotlinx.coroutines.test)
        }
        jvmTest.dependencies {
            implementation(libs.bundles.testing)
        }
    }
}
```

- В `commonMain` используй только мультиплатформенные библиотеки; JVM-специфичные тесты и моки подключай в `jvmTest`.
- Для Android-цели применяй плагин `com.android.kotlin.multiplatform.library` и сверься с документацией его версии.
- Публикацию KMP настраивай через `maven-publish`; плагин сам создаёт публикации по целям.

## Проверка перед коммитом конфигурации

```bash
./gradlew help --warning-mode all
./gradlew check --dry-run
./gradlew :module:compileKotlin
./gradlew check
```

- Убедись, что нет предупреждений об устаревании Gradle и Kotlin.
- Проверь, что новые задачи не дублируют существующие проверки проекта.
- Если конфигурация меняет публикацию или зависимости, согласуй это с [аудитом безопасности](security-audit.md).
