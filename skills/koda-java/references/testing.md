# Тестирование Java-проектов

Руководство по JUnit 5/6, AssertJ, Mockito, Testcontainers, параметризованным тестам и запуску тестов в Maven и Gradle.

## Выбор версии JUnit

Проверь, какая версия уже используется в проекте (`pom.xml`, `build.gradle.kts`, каталог версий). Не меняй мажорную версию без причины.

- JUnit 5 (Jupiter) — распространённый вариант; модули `junit-jupiter`, `junit-platform-launcher`.
- JUnit 6 (вышел в 2025 году) — минимальная версия Java 17, единые номера версий Platform/Jupiter/Vintage, обновлённые API и аннотации nullability. Перед переходом сверь release notes и совместимость плагинов (Surefire, Gradle).
- Версии модулей выравнивай через BOM `org.junit:junit-bom` в Maven и `platform(...)` в Gradle; не смешивай разные версии Jupiter.

Подключение Maven:

```xml
<dependencyManagement>
    <dependencies>
        <dependency>
            <groupId>org.junit</groupId>
            <artifactId>junit-bom</artifactId>
            <version>${junit.version}</version>
            <type>pom</type>
            <scope>import</scope>
        </dependency>
    </dependencies>
</dependencyManagement>

<dependencies>
    <dependency>
        <groupId>org.junit.jupiter</groupId>
        <artifactId>junit-jupiter</artifactId>
        <scope>test</scope>
    </dependency>
</dependencies>
```

Gradle:

```kotlin
dependencies {
    testImplementation(platform("org.junit:junit-bom:<версия>"))
    testImplementation("org.junit.jupiter:junit-jupiter")
    testRuntimeOnly("org.junit.platform:junit-platform-launcher")
}

tasks.test {
    useJUnitPlatform()
}
```

## Структура тестов и утверждения

- Один тест проверяет одно поведение; имя метода описывает сценарий и ожидаемый результат.
- Структура «подготовка — действие — проверка»; используй `@BeforeEach`, `@AfterEach`, `@Nested` для группировки.
- Для проверки исключений — `assertThrows`; для группы утверждений — `assertAll`, чтобы увидеть все ошибки сразу.
- Избегай зависимости тестов от порядка выполнения и общего изменяемого состояния.
- Тесты должны быть быстрыми и детерминированными: фиксируй время (`Clock`), случайность (`RandomGenerator` с начальным значением), внешние сервисы подменяй.

JUnit 5/6 с атрибутами и параметризацией:

```java
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.params.ParameterizedTest;
import org.junit.jupiter.params.provider.CsvSource;

import static org.assertj.core.api.Assertions.assertThat;
import static org.junit.jupiter.api.Assertions.assertAll;

class PriceCalculatorTest {

    @ParameterizedTest(name = "{0} со скидкой {1}% → {2}")
    @CsvSource({
        "1000, 0, 1000",
        "1000, 15, 850"
    })
    @DisplayName("рассчитывает итоговую цену")
    void appliesDiscount(int price, int discountPercent, int expected) {
        PriceCalculator calculator = new PriceCalculator();

        assertThat(calculator.applyDiscount(price, discountPercent)).isEqualTo(expected);
    }

    @Test
    void handlesBoundaryDiscounts() {
        PriceCalculator calculator = new PriceCalculator();

        assertAll(
            () -> assertThat(calculator.applyDiscount(0, 10)).isZero(),
            () -> assertThat(calculator.applyDiscount(100, 100)).isZero()
        );
    }
}
```

- `@ParameterizedTest` с `@ValueSource`, `@CsvSource`, `@MethodSource`, `@EnumSource`, `@ArgumentsSource`; метод-источник должен быть `static` и возвращать `Stream`/`Iterable`/`Arguments`.
- `@Tag("integration")` и фильтры по тегам для разделения быстрых и медленных тестов.
- `@Disabled` — только с причиной и задачей; не оставляй отключённые тесты без плана.

## AssertJ

AssertJ даёт читаемые утверждения и хорошие сообщения об ошибках:

```java
import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.assertThatThrownBy;

assertThat(result)
    .isNotEmpty()
    .containsExactly("a", "b")
    .allSatisfy(item -> assertThat(item).isNotBlank());

assertThatThrownBy(() -> service.process(null))
    .isInstanceOf(IllegalArgumentException.class)
    .hasMessageContaining("payload");
```

