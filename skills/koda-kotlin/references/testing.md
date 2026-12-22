# Тестирование Kotlin-проектов

Руководство описывает выбор тестового стека и практики для Kotlin/JVM и KMP: JUnit 5, `kotlin.test`, Kotest, MockK, property-based тесты, тестирование корутин и `Flow`. Версии библиотек бери из каталога версий проекта и сверяй с Maven Central и примечаниями к релизам. Сначала проверь, какой фреймворк уже используется в проекте, и не вводи второй без причины.

## Инвентаризация

- Прочитай `build.gradle.kts`: `tasks.test { useJUnitPlatform() }`, зависимости `testImplementation`, плагины тестирования.
- Найди существующие тесты и их стиль: JUnit 5, Kotest, `kotlin.test`, MockK, fakes.
- Проверь, как запускаются тесты: `./gradlew :module:test`, фильтр `--tests`, теги JUnit (`@Tag`), отдельные задачи интеграционных тестов.
- В KMP проверь `commonTest` и платформенные наборы: не всё из JVM-стека доступно в общем коде.

## Выбор стека

| Задача | Рекомендация |
|---|---|
| базовые тесты JVM | JUnit 5 + `kotlin.test` или AssertJ |
| читаемые спецификации, матчеры, property-based | Kotest (`kotest-runner-junit5`, `kotest-assertions-core`, `kotest-property`) |
| моки границ и внешних API | MockK |
| property-based на JUnit 5 | jqwik или Kotest Property |
| корутины и `Flow` | `kotlinx-coroutines-test`, Turbine |
| интеграционные тесты с БД/брокерами | Testcontainers (отдельный слой) |

Не смешивай в одном модуле JUnit 4 и JUnit 5 без необходимости: Gradle запускает их разными движками, а часть аннотаций несовместима.

## Подключение в Gradle

```kotlin
dependencies {
    testImplementation(kotlin("test"))
    testImplementation(libs.junit.jupiter)
    testImplementation(libs.mockk)
    testImplementation(libs.kotlinx.coroutines.test)
    testImplementation(libs.turbine)
}

tasks.test {
    useJUnitPlatform()
}
```

- `kotlin("test")` выбирает вариант под тестовый движок; если сомневаешься, укажи явно `org.jetbrains.kotlin:kotlin-test-junit5`.
- В KMP `kotlin("test")` подключай в `commonTest`; JVM-специфичные библиотеки (MockK, JUnit) — в `jvmTest`.
- Тестовые зависимости не должны попадать в основной код: только `testImplementation`/`testRuntimeOnly`.

## JUnit 5

- Аннотации: `@Test`, `@Nested`, `@ParameterizedTest` с `@ValueSource`, `@CsvSource`, `@MethodSource`, `@EnumSource`; жизненный цикл — `@BeforeEach`, `@AfterEach`, `@BeforeAll`, `@AfterAll`.
- `@BeforeAll`/`@AfterAll` требуют статических методов в Java; в Kotlin используй `@JvmStatic` в `companion object` или `@TestInstance(TestInstance.Lifecycle.PER_CLASS)`.
- Для нескольких проверок в одном тесте — `assertAll("группа", { ... }, { ... })`; для исключений — `assertThrows<IllegalArgumentException> { ... }`.
- Имена тестов пиши осмысленно; в Kotlin допустимы имена в обратных кавычках, но не полагайся на пробелы и спецсимволы в именах, если тесты запускаются на нескольких платформах.
- Тестовые классы и методы не обязаны быть `public`; JUnit 5 находит пакетно-приватные методы.

## `kotlin.test`

- Кроссплатформенные утверждения: `assertEquals`, `assertNotEquals`, `assertTrue`, `assertFalse`, `assertNull`, `assertNotNull`, `assertIs`, `assertIsNot`, `assertFailsWith`, `assertContentEquals`.
- Работают в `commonTest` KMP и на JVM вместе с JUnit 5; для специфичных для платформы проверок используй соответствующий набор исходников.

## Kotest

- Стили: `FunSpec`, `StringSpec`, `BehaviorSpec`, `ShouldSpec`, `AnnotationSpec`. Выбери один стиль для проекта.
- Пример:

```kotlin
class UserServiceSpec : FunSpec({
    test("возвращает ошибку для неизвестного пользователя") {
        val service = UserService(FakeUserRepository())
        shouldThrow<IllegalStateException> {
            service.load(UserId(42))
        }
    }
})
```

- Матчеры: `shouldBe`, `shouldNotBe`, `shouldContain`, `shouldHaveSize`, `shouldThrow`, `shouldBeInstanceOf`; для асинхронных условий — `eventually`.
- Kotest требует запуска через JUnit Platform (`useJUnitPlatform()`); для KMP проверь поддержку нужных целей в документации Kotest.
- Не смешивай Kotest и JUnit 5 аннотации в одном тестовом классе: выбери один стиль на класс.

## MockK

- Создание: `val repo = mockk<UserRepository>()`; для «мягких» моков — `mockk(relaxed = true)`.
- Настройка: `every { repo.find(any()) } returns user`, `every { repo.save(any()) } throws IOException()`, для `suspend`-функций — `coEvery { ... }`.
- Проверка: `verify { repo.save(user) }`, `coVerify { repo.fetch(any()) }`, `verify(exactly = 0) { ... }`, `verifyOrder { ... }`; для аргументов — `slot<User>()` и `capture(slot)`.
- Перехват статики и объектов: `mockkStatic(...)`, `mockkObject(...)`; после теста обязательно `unmockkAll()` или `clearAllMocks()` в `@AfterEach`, иначе состояние утечёт в другие тесты.
- MockK мокает `final`-классы Kotlin, но не злоупотребляй этим: мокай границы (репозитории, HTTP-клиенты, время), а доменную логику проверяй через настоящие объекты и fakes.
- Не мокай `data class` и `value class`: для них достаточно реальных значений.
- Для `object`-синглтонов лучше внедряй зависимость интерфейсом, чем используй `mockkObject`.

