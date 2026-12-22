# Версии JDK, современные возможности и миграции

Руководство помогает определить целевую версию Java, использовать возможности языка по уровню проекта и планировать переход между версиями.

## Как определить версию

Не полагайся на список версий из навыка: релизы выходят каждые полгода, а сроки поддержки меняются. Сверяй:

- [OpenJDK: проекты JDK](https://openjdk.org/projects/jdk/) — состав JEP каждого выпуска;
- [Oracle Java SE: release notes и поддержка](https://docs.oracle.com/en/java/javase/) — статус LTS, сроки поддержки;
- [Oracle Java SE Support Roadmap](https://www.oracle.com/java/technologies/java-se-support-roadmap.html) — даты окончания поддержки веток;
- дистрибутивы: Eclipse Temurin, Amazon Corretto, Azul Zulu, BellSoft Liberica, Microsoft Build of OpenJDK — их политики поддержки могут отличаться.

В проекте смотри:

```bash
java -version
javac -version
./mvnw -v
./gradlew -v
```

и дальше:

- `pom.xml`: `maven.compiler.release`, `maven.compiler.source`/`target`, версия `maven-compiler-plugin`, `maven-toolchains-plugin`;
- `build.gradle.kts`: `java.toolchain.languageVersion`, `sourceCompatibility`/`targetCompatibility`, `options.release`;
- `.java-version`, `.sdkmanrc`, `Dockerfile`, `docker-compose.yml`, матрицу CI;
- свойства `java.version` в родительском POM (например, `spring-boot-starter-parent`).

Правило: версия запуска (runtime) может быть новее версии компиляции (`--release`), но не наоборот. Для библиотек ориентируйся на минимальную поддерживаемую версию, которую заявляет проект.

## LTS и текущие выпуски

Начиная с JDK 17 долгосрочная поддержка (LTS) выходит каждые два года в сентябре, а между ними — промежуточные выпуски каждые полгода (март и сентябрь). Перед выбором ветки проверь:

- является ли ветка LTS и до какой даты она поддерживается;
- поддерживает ли её ваш сборщик и плагины (Maven Compiler Plugin, Gradle, Error Prone, JaCoCo, Surefire, Byte Buddy/Mockito);
- поддерживает ли её фреймворк (Spring Framework, Hibernate, Jackson и т.д.) — смотри матрицу совместимости в документации;
- есть ли предупреждения об удалении API (`jdeprscan`, `-Xlint:removal`).

Не переводи продакшен на промежуточный выпуск или preview-возможности без явного требования. Preview-функции включаются флагами `--enable-preview` (компиляция) и `--enable-preview` (запуск), их API и синтаксис могут меняться между выпусками.

## Современные возможности языка

Используй только то, что разрешено `--release`/toolchain проекта. Ниже — ориентир по стабильным возможностям.

### Локальные переменные и текст

- `var` для локальных переменных с очевидным типом из правой части (JDK 10). Не используй `var` там, где тип неочевиден или ломает читаемость.
- Text blocks `"""..."""` для многострочных строк: JSON, SQL, шаблонов (JDK 15).
- `String.formatted()`, `String.strip()`, `isBlank()`, `lines()`, `repeat()`, `indent()`, `transform()`.
- `Files.readString()` и `Files.writeString()` вместо ручного `BufferedReader`/`Writer` (JDK 11).
- `Path.of()` вместо `Paths.get()`.

### Типы данных

- `record` для неизменяемых контейнеров данных (JDK 16): автоматические `equals`, `hashCode`, `toString`, аксессоры; компактный конструктор для валидации:

```java
public record Money(long amount, Currency currency) {
    public Money {
        if (amount < 0) {
            throw new IllegalArgumentException("amount must be non-negative");
        }
        Objects.requireNonNull(currency, "currency");
    }
}
```

- `sealed`-иерархии (JDK 17): `sealed interface Shape permits Circle, Square`, наследники объявляются `final`, `sealed` или `non-sealed`. Удобно в сочетании с pattern matching.
- `enum` с полями и методами, `switch` по `enum` без `default`, если все константы покрыты (проверяется компилятором для выражений).
- `Optional` для возвращаемых значений, где отсутствие результата — нормальная ситуация. Не используй `Optional` для полей сущностей, параметров методов и элементов коллекций. Методы: `orElseThrow()`, `orElseGet()`, `ifPresentOrElse()`, `map()`, `flatMap()`, `stream()`, `isEmpty()`.
- `HexFormat` (JDK 17) для преобразования байтов в hex и обратно.

### Сопоставление с образцом (pattern matching)

- `instanceof` с привязкой: `if (obj instanceof String s && !s.isBlank())` (JDK 16).
- `switch` с паттернами (JDK 21): типы, `null`, охранные условия `when`:

```java
static double area(Shape shape) {
    return switch (shape) {
        case Circle c -> Math.PI * c.radius() * c.radius();
        case Square s -> s.side() * s.side();
        case null -> throw new IllegalArgumentException("shape is null");
    };
}
```

- Record patterns (JDK 21): `case Point(int x, int y) -> ...`, вложенные паттерны.
- Неименованные переменные и паттерны `_` (JDK 22) — для неиспользуемых значений.
- Primitive types in patterns — проверь статус в установленном JDK (на момент написания — preview).

### Коллекции и Stream API

- `List.of()`, `Set.of()`, `Map.of()`, `Map.ofEntries()` — неизменяемые фабрики (JDK 9). Учти: они не допускают `null`.
- `List.copyOf()`, `Map.copyOf()`, `Set.copyOf()` для защитных копий.
- Последовательные коллекции, Sequenced Collections (JDK 21): `SequencedCollection` (`getFirst()`, `getLast()`, `addFirst()`, `addLast()`, `reversed()`), `SequencedSet`, `SequencedMap` (`firstEntry()`, `lastEntry()`, `pollFirstEntry()`, `reversed()`). Работают для `List`, `Deque`, `LinkedHashSet`, `LinkedHashMap`, `TreeMap` и других.
- Stream: `toList()` (JDK 16), `mapMulti()`, `takeWhile()`, `dropWhile()`, `Stream.ofNullable()`, `Stream.iterate(seed, hasNext, next)`; `Collectors.teeing()`, `Collectors.toUnmodifiableList()`.
- Предпочитай цикл стриму, если так читаемее; не используй стримы с побочными эффектами и не создавай их в горячих циклах без нужды.
- `RandomGenerator` (JDK 17) и `RandomGeneratorFactory` для воспроизводимых генераторов; `ThreadLocalRandom` для многопоточных вычислений.

### Прочее

- `java.net.http.HttpClient` (JDK 11) — см. [конкурентность и HTTP](concurrency.md).
- `java.time` вместо `Date` и `Calendar`; `Instant`, `ZonedDateTime`, `Duration`, `Period`, `Clock` для тестируемости.
- Записи в `java.nio.file`, `Files.walk`, `Files.lines` с try-with-resources.
- Компактные исходные файлы и instance main methods (JDK 25) — для скриптов и обучения, не для библиотечного кода.
- Объявления импорта модулей `import module java.base;` (JDK 25) — с осторожностью, проверь поддержку инструментами.
- Гибкие тела конструкторов (JDK 25): код до вызова `super(...)` разрешён для валидации аргументов.
- Scoped Values (JDK 25, финально) — альтернатива `ThreadLocal` для передачи контекста, см. [конкурентность](concurrency.md).

## Миграция между версиями

Веди миграцию пошагово, по одной ветке за раз (например, 11 → 17 → 21 → 25), с зелёными тестами после каждого шага.

1. **Зафиксируй текущее состояние.** Запусти полную сборку и тесты на текущей версии, сохрани вывод предупреждений компилятора.
2. **Проверь зависимости и инструменты.** Обнови сборщик, компилятор, Surefire/Failsafe, Mockito/Byte Buddy, JaCoCo, Error Prone, Checkstyle, SpotBugs и фреймворки до версий, поддерживающих целевую JDK.
3. **Найди использования внутренних API и удалённых модулей:**

```bash
jdeps --jdk-internals -R --class-path 'libs/*' build/app.jar
jdeps --multi-release 21 -R build/app.jar
jdeprscan --release 21 build/app.jar
```

4. **Обнови `--release`/toolchain** и исправь ошибки компиляции, а не отключай предупреждения.
5. **Разберись с `--add-opens`/`--add-exports`.** Временные флаги для доступа к внутренностям JDK оформи явно и запланируй замену библиотек, которые их требуют.
6. **Проверь удалённые и сильно изменённые API:**
   - `javax.xml.bind`, `javax.activation`, `javax.annotation`, `javax.servlet` и другие `javax.*` из Jakarta EE переехали в `jakarta.*` (Jakarta EE 9+); проверь координаты и импорты;
   - Nashorn удалён (JDK 15) — нужен GraalJS или другой движок;
   - SecurityManager окончательно отключён (JDK 24) — переходи на модель прав приложения и контейнера;
   - `finalize()` устарел и не используется — применяй `Cleaner`/`try-with-resources`;
   - `sun.misc.Unsafe` ограничивается — переходи на `VarHandle`/`MemorySegment` или обновляй библиотеку;
   - проверь `--enable-native-access` для FFM API (JDK 22+).
7. **Проверь поведение рантайма.** Сборщики мусора, размеры метапространства, флаги JVM, параметры контейнера (`-XX:MaxRAMPercentage`), TLS-политики, даты и локаль. Прогони нагрузочные и интеграционные тесты.
8. **Обнови конфигурацию CI и Docker-образы** на ту же версию JDK, что и локально.

## Проверка результата

- [ ] Версия JDK в `pom.xml`/`build.gradle.kts`, `.java-version`, CI и Docker совпадает.
- [ ] Используются только возможности, доступные при `--release`/toolchain проекта.
- [ ] `jdeps` и `jdeprscan` не показывают неожиданных внутренних или удалённых API.
- [ ] Тесты и интеграционные проверки проходят на целевой версии JDK.
- [ ] Preview-возможности не попали в продакшен без явного решения.