Не смешивай в одном проекте несколько библиотек утверждений без причины; используй ту, что уже принята.

## Mockito

- Подключай `org.mockito:mockito-core` (и `mockito-junit-jupiter` для `@ExtendWith(MockitoExtension.class)`), в Mockito 5 inline mock maker включён по умолчанию — проверь версию в проекте.
- Не мокай типы, которыми не владеешь (сторонние библиотеки), и value-объекты; мокай границы (репозитории, HTTP-клиенты, интерфейсы).
- `when(...).thenReturn(...)`, `when(...).thenThrow(...)`, `doThrow(...).when(...)` для void.
- `verify(mock, times(1))`, `verifyNoMoreInteractions(mock)`, `ArgumentCaptor` для проверки аргументов.
- `@MockitoSettings(strictness = Strictness.LENIENT)` — крайняя мера, а не способ скрыть лишние стабы.
- Для интеграционных проверок с реальной БД и брокером предпочитай Testcontainers, а не моки.

## Testcontainers

Testcontainers поднимает реальные зависимости (PostgreSQL, MySQL, Kafka, Redis, LocalStack) в Docker на время тестов.

```java
import org.testcontainers.containers.PostgreSQLContainer;
import org.testcontainers.junit.jupiter.Container;
import org.testcontainers.junit.jupiter.Testcontainers;

@Testcontainers
class UserRepositoryTest {

    @Container
    static final PostgreSQLContainer<?> POSTGRES = new PostgreSQLContainer<>("<актуальный тег образа>");

    @Test
    void savesAndFindsUser() {
        // строка подключения берётся из POSTGRES.getJdbcUrl()
        // здесь создаётся репозиторий и проверяются сохранение и чтение
    }
}
```

- Подключи зависимости `org.testcontainers:junit-jupiter` и модуль для нужной БД (например, `org.testcontainers:postgresql`), версии выравнивай через BOM Testcontainers.
- Указывай версию образа явно и обновляй её осознанно; проверяй доступность Docker в CI.
- Для Spring Boot используй `@ServiceConnection` или `@DynamicPropertySource`; в общем случае передавай URL/логин/пароль из контейнера в `DataSource`.
- Переиспользование контейнеров (`withReuse(true)`) — только локально, не в CI.
- Контейнеры должны останавливаться автоматически; следи за временем старта и ресурсами.
- Если Docker недоступен в окружении, помечай такие тесты тегом и запускай отдельно, не делая сборку нестабильной.

## Surefire и Failsafe

- Maven: `maven-surefire-plugin` запускает модульные тесты (`*Test`, `*Tests`, `Test*`) на фазе `test`; `maven-failsafe-plugin` — интеграционные (`*IT`, `IT*`) на `integration-test` и `verify`.
- Gradle: `tasks.test` для модульных; отдельная задача `integrationTest` с `useJUnitPlatform()` и отдельным набором `sourceSets` для интеграционных.
- Параллельный запуск: `junit-platform.properties` с `junit.jupiter.execution.parallel.enabled=true` и `junit.jupiter.execution.parallel.mode.default=concurrent`; тесты с общим состоянием помечай `@Execution(SAME_THREAD)` или `@ResourceLock`.
- В CI сохраняй отчёты XML/HTML и включи повторные попытки только для нестабильных внешних сценариев, а не для маскировки ошибок.

## Покрытие

JaCoCo подключается в [качестве](quality.md). Не гоняйся за 100%: проверяй, что покрыты ветви, ошибки и граничные случаи. Тесты с Testcontainers и интеграционные тесты дают ценность даже при низком покрытии строк.

## Проверка результата

- [ ] Версия JUnit и остальных тестовых библиотек согласована через BOM/платформу.
- [ ] Модульные тесты запускаются через `./mvnw test` или `./gradlew test`, интеграционные — через `./mvnw verify` или `./gradlew integrationTest`.
- [ ] Тесты детерминированы, не зависят от порядка и не используют `Thread.sleep` без необходимости.
- [ ] Моки стоят на границах, а не на собственных типах; интеграции с БД проверяются через Testcontainers, если это принято в проекте.
- [ ] Отчёты тестов доступны в CI, нестабильные тесты не подавлены.