## Property-based тесты

- Идея: проверяй свойства на множестве сгенерированных входов, а не отдельные примеры. Подходит для парсеров, сериализации, математики, коллекций, инвариантов.
- Kotest Property: `checkAll(Arb.int(), Arb.int()) { a, b -> ... }`, `forAll(Arb.string()) { s -> ... }`; собственные генераторы — через `Arb` и `Arb.bind`.
- jqwik: `@Property`, `@ForAll`, `@Provide`; работает как расширение JUnit 5.
- Формулируй свойства: round-trip (`decode(encode(x)) == x`), идемпотентность, коммутативность, сохранение инварианта, эквивалентность эталонной реализации.
- Ограничивай генераторы доменными значениями (не генерируй случайный мусор, который не имеет смысла для функции); фиксируй seed при воспроизведении падения.
- Property-based тесты дополняют примеры, а не заменяют их: падение должно превращаться в регрессионный пример.

## Тестирование корутин

- `kotlinx-coroutines-test` — только `testImplementation`.
- `runTest { ... }` — основной вход: пропускает `delay` по виртуальному времени, ждёт детей, ловит необработанные исключения и падает по таймауту (по умолчанию 60 секунд). Для долгих тестов передавай `timeout`.
- Диспетчеры:
  - `StandardTestDispatcher` — задачи ставятся в очередь и выполняются по виртуальному времени; нужен явный `advanceUntilIdle()`, `runCurrent()` или `advanceTimeBy(...)`;
  - `UnconfinedTestDispatcher` — задачи выполняются сразу до первой приостановки; удобен для `StateFlow` и простых тестов, но скрывает порядок выполнения.
- `Dispatchers.setMain(StandardTestDispatcher())` в `@BeforeEach` и `Dispatchers.resetMain()` в `@AfterEach` — для кода, использующего `Dispatchers.Main`.
- Управление временем: `testScheduler.currentTime`, `runCurrent()`, `advanceTimeBy(duration)`, `advanceUntilIdle()`.
- Для фоновых корутин, которые не должны блокировать завершение теста, используй `backgroundScope` внутри `TestScope`.
- Внедряй диспетчер и `TestScope`/`Clock` в тестируемый код; не полагайся на реальные `delay` и `Thread.sleep`.
- Проверяй отмену: отмени `Job` (`cancelAndJoin()`), убедись, что сработала очистка в `finally`, а `CancellationException` не проглочен.
- Проверяй таймауты через виртуальное время (`advanceTimeBy`), а не через реальные секунды.

### Тестирование `Flow`

- Turbine:

```kotlin
@Test
fun `state flow обновляется`() = runTest {
    val flow = MutableStateFlow(0)
    flow.test {
        assertEquals(0, awaitItem())
        flow.value = 1
        assertEquals(1, awaitItem())
        cancelAndIgnoreRemainingEvents()
    }
}
```

- Методы Turbine: `awaitItem()`, `awaitComplete()`, `awaitError()`, `expectNoEvents()`, `cancelAndIgnoreRemainingEvents()`.
- Для конечных потоков допустимо `flow.toList()` внутри `runTest`; для горячих — только Turbine или явная подписка с управлением временем.
- Проверяй `flowOn`, `catch`, `onCompletion`, `stateIn` с `SharingStarted.WhileSubscribed`: подпишись, продвинь время, отпишись и убедись, что источник остановился.
- Не используй `runBlocking` для сбора `Flow` в тестах: он не пропускает виртуальное время.

## Практики хороших тестов

- Один тест — одно поведение; структура «подготовка — действие — проверка».
- Тесты детерминированы: без сети, реальных часов, случайности без seed и общего изменяемого состояния.
- Временные файлы создавай через `@TempDir` (JUnit 5) или `kotlin.io.path.createTempDirectory` и удаляй после теста.
- Внешние ресурсы (БД, брокеры, HTTP) подменяй fakes, in-memory реализациями или Testcontainers на интеграционном уровне.
- Проверяй граничные значения: пустые коллекции, `null` (где допустим), максимальные размеры, некорректный ввод, отмену и таймауты.
- Не привязывай тесты к приватным методам и внутреннему устройству: тестируй контракт.
- Не оставляй `@Disabled` без причины и ссылки на задачу; не удаляй падающий тест ради зелёной сборки.

## Контрольный список

- [ ] Тестовый стек проекта определён; второй фреймворк не добавлен без причины.
- [ ] `useJUnitPlatform()` настроен, тестовые зависимости только в `testImplementation`.
- [ ] Моки используются на границах; `mockkStatic`/`mockkObject` очищаются после теста.
- [ ] Корутины тестируются через `runTest` с внедрёнными диспетчерами и виртуальным временем.
- [ ] `Flow` проверяется через Turbine или `toList` для конечных потоков.
- [ ] Есть тесты на ошибки, отмену, таймауты и граничные значения.
- [ ] Тесты детерминированы и не зависят от порядка запуска.
