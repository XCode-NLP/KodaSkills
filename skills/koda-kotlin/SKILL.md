---
name: koda-kotlin
description: "Используй при разработке, рефакторинге, сборке и тестировании проектов на Kotlin: идиомы языка, корутины и Flow, Gradle и Kotlin DSL, Kotlin Multiplatform, инструменты качества (ktlint, detekt, Kover), Java-интероперабельность, производительность, миграции между версиями Kotlin, CI и аудит безопасности Kotlin-проектов."
license: MIT
metadata:
  author: koda
  version: "1.0.0"
  tags: [kotlin, jvm, gradle, корутины, безопасность]
---

# Разработка на Kotlin

Сначала определи окружение и ограничения проекта, затем загружай только нужные материалы.

## Определи окружение

Проверь фактические версии и тип проекта до любых изменений (версии не фиксируй — бери из проекта и сверяй с первоисточниками):

```bash
kotlinc -version
./gradlew -v
java -version
```

- Версия Kotlin: `gradle/libs.versions.toml`, `build.gradle.kts`, `settings.gradle.kts`, плагин `org.jetbrains.kotlin.*`. Сверь ветку с [релизами Kotlin](https://kotlinlang.org/docs/releases.html) и [руководством по совместимости](https://kotlinlang.org/docs/compatibility-guide.html).
- JDK и `jvmTarget`: `kotlin.jvmToolchain` или `java.toolchain`, `compilerOptions.jvmTarget`, матрица CI.
- Тип проекта: Kotlin/JVM, Android (`com.android.application` или `com.android.library`), Kotlin Multiplatform (`kotlin("multiplatform")`), серверный слой (Spring и подобные).
- Сборщик: Gradle (обычно через `./gradlew`), реже Maven. Проверь `gradle/wrapper/gradle-wrapper.properties` и версию Gradle.

## Язык и идиомы

Открой [руководство по идиомам Kotlin](references/idioms.md): null-safety, `data`/`sealed`/`value`-классы, `when`, расширения, делегаты, `inline`/`reified`, `Result`, области видимости, `const`/`companion`.

## Корутины и Flow

Открой [руководство по корутинам](references/coroutines.md): структурная конкурентность, `CoroutineScope` и `SupervisorJob`, диспетчеры, `Flow`/`StateFlow`/`SharedFlow`, отмена, исключения и тестирование через `kotlinx-coroutines-test`.

## Gradle и Kotlin DSL

Открой [руководство по Gradle](references/gradle.md): version catalog, плагины, опции компилятора, цели KMP, публикация, зависимости и воспроизводимость сборки. Примеры конфигураций — в [configs.md](references/configs.md) и каталоге [assets](assets/).

## Качество и тестирование

В [обзоре инструментов качества](references/quality-tools.md) выбери ktlint, detekt, Kover или JaCoCo, `explicitApi` и строгие предупреждения. Тесты — в [руководстве по тестированию](references/testing.md): JUnit 5, Kotest, MockK, property-based и корутинные тесты.

## Java-интероперабельность и производительность

Открой [руководство по интеропу с Java](references/java-interop.md) для `@JvmStatic`, `@JvmOverloads`, `@JvmField`, `@Throws` и работы с платформенными типами. При оптимизациях — [руководство по производительности](references/performance.md).

## Безопасность

Следуй [порядку аудита](references/security-audit.md): десериализация, инъекции, секреты, зависимости и OWASP. Актуальные уязвимости сверяй по GitHub Advisories, NVD и бюллетеням поставщиков.

## Миграции и CI

В [руководстве по миграциям и CI](references/migrations-and-ci.md) — порядок обновления Kotlin, Gradle и библиотек, исправление предупреждений и настройка конвейера.

## Проверка результата

Запусти компиляцию и тесты затронутых модулей (`./gradlew :module:compileKotlin :module:test`), затем применимые проверки стиля и анализа. В отчёте отделяй ошибки от рекомендаций, перечисли выполненные проверки и то, что выполнить не удалось.
