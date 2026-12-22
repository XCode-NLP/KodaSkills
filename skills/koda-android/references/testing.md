# Тестирование Android-приложений

Руководство описывает уровни тестов Android, Robolectric, инструментальные тесты Espresso и Compose UI Test, тестовые двойники, покрытие и запуск тестов в CI с эмулятором. Общие практики JUnit, MockK, Kotest, корутин и `Flow` — в [навыке koda-kotlin](../../koda-kotlin/references/testing.md).

## Уровни тестов

| Уровень          | Где лежит                        | Где выполняется           | Что проверяет                                     |
|------------------|----------------------------------|---------------------------|---------------------------------------------------|
| Unit-тесты JVM   | `src/test`                       | JVM, быстро               | логика, ViewModel, репозитории, мапперы           |
| Robolectric      | `src/test`                       | JVM с фреймворком Android | ресурсы, контекст, Activity и View без устройства |
| Инструментальные | `src/androidTest`                | устройство или эмулятор   | UI, навигация, интеграция с системой              |
| Скриншотные      | `src/test` или `src/androidTest` | JVM или устройство        | внешний вид экранов                               |

Начинай с unit-тестов: они быстрые и покрывают основную логику. Инструментальные тесты добавляй на критические пользовательские сценарии, а не на каждый экран.

## Зависимости

```kotlin
dependencies {
    testImplementation(libs.junit)
    testImplementation(libs.kotlinx.coroutines.test)
    testImplementation(libs.turbine)
    testImplementation(libs.mockk)
    testImplementation(libs.robolectric)
    testImplementation(libs.androidx.test.core)

    androidTestImplementation(libs.androidx.test.ext.junit)
    androidTestImplementation(libs.androidx.test.runner)
    androidTestImplementation(libs.androidx.test.rules)
    androidTestImplementation(libs.androidx.test.espresso.core)
    androidTestImplementation(platform(libs.androidx.compose.bom))
    androidTestImplementation(libs.androidx.compose.ui.test.junit4)
    debugImplementation(libs.androidx.compose.ui.test.manifest)

    androidTestImplementation(libs.hilt.android.testing)
    kspAndroidTest(libs.hilt.compiler)
}
```

