# Миграции между версиями Kotlin и CI

Руководство описывает упорядоченное обновление Kotlin, Gradle, JDK и библиотек, работу с устаревшими API и настройку конвейера CI для Kotlin-проектов. Не фиксируй версии в коде и отчётах: определяй их по проекту и сверяй с первоисточниками.

## Шаг 1. Определи текущие и целевые версии

```bash
./gradlew -v
./gradlew --version
```

Проверь:

- `gradle/wrapper/gradle-wrapper.properties` — текущая версия Gradle;
- `gradle/libs.versions.toml` и `build.gradle.kts` — версии Kotlin, плагинов, kotlinx-библиотек;
- `jvmTarget`, `jvmToolchain` и версию JDK в CI;
- целевые версии по источникам:
  - [релизы Kotlin](https://kotlinlang.org/docs/releases.html) и страницы `whatsnew` для каждой промежуточной версии;
  - [руководство по совместимости Kotlin](https://kotlinlang.org/docs/compatibility-guide.html);
  - [совместимость Gradle и Kotlin](https://docs.gradle.org/current/userguide/compatibility.html) и матрица совместимости Kotlin Gradle Plugin;
  - [релизы kotlinx.coroutines](https://github.com/Kotlin/kotlinx.coroutines/releases), [kotlinx.serialization](https://github.com/Kotlin/kotlinx.serialization/releases) и других kotlinx-библиотек;
  - Maven Central для актуальных версий зависимостей.

Составь список обновляемых компонентов и проверь, нет ли в проекте плагинов, отстающих от целевой версии Kotlin (detekt, ktlint, Kover, KSP, kapt, Compose-компилятор).

## Шаг 2. Порядок обновления

1. **Gradle.** Обнови обёртку до версии, совместимой с целевым Kotlin Gradle Plugin: `./gradlew wrapper --gradle-version <версия> --gradle-distribution-sha256-sum <сумма>`. Проверь сборку на текущем Kotlin.
2. **Kotlin и плагины компилятора.** Подними версию Kotlin в каталоге версий. Если используется Compose, подключай плагин компилятора `kotlin("plugin.compose")` вместо прежнего отдельного плагина. Проверь версии kapt/KSP и аннотационных процессоров; при проблемах с kapt предпочти KSP.
3. **Опции компилятора.** Переведи `kotlinOptions { }` на `compilerOptions { }` (устарел с Kotlin 2.0), `-Xjvm-default` — на `jvmDefault`, `freeCompilerArgs` — на типизированные свойства (`optIn`, `progressiveMode`, `jvmTarget`, `languageVersion`, `apiVersion`). См. [Gradle](gradle.md#jdk-jvmtarget-и-опции-компилятора).
4. **Библиотеки.** Обнови kotlinx-библиотеки и зависимости до версий, совместимых с новым Kotlin; сверяй примечания к релизам и бинарную совместимость.
5. **Инструменты качества.** Обнови detekt, ktlint, Kover и проверь, что конфиги и правила поддерживаются новыми версиями.
6. **Компиляция и предупреждения.** Собери проект с `--warning-mode all` и включённым `allWarningsAsErrors` (можно временно, для поиска проблем). Исправляй каждое предупреждение по подсказке `ReplaceWith`, затем удаляй ненужные `@Suppress`.
7. **Тесты.** Прогони тесты всех модулей и платформ; для KMP — все цели, затронутые изменениями.

## Шаг 3. Изоляция языковой версии

- `languageVersion` и `apiVersion` в `compilerOptions` позволяют временно сохранить поведение старой версии, пока код мигрирует. Не оставляй их заниженными без плана: это скрывает несовместимости и мешает обновлению зависимостей.
- Для библиотек помни: `languageVersion` определяет, каким компилятором смогут собрать код потребители, а `apiVersion` — минимальную версию stdlib в рантайме. Подробности — в [руководстве по обратной совместимости](https://kotlinlang.org/docs/api-guidelines-backward-compatibility.html).
- `progressiveMode.set(true)` включает новое поведение языка заранее: полезно при подготовке к следующей версии, но может потребовать правок.
- Не используй `-Xsuppress-version-warnings` и подобные флаги, чтобы скрыть несовместимость инструментов.

## Шаг 4. Миграция на K2 (Kotlin 2.x)

- Компилятор K2 стал основным начиная с Kotlin 2.0. Поведение вывода типов и диагностик изменилось: сначала добейся зелёной сборки с предупреждениями, затем включай `allWarningsAsErrors`.
- `kotlinOptions` устарел — переведи все модули на `compilerOptions`.
- Плагин компилятора Compose поставляется вместе с Kotlin (`kotlin("plugin.compose")`); версия плагина совпадает с версией Kotlin.
- Проверь kapt-процессоры и KSP-плагины: они должны поддерживать K2 и целевую версию Kotlin. Если процессор не поддерживает K2, зафиксируй это как блокер и рассмотри замену или KSP.
- Устаревшие API: следуй циклу `@Deprecated` (предупреждение → ошибка → скрытие), указанному в `message` и `ReplaceWith`. Не подавляй `DEPRECATION` в новом коде.
- Для опциональных API используй `@RequiresOptIn` и явный `@OptIn` вместо глобального подавления.

## Шаг 5. Конвейер CI

Минимальный набор проверок для Kotlin-проекта:

- **JDK:** матрица поддерживаемых LTS-версий, совпадающая с `jvmTarget` и цепочкой инструментов.
- **Gradle:** обёртка `./gradlew`, проверка целостности обёртки, кэш Gradle и зависимостей.
- **Сборка и тесты:** `./gradlew check` (или `build`) с `--warning-mode all`; при необходимости `--no-daemon` в эфемерных контейнерах.
- **Качество:** `ktlintCheck`, `detekt`, `koverVerify`, `apiCheck` — через `check` или отдельными шагами.
- **Воспроизводимость:** проверка `gradle/verification-metadata.xml` и lock-файлов; никаких динамических версий.
- **Публикация:** только по тегу или ручному запуску, с секретами из окружения и минимальными `permissions` в workflow.
- **Безопасность:** закрепляй действия CI по SHA или проверяй обновления, не печатай секреты в логах, не запускай недоверенный код из pull request с доступом к секретам.

Пример шагов GitHub Actions (версии действий сверь с актуальными):

```yaml
name: ci
on:
  push:
    branches: [main]
  pull_request:

permissions:
  contents: read

jobs:
  build:
    runs-on: ubuntu-latest
    strategy:
      matrix:
        java: [17, 21]
    steps:
      - uses: actions/checkout@<версия>
      - uses: actions/setup-java@<версия>
        with:
          distribution: temurin
          java-version: ${{ matrix.java }}
      - uses: gradle/actions/setup-gradle@<версия>
      - run: ./gradlew check --warning-mode all
```

- Для KMP добавь шаги под платформы (например, Xcode для iOS-целей) и не собирай все цели в каждом задании без необходимости.
- Для Android добавь сборку вариантов и проверку манифеста — это отдельный слой.
- В GitLab CI и других системах кэшируй `~/.gradle/caches` и `~/.gradle/wrapper`, задавай `GRADLE_USER_HOME` и используй те же команды, что и локально.

## Шаг 6. Проверка после миграции

- Сборка и тесты зелёные на всех поддерживаемых JDK и платформах.
- Нет новых предупреждений компилятора; `allWarningsAsErrors` включён в CI.
- Обновлены `.api`-файлы, если изменился публичный API, и это отражено в отчёте.
- Обновлены `gradle/verification-metadata.xml` и lock-файлы, если менялись зависимости.
- В отчёте перечислены обновлённые компоненты, найденные несовместимости и то, что проверить не удалось.

## Контрольный список

- [ ] Версии Gradle, Kotlin, JDK и библиотек определены по проекту и сверены с первоисточниками.
- [ ] Обновление выполнено по порядку: Gradle → Kotlin → опции → библиотеки → инструменты → тесты.
- [ ] `kotlinOptions` и `-Xjvm-default` заменены на `compilerOptions` и `jvmDefault`.
- [ ] Предупреждения исправлены, а не подавлены; `allWarningsAsErrors` включён в CI.
- [ ] CI проверяет сборку, тесты, качество, покрытие и воспроизводимость.
- [ ] Секреты не попадают в логи и доступны только доверенным заданиям.
