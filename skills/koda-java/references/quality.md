# Качество кода: компилятор, статический анализ, стиль и покрытие

Руководство помогает настроить проверки Java-проекта и запускать их единообразно локально и в CI.

## Инвентаризация проекта

Прежде чем добавлять инструменты, проверь, что уже есть:

1. `pom.xml` / `build.gradle.kts`: версия JDK (`release`/toolchain), родительский POM или общие плагины, существующие плагины и команды.
2. Конфигурации в корне: `checkstyle.xml`, `config/checkstyle/checkstyle.xml`, `spotbugs-exclude.xml`, `pmd.xml`, `ruleset.xml`, `.editorconfig`, настройки Spotless в сборке.
3. CI: какие проверки уже запускаются и с какими флагами.
4. Каталог `build/reports/` или `target/` после запуска — какие отчёты уже формируются.

Существующие конфиги адаптируй, а не перезаписывай. Если в проекте есть задача `check`/`verify` или профиль `qa`, используй их.

## Компилятор

Компилятор — первый и самый быстрый статический анализатор:

- `--release N` (Maven `maven.compiler.release`, Gradle `options.release`) — компиляция против API целевой версии и запрет случайного использования более новых методов.
- `-Xlint:all` — включить предупреждения; отдельные категории отключай осознанно (`-Xlint:all,-processing`).
- `-Werror` — превращать предупреждения в ошибки; на legacy-коде можно начать с `-Xlint:all` без `-Werror` и включить после расчистки.
- `-parameters` — сохранять имена параметров для рефлексии и фреймворков.
- `-proc:full`/`-proc:none` — явно выбирай режим обработки аннотаций; не полагайся на поведение по умолчанию.
- `-Xlint:removal` — предупреждать об использовании API, помеченных к удалению.

## Error Prone

Error Prone — плагин компилятора для поиска ошибок в байткоде и AST на этапе `javac`. Подключение:

- Maven: зависимость `com.google.errorprone:error_prone_core` и `maven-compiler-plugin` с `annotationProcessorPaths`/`compilerArgs` (`-Xplugin:ErrorProne`) либо готовый профиль; проверь совместимость версии Error Prone с вашей JDK.
- Gradle: плагин `net.ltgt.errorprone` и конфигурация `errorprone { ... }`.
- NullAway — проверка nullability в Error Prone; требует аннотаций (`org.jspecify:jspecify` или `@Nullable`), включай постепенно по пакетам.
- Подавляй конкретные проверки точечно (`@SuppressWarnings("...")`) с пояснением, а не отключай плагин целиком.

## SpotBugs

SpotBugs ищет дефекты в байткоде: null-dereference, неверные сравнения, утечки ресурсов, ошибки многопоточности.

- Maven: `com.github.spotbugs:spotbugs-maven-plugin`, цель `spotbugs:check`.
- Gradle: плагин `com.github.spotbugs`, задача `spotbugsMain`/`spotbugsTest`; для нескольких модулей настрой `reports` и `effort`/`reportLevel`.
- Плагин `find-sec-bugs` добавляет проверки безопасности (см. [аудит безопасности](security-audit.md)).
- Исключения оформляй в XML-фильтре (`spotbugs-exclude.xml`) с указанием класса, метода и причины.
- Для старого кода фиксируй базовый фильтр исключений (`excludeFilter`), а не понижай порог до нуля.

## Checkstyle

Checkstyle проверяет стиль и соглашения: импорты, именование, размеры методов, Javadoc.

- Maven: `maven-checkstyle-plugin`, цель `checkstyle:check`.
- Gradle: встроенный плагин `checkstyle`, задачи `checkstyleMain`/`checkstyleTest`.
- Начни с готового набора (`google_checks.xml` или `sun_checks.xml`) и адаптируй под команду; не смешивай противоречащие правила с форматтером.
- Для форматирования предпочитай один инструмент: либо Spotless/форматтер, либо проверки отступов в Checkstyle.

## Spotless

Spotless автоматически форматирует код и проверяет формат.

- Maven: `com.diffplug.spotless:spotless-maven-plugin`, цели `spotless:check` и `spotless:apply`.
- Gradle: плагин `com.diffplug.spotless`, задачи `spotlessCheck` и `spotlessApply`.
- Форматтеры: `googleJavaFormat()`, `palantirJavaFormat()`, `eclipse()`, `removeUnusedImports()`, `trimTrailingWhitespace()`, `endWithNewline()`. Выбери один форматтер и закрепи его версию.
- Импорт-порядок и лицензионные заголовки настраивай явно.
- Не запускай `spotless:apply`/`spotlessApply` при проверке без запроса на изменение файлов: сначала `check`.

## PMD

PMD ищет потенциальные проблемы и нарушения правил: неиспользуемые переменные, сложные условия, copy-paste, неоптимальные конструкции.

- Maven: `maven-pmd-plugin`, цель `pmd:check`; правила подключай через `rulesets/java/...xml` или собственный файл.
- Gradle: встроенный плагин `pmd`, задача `pmdMain`.
- CPD (`pmd:cpd-check`) — поиск дублирования кода; порог задавай явно.
- Не включай все правила сразу на старом коде: начни с критичных категорий и расширяй.

## JaCoCo

JaCoCo измеряет покрытие строк, ветвей и инструкций.

- Maven: `jacoco-maven-plugin` — цели `prepare-agent`, `report`, `check`; порог (`minimum`/`maximum`) задаётся в `rules` (`LINE`, `BRANCH`, `INSTRUCTION`, `CLASS`).
- Gradle: встроенный плагин `jacoco`, задачи `jacocoTestReport` и `jacocoTestCoverageVerification`, затем подключение к `check`.
- Отчёты: HTML в `target/site/jacoco` или `build/reports/jacoco`; для CI можно XML.
- Исключай из покрытия сгенерированный код (DTO, mapper, `@Generated`), но не исключай бизнес-логику ради прохождения порога.
- Покрытие — метрика, а не цель: важнее проверенные ветви и негативные сценарии.

## Порядок проверок

Запускай от быстрых к долгим, чтобы падать рано:

1. Формат: `spotless:check` или `checkstyle:check` (не оба дублирующих).
2. Компиляция с предупреждениями и Error Prone.
3. SpotBugs, PMD.
4. Тесты и JaCoCo.

В Maven привяжи проверки к `verify`, в Gradle — к `check`, чтобы `./mvnw verify` и `./gradlew check` были единой точкой входа.

## Проверка результата

- [ ] Проверены существующие конфиги и команды проекта, они не перезаписаны вслепую.
- [ ] Компиляция использует `--release`/`options.release` и `-parameters`.
- [ ] Статический анализ и форматирование не конфликтуют; предупреждения не подавлены глобально.
- [ ] Исключения для старого кода оформлены явно (базовый набор/фильтры), а не отключением проверок.
- [ ] `./mvnw verify` или `./gradlew check` воспроизводимо запускает все проверки.
