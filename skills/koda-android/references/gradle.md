# Структура Android-проекта и Gradle

Руководство описывает Android-специфику сборки: Android Gradle Plugin, структуру модулей, варианты сборки, flavors, подпись, R8 и ресурсы. Общие приёмы Gradle, Kotlin DSL, каталога версий и KMP разобраны в [навыке koda-kotlin](../../koda-kotlin/references/gradle.md) — открой его для обёртки, `compilerOptions`, KSP, воспроизводимости и публикации библиотек.

Версии не фиксируй в навыке: бери их из проекта и сверяй Android Gradle Plugin с [примечаниями к релизам](https://developer.android.com/build/releases/gradle-plugin), а совместимость Gradle, JDK и Kotlin — с таблицами совместимости в той же документации.

## Шаг 1. Инвентаризация сборки

```bash
./gradlew -v
./gradlew projects
./gradlew :app:tasks --all
```

Проверь:

- `gradle/wrapper/gradle-wrapper.properties` — версия Gradle и `distributionSha256Sum`;
- `settings.gradle.kts` — репозитории (`google()`, `mavenCentral()`), `include(...)`, подключение `build-logic`;
- `gradle/libs.versions.toml` — версии AGP, Kotlin, Compose BOM, Hilt, Room, тестовых библиотек;
- `build.gradle.kts` и `app/build.gradle.kts` — плагины, `compileSdk`, `minSdk`, `targetSdk`, `namespace`, `buildTypes`, `productFlavors`, `signingConfigs`, `buildFeatures`;
- `gradle.properties` — `android.useAndroidX`, `android.nonTransitiveRClass`, параметры JVM, кэш, configuration cache;
- CI — какие задачи, JDK и варианты сборки запускаются.

Если в проекте есть собственные задачи (`./gradlew check`, `./gradlew verifyRelease`), используй их, а не придумывай новые.

## Структура проекта

```text
app/                    # точка входа, сборка приложения
  src/main/             # код, ресурсы, AndroidManifest.xml
  src/test/             # unit-тесты JVM
  src/androidTest/      # инструментальные тесты
  src/debug/            # отладочные источники и манифест
  src/release/          # релизные переопределения
core/
  designsystem/         # тема, общие composable и View
  data/                 # репозитории, Room, сеть
  domain/               # use case и модели (если выделен)
feature/
  home/                 # экран или группа экранов
build-logic/            # convention-плагины для модулей
gradle/libs.versions.toml
settings.gradle.kts
```

- `app` оставляй тонким: навигация, DI-граф, сборка и конфигурация. Код экранов и данных выноси в `core` и `feature`.
- Модули подключай через `include(":feature:home")`; зависимости между feature-модулями направляй через `core`, а не друг на друга.
- Convention-плагины в `build-logic` (плагин `kotlin-dsl`) задают общие `compileSdk`, `minSdk`, `targetSdk`, `compileOptions`, `compilerOptions` и тестовые зависимости — так настройки не расходятся по модулям.
- `namespace` в `build.gradle.kts` заменяет атрибут `package` в манифесте; не дублируй пакет в `AndroidManifest.xml`.

## Android Gradle Plugin

- Плагины: `com.android.application` для приложения, `com.android.library` для библиотеки, `com.android.test` для тестового модуля, `com.android.dynamic-feature` для динамических модулей.
- Применяй плагины в блоке `plugins { }` через `alias(libs.plugins.android.application)`, версию держи в `libs.versions.toml`.
- Kotlin-плагин подключай вместе с Android-плагином: `org.jetbrains.kotlin.android`, для Compose с Kotlin 2.0+ — `org.jetbrains.kotlin.plugin.compose`.
- Сверяй минимальную версию Gradle и JDK для выбранной версии AGP: несовпадение проявляется ошибкой конфигурации ещё до компиляции.
- Не отключай проверки AGP (`android.enableJetifier`, `android.nonFinalResIds`) без причины; миграцию на `nonTransitiveRClass` выполняй осознанно.

## Модуль приложения на Kotlin DSL

Пример с заглушками версий из каталога — в [assets/app-build.gradle.kts](../assets/app-build.gradle.kts). Минимальный каркас:

```kotlin
plugins {
    alias(libs.plugins.android.application)
    alias(libs.plugins.kotlin.android)
    alias(libs.plugins.kotlin.compose)
}

android {
    namespace = "ru.example.app"
    compileSdk = libs.versions.compileSdk.get().toInt()

    defaultConfig {
        applicationId = "ru.example.app"
        minSdk = libs.versions.minSdk.get().toInt()
        targetSdk = libs.versions.targetSdk.get().toInt()
        versionCode = 1
        versionName = "1.0.0"
    }

    buildFeatures {
        compose = true
        buildConfig = true
        viewBinding = true
    }

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    buildTypes {
        debug {
            applicationIdSuffix = ".debug"
            isDebuggable = true
        }
        release {
            isMinifyEnabled = true
            isShrinkResources = true
            proguardFiles(
                getDefaultProguardFile("proguard-android-optimize.txt"),
                "proguard-rules.pro",
            )
        }
    }
}

dependencies {
    implementation(platform(libs.androidx.compose.bom))
    implementation(libs.androidx.activity.compose)
    implementation(libs.androidx.compose.material3)
}
```

- `compileSdk` определяет, с какими API ты компилируешь код; `targetSdk` — поведение на новых версиях Android; `minSdk` — минимальная поддерживаемая версия. Не путай их.
- `isMinifyEnabled` и `isShrinkResources` включай в release; в debug они замедляют сборку и мешают отладке.
- `buildConfigField` используй для флагов и базовых URL варианта, но не для секретов: значения `BuildConfig` извлекаются из APK.
- `testOptions { unitTests.isIncludeAndroidResources = true }` нужен для Robolectric; `testOptions { animationsDisabled = true }` помогает инструментальным тестам.
- `packaging { resources { excludes += "/META-INF/{AL2.0,LGPL2.1}" } }` убирает конфликты метаданных, а не маскирует ошибки слияния.

## Каталог версий

```toml
[versions]
agp = "<версия>"
kotlin = "<версия>"
compileSdk = "<число API>"
minSdk = "<число API>"
targetSdk = "<число API>"
composeBom = "<версия>"

[libraries]
androidx-compose-bom = { module = "androidx.compose:compose-bom", version.ref = "composeBom" }
androidx-compose-material3 = { module = "androidx.compose.material3:material3" }
androidx-activity-compose = { module = "androidx.activity:activity-compose", version.ref = "activity" }

[plugins]
android-application = { id = "com.android.application", version.ref = "agp" }
kotlin-android = { id = "org.jetbrains.kotlin.android", version.ref = "kotlin" }
kotlin-compose = { id = "org.jetbrains.kotlin.plugin.compose", version.ref = "kotlin" }
```

- Алиасы с дефисом читаются через точку: `libs.androidx.compose.material3`, `libs.plugins.android.application`.
- Версии SDK можно держать в `[versions]` или в convention-плагине — главное, чтобы они были в одном месте и совпадали в модулях.
- BOM Compose подключай через `platform(...)`, а версии отдельных артефактов Compose не указывай.
- Не используй динамические версии (`+`, `latest.release`, `SNAPSHOT`) в приложении.

## Модульность и зависимости

- Направляй зависимости от `app` к `feature`, от `feature` к `core`; `core` не должен знать о `feature`.
- `implementation` скрывает зависимость от потребителей модуля, `api` — только для библиотек, где тип входит в публичный API.
- KSP предпочитай kapt: `ksp(libs.room.compiler)`, `ksp(libs.hilt.compiler)`.
- Проверяй граф зависимостей:

```bash
./gradlew :app:dependencies --configuration releaseRuntimeClasspath
./gradlew :app:dependencyInsight --dependency <имя> --configuration releaseRuntimeClasspath
```

- Конфликт версий решай BOM или явным `constraints`, а `exclude` и `force` применяй точечно с комментарием.

## Flavors и build types

```kotlin
android {
    flavorDimensions += "tier"
    productFlavors {
        create("free") {
            dimension = "tier"
            applicationIdSuffix = ".free"
            buildConfigField("String", "API_BASE_URL", "\"https://api.example.com\"")
        }
        create("pro") {
            dimension = "tier"
            applicationIdSuffix = ".pro"
            buildConfigField("String", "API_BASE_URL", "\"https://api.example.com\"")
        }
    }
}
```

- Flavor задаёт продуктовый вариант (бесплатный и платный, регион, бренд), build type — режим сборки (debug, release, staging).
- Исходники и ресурсы flavor кладутся в `src/<flavor>/`, общие переопределения — в `src/<buildType>/`.
- `applicationIdSuffix` позволяет ставить debug и release рядом; помни, что у них разные данные и разрешения.
- `manifestPlaceholders`, `resValue` и `buildConfigField` задавай в одном месте, а не в манифесте каждого модуля.
- Задачи называются по варианту: `./gradlew :app:assembleFreeDebug`, `:app:assembleProRelease`, `:app:bundleProRelease`.
- Для матрицы вариантов в CI используй `androidComponents { onVariants { ... } }` или явный список задач.

## signingConfigs

- Никогда не коммить keystore, `keystore.properties`, пароли и алиасы в репозиторий.
- Пароли и путь к файлу читай из переменных окружения или из `keystore.properties`, который лежит вне Git и создаётся в CI:

```kotlin
android {
    signingConfigs {
        create("release") {
            val storeFilePath = System.getenv("ANDROID_KEYSTORE_PATH")
                ?: error("ANDROID_KEYSTORE_PATH не задан")
            storeFile = file(storeFilePath)
            storePassword = System.getenv("ANDROID_KEYSTORE_PASSWORD")
                ?: error("ANDROID_KEYSTORE_PASSWORD не задан")
            keyAlias = System.getenv("ANDROID_KEY_ALIAS")
                ?: error("ANDROID_KEY_ALIAS не задан")
            keyPassword = System.getenv("ANDROID_KEY_PASSWORD")
                ?: error("ANDROID_KEY_PASSWORD не задан")
        }
    }

    buildTypes {
        release {
            signingConfig = signingConfigs.getByName("release")
        }
    }
}
```

- Debug-подпись используй только для локальной сборки; в release не подписывай debug-ключом.
- Подпись, Play App Signing и хранение ключей разобраны в [сборке и публикации](build-release.md).

## ProGuard и R8

- В release включай `isMinifyEnabled = true` и `isShrinkResources = true`; R8 выполняет сжатие, обфускацию и оптимизацию.
- Базовые правила — `getDefaultProguardFile("proguard-android-optimize.txt")`, свои — в `proguard-rules.pro`.
- В библиотеке используй `consumer-rules.pro`, чтобы правила попали к потребителям.
- Сохраняй только то, что действительно используется через отражение или сериализацию: модели `kotlinx.serialization`, JNI-методы, классы, создаваемые по имени, WebView JS-интерфейсы. Не добавляй `-keep class ** { *; }` «на всякий случай».
- `-dontwarn` применяй после проверки причины предупреждения, а не для подавления ошибок.
- Проверяй release-сборку на устройстве: обфускация ломает код, который работал в debug.
- `mapping.txt` сохраняй для каждого релиза и загружай в Play Console, иначе стектрейсы будут нечитаемыми.

## Ресурсы и конфигурации

- `res/values/` — строки, цвета, темы, размеры; `res/values-night/` — тёмная тема; `res/values-<locale>/` — переводы.
- Строки храни в `strings.xml` с плейсхолдерами (`%1$s`), множественные формы — в `plurals`; не склеивай текст из кусков в коде.
- Размеры задавай в `dp` и `sp`, цвета — в `colors.xml` или теме, а не числами в разметке.
- `res/xml/` — `network_security_config.xml`, `backup_rules.xml`, `data_extraction_rules.xml`, `file_paths.xml`; `res/raw/` — неизменяемые файлы; `assets/` — произвольные ресурсы, доступные через `AssetManager`.
- Ограничивай локали и плотности, если приложение их не поддерживает: `resourceConfigurations` или `androidResources.localeFilters` в зависимости от версии AGP — сверься с документацией своей версии.
- Не сжимай уже сжатые форматы (`androidResources { noCompress += "webp" }` не нужен; для `mp3`, `webp` и подобных проверь фактическую пользу).
- Тему и цвета приложения выноси в `themes.xml` и Material 3; не дублируй значения между Compose и XML.

## Воспроизводимость и гигиена

- В `gradle.properties`:

```properties
android.useAndroidX=true
android.nonTransitiveRClass=true
org.gradle.jvmargs=-Xmx4g -Dfile.encoding=UTF-8
org.gradle.parallel=true
org.gradle.caching=true
org.gradle.configuration-cache=true
```

- Включай configuration cache и исправляй несовместимости плагинов, а не отключай её навсегда.
- Проверяй целостность обёртки в CI и фиксируй транзитивные зависимости (`dependencyLocking` или `verification-metadata.xml`), если это принято в проекте.
- Не запускай `clean` перед каждой сборкой: используй точечные задачи и кэш.
- Для диагностики применяй `--warning-mode all`, `--stacktrace`, `--info`, `--profile`.

## Контрольный список

- [ ] `compileSdk`, `minSdk`, `targetSdk` и `namespace` заданы явно и совпадают в модулях.
- [ ] Версии AGP, Kotlin и библиотек заданы в каталоге версий или convention-плагине.
- [ ] Модули разделены по ответственности, зависимости направлены к `core`.
- [ ] Flavors и build types описаны явно, `applicationIdSuffix` не конфликтует с продакшеном.
- [ ] Keystore и пароли не в репозитории, release подписывается отдельным ключом.
- [ ] R8 и shrinking включены в release, `mapping.txt` сохраняется, release проверен на устройстве.
- [ ] Строки, размеры и цвета вынесены в ресурсы и тему.
