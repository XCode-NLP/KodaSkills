---
name: koda-android
description: "Используй при разработке и сопровождении Android-приложений: Android SDK и Gradle, манифест и разрешения, Jetpack Compose и View-система, жизненный цикл и процессы, ADB и эмуляторы, тестирование, подпись и публикация, безопасность Android-приложений."
license: MIT
metadata:
  author: koda
  version: "1.0.0"
  tags: [android, kotlin, compose, gradle, безопасность]
---

# Разработка Android-приложений

Сначала определи окружение и ограничения проекта, затем загружай только нужные материалы. Язык Kotlin, корутины, Flow, общий Gradle и Kotlin Multiplatform разбираются в навыке `koda-kotlin`: ссылайся на него и не дублируй его здесь. Примеры конфигураций — в каталоге `assets/`.

## Шаг 1. Определи окружение и версии

```bash
java -version && ./gradlew -v
adb version && sdkmanager --list_installed
```

Сопоставь вывод с файлами проекта:

- `build.gradle.kts`, `app/build.gradle.kts`, `gradle/libs.versions.toml` — `compileSdk`, `targetSdk`, `minSdk`, `namespace`, `versionCode`, `versionName`, версии Android Gradle Plugin, Kotlin, Compose BOM и библиотек;
- `gradle/wrapper/gradle-wrapper.properties`, `gradle.properties`, `settings.gradle.kts` и CI — версия Gradle, параметры сборки, модули и задачи;
- `AndroidManifest.xml` и `app/src/*/AndroidManifest.xml` — компоненты, разрешения, `exported`.

Версии и уязвимости не бери из памяти: сверяй Android Gradle Plugin с [примечаниями к релизам](https://developer.android.com/build/releases/gradle-plugin), платформу и API — с [developer.android.com](https://developer.android.com/), библиотеки Jetpack — с [developer.android.com/jetpack](https://developer.android.com/jetpack), требования Google Play — с [target API level](https://developer.android.com/google/play/requirements/target-sdk), уязвимости — с [GitHub Advisories](https://github.com/advisories) и [NVD](https://nvd.nist.gov/). Используй API не новее `minSdk`, закрывай новое проверкой `Build.VERSION.SDK_INT` или `@RequiresApi`, а изменения поведения при смене `targetSdk` проверяй по разделам `behavior-changes-<версия>` и `behavior-changes-all`.

## Шаг 2. Выбери раздел

| Задача                                                                                                                 | Материал                                                                 |
|------------------------------------------------------------------------------------------------------------------------|--------------------------------------------------------------------------|
| Структура проекта, AGP, Kotlin DSL, каталог версий, модульность, flavors, R8, ресурсы                                  | [references/gradle.md](references/gradle.md)                             |
| Манифест, компоненты, `exported`, `queries`, разрешения, `targetSdk` и изменения поведения                             | [references/manifest-permissions.md](references/manifest-permissions.md) |
| Jetpack Compose: состояние, рекомпозиция, навигация, Material 3, превью, доступность                                   | [references/compose.md](references/compose.md)                           |
| View-система, выбор подхода, адаптивность, тёмная тема, локализация                                                    | [references/views.md](references/views.md)                               |
| Слои, ViewModel, DI, Room, DataStore, сеть, WorkManager, кэширование                                                   | [references/architecture-data.md](references/architecture-data.md)       |
| Жизненный цикл, конфигурационные изменения, `process death`, утечки, ANR, главный поток                                | [references/lifecycle-process.md](references/lifecycle-process.md)       |
| ADB, эмуляторы и AVD, `sdkmanager`, `bundletool`, Layout Inspector, Profiler, `lint`                                   | [references/tools-debug.md](references/tools-debug.md)                   |
| Unit-тесты, Robolectric, Espresso, Compose UI Test, тестовые двойники, покрытие, CI с эмулятором                       | [references/testing.md](references/testing.md)                           |
| Debug и release, keystore, Play App Signing, AAB, `versionCode`, Play Console, поэтапная выкладка                      | [references/build-release.md](references/build-release.md)               |
| Секреты, TLS, network security config, WebView, глубокие ссылки, `exported`, резервное копирование, аудит зависимостей | [references/security.md](references/security.md)                         |
| Старт, jank, Baseline Profiles, R8, размер APK и AAB, Android Vitals                                                   | [references/performance.md](references/performance.md)                   |
| GitHub Actions и GitLab CI, кэш Gradle, линтеры, тесты, сборка AAB, секреты подписи                                    | [references/ci.md](references/ci.md)                                     |

## Ключевые правила

- Явно задавай `android:exported` каждому компоненту с `intent-filter`; экспортируй только необходимое и защищай `android:permission`.
- Запрашивай разрешения в контексте действия, проверяй `shouldShowRequestPermissionRationale`, предусматривай работу без разрешения.
- Не блокируй главный поток: сеть, диск, база данных и тяжёлые вычисления — в корутинах на `Dispatchers.IO` или `Dispatchers.Default`.
- Состояние UI переживает конфигурационные изменения и `process death`: `ViewModel` и `StateFlow` для логики, `rememberSaveable` и `SavedStateHandle` для восстановления.
- В release включай R8 (`isMinifyEnabled` и `isShrinkResources`), а debug-сборку не считай показателем производительности.
- Секреты не храни в исходниках, `BuildConfig`, `SharedPreferences` и логах; используй Android Keystore и переменные окружения CI.
- Запрещай открытый HTTP через network security config, проверяй входные данные глубоких ссылок и не ослабляй проверку TLS.

## Проверка результата

Собери затронутые варианты (`./gradlew :app:assembleDebug`), запусти `./gradlew :app:lintDebug` и тесты проекта (`./gradlew :app:testDebugUnitTest`, при возможности `connectedDebugAndroidTest`). В отчёте отделяй ошибки от рекомендаций, перечисляй затронутые файлы и проверки, которые выполнить не удалось.
