# Инструменты качества Kotlin-кода

Руководство помогает выбрать и настроить статический анализ, форматирование, покрытие тестами и контроль бинарной совместимости. Сначала проверь, что уже настроено в проекте, и только потом добавляй новое.

| Задача | Инструмент | Где смотреть |
|---|---|---|
| форматирование и стиль | ktlint (плагин `org.jlleitschuh.gradle.ktlint`) | [ktlint](#ktlint) |
| статический анализ и сложность | detekt (`io.gitlab.arturbosch.detekt`) | [detekt](#detekt) |
| строгие предупреждения и API | компилятор Kotlin (`explicitApi`, `allWarningsAsErrors`) | [компилятор](#компилятор-и-строгие-предупреждения) |
| покрытие тестами | Kover (`org.jetbrains.kotlinx.kover`) или JaCoCo | [покрытие](#покрытие-тестами) |
| бинарная совместимость | binary-compatibility-validator или встроенная проверка Kotlin Gradle Plugin | [совместимость API](#контроль-бинарной-совместимости) |
| тесты | JUnit 5, Kotest, MockK | [тестирование](testing.md) |

## Инвентаризация

1. Прочитай `build.gradle.kts` и `settings.gradle.kts`: какие плагины и задачи уже есть.
2. Найди конфиги: `detekt.yml` (обычно `config/detekt/`), `.editorconfig`, `gradle.properties`, `api/*.api`, `gradle/verification-metadata.xml`.
3. Выполни `./gradlew tasks --all` и проверь задачи `ktlintCheck`, `detekt`, `koverHtmlReport`, `apiCheck`, а также то, что они входят в `check` (`./gradlew check --dry-run`).
4. Посмотри CI: какие задачи запускаются и с какими флагами.

Если конфигурация уже есть, адаптируй её, а не переписывай с нуля. Если в проекте есть команда `./gradlew check` или собственная задача проверки — используй её.

## Компилятор и строгие предупреждения

- Включи `allWarningsAsErrors.set(true)` в `compilerOptions { }` (или `-Werror` для `kotlinc`), как минимум в CI. Это ловит устаревшие API и потенциальные ошибки раньше ревью.
- `extraWarnings` включает дополнительные проверки компилятора; проверь, сколько новых предупреждений появится, прежде чем включать в основном коде.
- `progressiveMode.set(true)` включает поведение новых версий языка до их обязательного появления; полезно при миграции, но может потребовать правок.
- `explicitApi()` для библиотек: явная видимость и типы возврата в публичном API. Проверяй, что публичные объявления действительно предназначены для пользователей.
- Не подавляй предупреждения оптом через `@Suppress("...")` или `freeCompilerArgs.add("-nowarn")`. Подавление ставь на минимальный участок и объясняй причину.
- Устаревшие предупреждения исправляй по подсказке `ReplaceWith`, а не подавляй; после исправления удаляй ставшие ненужными `@Suppress`.

## ktlint

- Плагин `org.jlleitschuh.gradle.ktlint` создаёт задачи `ktlintCheck` и `ktlintFormat` (а также задачи по наборам исходников). Версию плагина и ktlint задавай в каталоге версий.
- Конфигурация стиля — в `.editorconfig` проекта. Минимальный набор: `ktlint_code_style = ktlint_official`, `max_line_length`, `indent_size = 4`, `insert_final_newline = true`, `charset = utf-8`, `end_of_line = lf`. Пример — в [assets/.editorconfig](../assets/.editorconfig).
- Отключай правила только явно и с причиной, например `ktlint_standard_function-naming = disabled` в `.editorconfig`; не отключай целые наборы ради одного места.
- `ktlintFormat` меняет файлы: запускай его только по явной просьбе или в отдельной задаче, а в проверках и CI используй `ktlintCheck`.
- ktlint и `detekt-formatting` пересекаются. Выбери один форматтер, чтобы правила не конфликтовали: либо ktlint, либо `detekt-formatting`.

## detekt

- Плагин `io.gitlab.arturbosch.detekt` создаёт задачу `detekt`, а при включённой типизации — задачи `detektMain` и `detektTest` (им нужен classpath, поэтому они медленнее).
- Конфиг по умолчанию включай через `buildUponDefaultConfig = true` и переопределяй только нужные правила в `config/detekt/detekt.yml`. Пример — в [assets/detekt.yml](../assets/detekt.yml).
- Для унаследованного кода используй базовую линию (`baseline = file("config/detekt/baseline.xml")`), а не понижение порогов и отключение правил. Новые нарушения в базовую линию не добавляй.
- Пороги сложности (`LongParameterList`, `TooManyFunctions`, `CyclomaticComplexMethod`, `NestedBlockDepth`) подстраивай под проект и фиксируй в конфиге, а не в комментариях.
- `autoCorrect = true` включай осознанно: автоисправление меняет код и может потребовать ревью.
- Подавляй точечно через `@Suppress("MagicNumber")` рядом с объявлением, а не в файле целиком.
- Согласуй `MaxLineLength` в detekt с `max_line_length` в `.editorconfig`, иначе инструменты будут спорить друг с другом.

## Покрытие тестами

- **Kover** (`org.jetbrains.kotlinx.kover`) — основной инструмент для Kotlin/JVM и Android: задачи `koverHtmlReport`, `koverXmlReport`, `koverVerify`. Поддерживает `kotlin("jvm")`, `kotlin("android")`, `kotlin("multiplatform")` и смешанные Kotlin/Java исходники.
- **JaCoCo** — если проект уже настроен на него, много Java-кода или нужна интеграция с существующими отчётами: плагин `jacoco`, задачи `jacocoTestReport`, `jacocoTestCoverageVerification`.
- Правила проверки (`koverVerify` или `jacocoTestCoverageVerification`) задавай на уровне модуля и запускай в CI. Синтаксис DSL зависит от версии плагина — сверься с [документацией Kover](https://kotlin.github.io/kotlinx-kover/gradle-plugin/) и [документацией JaCoCo](https://www.jacoco.org/jacoco/trunk/doc/).
- Исключай сгенерированный код (сериализаторы, сгенерированные интерфейсы, `build/`), но не исключай целые пакеты, чтобы поднять процент.
- Покрытие — индикатор, а не цель: важнее тесты на поведение, границы и ошибки. Не гонись за 100%.

## Контроль бинарной совместимости

- Для библиотек храни описание публичного API в VCS и проверяй его в CI.
- `binary-compatibility-validator` (плагин `org.jetbrains.kotlinx.binary-compatibility-validator`) добавляет задачи `apiDump` (записать `.api`-файлы) и `apiCheck` (сравнить с сохранёнными; входит в `check`).
- В Kotlin Gradle Plugin начиная с 2.2 доступна встроенная проверка бинарной совместимости — сверься с [документацией](https://kotlinlang.org/docs/gradle-binary-compatibility-validation.html) и выбери один механизм для проекта.
- Любое изменение `.api`-файла — повод осознанно проверить ломающие изменения: добавление параметров с значениями по умолчанию, смена типа возврата, `data class` в публичном API, изменение аннотаций и целей. Подробности — в [руководстве по обратной совместимости](https://kotlinlang.org/docs/api-guidelines-backward-compatibility.html).
- Публичные `inline`-функции и `@PublishedApi`-члены считаются частью API: их изменение ломает совместимость.

## Единая команда проверки

- Подключи проверки к жизненному циклу `check` (плагины обычно делают это сами; проверь через `./gradlew check --dry-run`).
- Локально и в CI используй одну команду, например `./gradlew check`, а не набор разрозненных задач.
- Если полная проверка слишком медленная, раздели её на быстрые (`ktlintCheck`, `detekt`, `compileKotlin`) и полные (`test`, `koverVerify`, `apiCheck`) этапы CI.

## Контрольный список

- [ ] Проведена инвентаризация существующих конфигов и задач; конфиги не перезаписаны вслепую.
- [ ] `allWarningsAsErrors` включён в CI; предупреждения компилятора не подавлены оптом.
- [ ] Для библиотеки включён `explicitApi()` и проверка бинарной совместимости.
- [ ] ktlint и detekt не конфликтуют; правила отключаются явно и с причиной.
- [ ] Для старого кода используется базовая линия detekt, а не отключение правил.
- [ ] Покрытие измеряется в CI, сгенерированный код исключён, пороги осмысленны.
- [ ] Одна команда `./gradlew check` воспроизводимо запускает все проверки.