- Версии бери из каталога проекта и сверяй с [документацией по тестированию Android](https://developer.android.com/training/testing).
- `ui-test-manifest` подключай только в debug: он добавляет тестовую Activity для Compose.
- `testOptions { unitTests.isIncludeAndroidResources = true }` обязателен для Robolectric.
- Не добавляй второй тестовый фреймворк, если в проекте уже выбран один.

## Unit-тесты JVM

- Проверяй ViewModel, сценарии использования, репозитории и мапперы; внешние границы подменяй фейками.
- Для `Dispatchers.Main` используй правило:

```kotlin
@OptIn(ExperimentalCoroutinesApi::class)
class MainDispatcherRule(
    private val dispatcher: TestDispatcher = StandardTestDispatcher(),
) : TestWatcher() {
    override fun starting(description: Description) {
        Dispatchers.setMain(dispatcher)
    }

    override fun finished(description: Description) {
        Dispatchers.resetMain()
    }
}
```

- `runTest` пропускает `delay` по виртуальному времени; проверяй `StateFlow` через Turbine.
- Внедряй диспетчеры в тестируемые классы, а не подменяй их глобально в продакшене.
- Тестируй ошибки, отмену, пустые данные и граничные значения; не привязывайся к приватным методам.

## Robolectric

- Запускает Android-фреймворк на JVM: `@RunWith(RobolectricTestRunner::class)`, при необходимости `@Config(sdk = [<API>])`.
- Подходит для проверки ресурсов, строк, `Context`, `SavedStateHandle`, простых Activity и View без эмулятора.
- `RuntimeEnvironment.getApplication()` даёт `Application`-контекст; `Shadows` позволяют управлять системными сервисами.
- Robolectric не заменяет проверку реального рендеринга и некоторых нативных библиотек; критичные UI-сценарии всё равно проверяй на устройстве.
- Compose в Robolectric запускается с ограничениями; если проект уже использует такой подход, проверь конфигурацию и версии.

## Инструментальные тесты

- Тесты в `src/androidTest` запускаются на устройстве или эмуляторе через `./gradlew :app:connectedDebugAndroidTest`.
- Базовые библиотеки: `androidx.test.ext:junit` (`@RunWith(AndroidJUnit4::class)`), `androidx.test:runner`, `androidx.test:rules`.
- `ActivityScenario` и `ActivityScenarioRule` управляют жизненным циклом Activity; для нескольких Activity используй `ActivityScenario.launch`.
- Не полагайся на реальную сеть и внешние сервисы: подменяй их `MockWebServer`, фейками или тестовыми серверами.
- Hilt-тесты: `@HiltAndroidTest`, `@HiltAndroidRule`, `@UninstallModules` и `HiltTestApplication`; тестовый манифест подключай в `androidTest`-источнике.

### Espresso

```kotlin
@Test
fun buttonShowsGreeting() {
    ActivityScenario.launch(MainActivity::class.java)

    onView(withId(R.id.greetingButton)).perform(click())
    onView(withId(R.id.greetingText)).check(matches(withText("Привет")))
}
```

- Матчеры: `withId`, `withText`, `withContentDescription`, `isDisplayed`, `isEnabled`; действия — `click`, `typeText`, `replaceText`, `scrollTo`, `swipeUp`.
- Для асинхронных операций используй `IdlingResource` или явное ожидание через `UiDevice.wait`/`waitUntil`, а не `Thread.sleep`.
- Тестируй доступность по `contentDescription` и видимому тексту, а не только по `id`.

### Compose UI Test

```kotlin
@RunWith(AndroidJUnit4::class)
class LoginScreenTest {
    @get:Rule
    val composeRule = createAndroidComposeRule<MainActivity>()

    @Test
    fun emptyPasswordShowsError() {
        composeRule.onNodeWithTag("loginButton").performClick()
        composeRule.onNodeWithText("Введите пароль").assertIsDisplayed()
    }
}
```

- Правила: `createComposeRule()` для изолированного composable, `createAndroidComposeRule<Activity>()` для полноценного экрана.
- Находи элементы через `onNodeWithText`, `onNodeWithTag`, `onNodeWithContentDescription`; для составных элементов — `useUnmergedTree = true`.
- Действия: `performClick`, `performTextInput`, `performScrollTo`, `performTouchInput`; проверки — `assertIsDisplayed`, `assertIsEnabled`, `assertTextEquals`, `assertExists`.
- Для ожиданий используй `waitUntil(timeoutMillis) { condition }` и `waitForIdle()`; не используй фиксированные паузы.
- Тестируй состояние и семантику, а не внутренние детали реализации; задавай `testTag` только там, где без него не обойтись.

## Тестовые двойники

- Предпочитай фейки (реализации интерфейса в памяти) мокам: они быстрее, стабильнее и проверяют контракт.
- Моки используй на границах внешних API, времени и случайности; не мокай `data class` и доменные модели.
- Тестовые данные создавай через билдеры (`testItem(id = 1)`), а не копируй длинные литералы по тестам.
- Для времени внедряй `Clock` или провайдер времени, для идентификаторов — генератор; это делает тесты детерминированными.
- Не используй общие изменяемые объекты между тестами; каждый тест готовит своё состояние.

## Покрытие

- JaCoCo или Kover подключай по проекту; для unit-тестов JVM покрытие собирается задачами вида `testDebugUnitTestCoverage`/`koverHtmlReportDebug`.
- Покрытие инструментальными тестами требует включённого `testCoverageEnabled = true` в debug-варианте и запуска на устройстве.
- Не гонись за процентом: важнее покрытие критических сценариев, ошибок и границ. Не снижай порог ради зелёной сборки.
- Исключай из покрытия сгенерированный код (Room, Hilt, BuildConfig), но не бизнес-логику.

## CI с эмулятором

- **Gradle Managed Devices**: опиши виртуальные устройства в `build.gradle.kts` и запускай `./gradlew :app:pixelApiDebugAndroidTest` — не нужно вручную поднимать эмулятор. Сверь синтаксис и доступные образы с документацией своей версии AGP.
- **GitHub Actions**: действие `ReactiveCircus/android-emulator-runner` поднимает эмулятор, запускает команду и останавливает его; на Linux нужен KVM (`-enable-kvm` или ускорение), на macOS — образ под `arm64-v8a`.
- В CI отключай анимации, используй `-no-window -no-audio -no-boot-anim`, задавай таймаут и сохраняй отчёты `app/build/reports/androidTests/` и скриншоты при падении.
- Не запускай инструментальные тесты на каждом коммите, если они долгие: вынеси в ночную сборку или отдельный workflow с меткой.
- Локально перед пушем запускай unit-тесты и `lint`, инструментальные — перед релизом и для затронутых сценариев.

## Контрольный список

- [ ] Основная логика покрыта быстрыми unit-тестами, внешние границы заменены фейками.
- [ ] Диспетчеры и время внедряются, тесты детерминированы и не используют `Thread.sleep`.
- [ ] Инструментальные тесты проверяют критические сценарии и доступность.
- [ ] Compose-тесты используют семантику и `testTag` только при необходимости.
- [ ] Покрытие считается по проекту, исключения обоснованы.
- [ ] Запуск в CI настроен с эмулятором и сохранением отчётов.
