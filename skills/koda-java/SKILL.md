---
name: koda-java
description: "Используй при разработке, рефакторинге, сборке и проверке Java-проектов: выбор и миграция версий JDK, Maven и Gradle, статический анализ и форматирование, тестирование, JVM и профилирование, конкурентность, доступ к данным, логирование и аудит безопасности Java-приложений."
license: MIT
metadata:
  author: koda
  version: "1.0.0"
  tags: [java, jvm, maven, gradle, безопасность]
---

# Разработка на Java

Сначала уточни задачу и ограничения проекта. Определи версию JDK и сборщика, не полагаясь на память:

```bash
java -version
javac -version
./mvnw -v    # или mvn -v
./gradlew -v # или gradle -v
```

Проверь `pom.xml` или `build.gradle.kts` с `settings.gradle.kts`, `.mvn/`, `gradle/wrapper/gradle-wrapper.properties`, матрицу CI и Docker-образы. Версии в навыке не зафиксированы: сверяй актуальные данные по [примечаниям к выпускам OpenJDK](https://openjdk.org/projects/jdk/), [Oracle Java SE](https://docs.oracle.com/en/java/javase/), [Maven Central](https://central.sonatype.com/), [GitHub Security Advisories](https://github.com/advisories) и [NVD](https://nvd.nist.gov/).

## Версии Java и сборка

- [Версии JDK и миграции](references/java-versions.md): LTS-ветки, современные возможности языка и API, переход между версиями. Используй возможности не выше `--release` или toolchain проекта.
- [Maven](references/maven.md): обёртка `mvnw`, эффективный POM, `dependencyManagement` и BOM, области зависимостей, плагины, публикация.
- [Gradle](references/gradle.md): обёртка, Kotlin DSL, каталог версий, платформы, toolchain, кэши, публикация.

Используй обёртку сборщика из репозитория и закреплённые версии плагинов, не меняй способ воспроизводимой сборки без необходимости.

## Качество и тестирование

- [Качество кода](references/quality.md): `javac --release` и `-Xlint`, Error Prone, SpotBugs, Checkstyle, Spotless, PMD и JaCoCo. Сначала проверь существующие конфиги и команды проекта, не перезаписывай их вслепую.
- [Тестирование](references/testing.md): JUnit 5/6, AssertJ, Mockito, Testcontainers, параметризованные тесты, Surefire/Failsafe и покрытие.

## JVM, конкурентность и данные

- [JVM и производительность](references/jvm-performance.md): heap, сборщики мусора, JFR, async-profiler и JMH. Снимай профиль до оптимизации и сравнивай замеры.
- [Конкурентность и HTTP](references/concurrency.md): `java.util.concurrent`, виртуальные потоки, structured concurrency, `ScopedValue` и `HttpClient`.
- [Доступ к данным и логирование](references/data-access.md): JDBC, JPA/Hibernate, пулы соединений, SLF4J, Logback и Log4j2.

## Безопасность, CI и экосистема

Следуй [порядку аудита безопасности](references/security-audit.md): десериализация, инъекции, XXE, криптография, TLS, секреты, OWASP, проверка зависимостей через OWASP Dependency-Check, Grype, OSV-Scanner и GitHub Advisories.

[CI](references/ci.md): GitHub Actions, GitLab CI, кэширование, матрица JDK и проверки перед слиянием.

Spring Framework и Spring Boot здесь не дублируются: для них используй навык `spring-boot-microservices`, а сюда обращайся за общими вопросами Java, JVM и сборки.

## Проверка результата

Запусти применимые проверки и тесты проекта (`./mvnw verify` или `./gradlew check`). В отчёте отделяй ошибки от рекомендаций, укажи изменённые файлы и проверки, которые выполнить не удалось.
