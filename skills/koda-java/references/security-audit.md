# Аудит безопасности Java-приложений

Навык задаёт воспроизводимый процесс аудита Java-проектов: от инвентаризации JDK и зависимостей до анализа кода, конфигураций, криптографии и цепочки поставок.

Конкретные уязвимости и минимальные безопасные версии меняются постоянно, поэтому здесь нет фиксированного перечня CVE. Сверяй актуальные данные по официальным источникам из шага 2.

**Режим работы по умолчанию — только чтение и отчёт.** Не обновляй зависимости, не меняй конфигурацию и код без явного запроса пользователя «исправь», «обнови» или «примени митигацию».

## Шаг 1. Инвентаризация окружения и зависимостей

Собери фактические версии всех слоёв, а не только локального CLI:

```bash
java -version
javac -version
./mvnw -v 2>/dev/null || mvn -v 2>/dev/null || true
./gradlew -v 2>/dev/null || gradle -v 2>/dev/null || true

# Список зависимостей
./mvnw -q dependency:tree 2>/dev/null || true
./gradlew -q dependencies --configuration runtimeClasspath 2>/dev/null || true
```

Проверь:

- версию JDK в `pom.xml`/`build.gradle.kts`, `.java-version`, CI и Docker-образе (`Dockerfile`, `docker-compose.yml`, базовые образы);
- версии фреймворков и библиотек: Spring Framework/Boot, Hibernate, Jackson, Log4j2, Logback, Tomcat/Jetty/Undertow, Netty, Apache Commons, XStream, SnakeYAML, драйверы БД;
- есть ли зависимости без явных версий (управляются родительским POM/BOM — проверь фактическую версию через `dependency:tree`/`dependencies`);
- наличие `maven-enforcer-plugin` или правил Gradle, запрещающих динамические версии (`LATEST`, `RELEASE`, диапазоны `[1.0,)`);
- репозитории в `pom.xml`/`settings.gradle.kts`: нет ли недоверенных или HTTP-репозиториев;
- секреты в репозитории: `.env`, `application.properties`/`application.yml`, `*.jks`, `*.p12`, ключи, токены в истории Git;
- конфигурацию сериализации, TLS, JNDI, логирования и флагов JVM в скриптах запуска и Helm/Docker.

## Шаг 2. Сверка версий с официальными источниками

| Компонент | Где проверять |
|---|---|
| JDK | [Oracle Java SE release notes](https://docs.oracle.com/en/java/javase/), [OpenJDK JDK](https://openjdk.org/projects/jdk/), [Oracle Support Roadmap](https://www.oracle.com/java/technologies/java-se-support-roadmap.html), бюллетени дистрибутива (Temurin/Corretto/Zulu) |
| Maven-зависимости | [Maven Central](https://central.sonatype.com/), [GitHub Security Advisories](https://github.com/advisories), [NVD](https://nvd.nist.gov/), [OSV](https://osv.dev/) |
| Spring | [Spring Security Advisories](https://spring.io/security), [GitHub advisories Spring](https://github.com/spring-projects/spring-framework/security/advisories) |
| Hibernate / Jackson / Log4j / Tomcat / Netty | бюллетени и advisories соответствующих проектов на GitHub, релизы с исправлениями |
| Общие базы | [CVE.org](https://www.cve.org/), [CISA KEV](https://www.cisa.gov/known-exploited-vulnerabilities-catalog), [GitHub Advisory Database](https://github.com/advisories) |

Правила сверки:

- учитывай срок поддержки ветки JDK и фреймворка: ветка может быть уже EOL или получать только security-исправления;
- для каждой находки фиксируй идентификатор (CVE/GHSA), затронутые диапазоны версий, условия эксплуатации и версию с исправлением;
- при расхождении источников приоритет отдавай бюллетеню поставщика и указывай это в отчёте;
- не утверждай, что уязвимость подтверждена, пока не сопоставил её с фактической версией зависимости и не проверил по первоисточнику.

## Шаг 3. Автоматическая проверка зависимостей

Используй инструменты, но проверяй их вывод вручную: ложные срабатывания и пропуски возможны.

**OWASP Dependency-Check:**

```bash
# Maven (плагин требует Maven 3.8.1+)
./mvnw org.owasp:dependency-check-maven:check -DfailBuildOnCVSS=7

# Ключ NVD передавай через переменную окружения, а не в командной строке
./mvnw org.owasp:dependency-check-maven:check -DfailBuildOnCVSS=7 -DnvdApiKeyEnvironmentVariable=NVD_API_KEY
```

- В Gradle подключай плагин `org.owasp.dependencycheck` и задачу `dependencyCheckAnalyze`.
- Отчёты HTML/JSON/SARIF сохраняй как артефакт CI; порог `failBuildOnCVSS` выбирай вместе с командой.
- Подавления (`suppression.xml`) оформляй с причиной и сроком пересмотра, а не «чтобы сборка прошла».

**SBOM и Grype:**

```bash
syft dir:. -o cyclonedx-json=sbom.json
grype sbom:sbom.json
# или сканирование каталога и образа
grype dir:.
grype <image>:<tag>
```

**OSV-Scanner:** запускай по `pom.xml` или каталогу проекта (синтаксис зависит от версии — сверься с `osv-scanner --help`), например `osv-scanner --lockfile=pom.xml`.

**GitHub:** включи оповещения Dependabot и проверку зависимостей для запросов на слияние, проверяй [GitHub Advisories](https://github.com/advisories). Для Gradle и Maven без файла блокировки сверяй фактическое дерево зависимостей, а не только прямые объявления.

## Шаг 4. Аудит кода и конфигурации (OWASP для Java)

Проверяй кодовую базу через `grep_search` и чтение критических модулей по категориям.

### Десериализация и парсинг

- Запрещён `ObjectInputStream` на недоверенных данных (сеть, файлы, кэш, очереди, сессии). Если десериализация неизбежна — задай `ObjectInputFilter` (или `-Djdk.serialFilter=...`) с белым списком классов и лимитами глубины/массива.
- Запрещены `XMLDecoder`, `XStream` без явного `allowTypes`/`denyTypes`, Jackson с `enableDefaultTyping`/`activateDefaultTyping` (полиморфная десериализация), `readObject`-ловушки в классах.
- Для JSON используй DTO с явными типами, не `Object`/`Map<String, Object>` для недоверенного ввода.
- Проверь YAML-парсеры (SnakeYAML) и настройки безопасной загрузки.
- Проверь `Serializable` в классах, принимающих внешние данные; предпочитай JSON.

### Инъекции

- SQL: только `PreparedStatement`/параметры JPQL; проверь конкатенацию в native-запросах, `ORDER BY`/имена таблиц — по белому списку.
- JPQL/HQL: не подставляй значения через `+`; для динамических условий используй Criteria API или именованные параметры.
- Команды ОС: не передавай пользовательский ввод в `Runtime.exec()`/`ProcessBuilder` с `sh -c`; используй список аргументов и проверяй допустимые значения.
- Пути: нормализуй (`Path.normalize()`), проверяй, что итоговый путь находится внутри разрешённого каталога (`startsWith`), не доверяй имени файла от пользователя; защита от Zip Slip при распаковке архивов.
- Шаблоны и выражения: не подставляй ввод в SpEL, OGNL, EL, шаблонизаторы (FreeMarker/Thymeleaf) без экранирования и белого списка.
- LDAP/JNDI: запрети удалённую загрузку классов (`com.sun.jndi.ldap.object.trustURLCodebase=false`, `com.sun.jndi.rmi.object.trustURLCodebase=false`), не делай `lookup()` по пользовательским именам.
- Логирование: не подставляй пользовательский ввод в шаблоны логов с JNDI/lookup-возможностями; используй актуальные версии Log4j2/Logback.

### XXE и XML

При парсинге недоверенного XML отключи DTD и внешние сущности:

```java
DocumentBuilderFactory factory = DocumentBuilderFactory.newInstance();
factory.setFeature("http://apache.org/xml/features/disallow-doctype-decl", true);
factory.setFeature("http://xml.org/sax/features/external-general-entities", false);
factory.setFeature("http://xml.org/sax/features/external-parameter-entities", false);
factory.setXIncludeAware(false);
factory.setExpandEntityReferences(false);
```

Аналогично настрой `SAXParserFactory`, `XMLInputFactory` (`SUPPORT_DTD=false`, `IS_SUPPORTING_EXTERNAL_ENTITIES=false`), `TransformerFactory` и `XPathFactory` (`XMLConstants.FEATURE_SECURE_PROCESSING`). Проверь библиотеки, парсящие XML по умолчанию.

### SSRF и сетевые вызовы

- Не делай исходящие запросы по произвольным пользовательским URL без белого списка схем (только `https`), хостов и портов.
- Блокируй после DNS-разрешения `127.0.0.0/8`, `169.254.169.254`, RFC1918, `::1`, link-local и внутренние домены; учитывай редиректы.
- Не отключай проверку TLS и не используй «доверять всем» `TrustManager`/`HostnameVerifier`.

### Криптография и пароли

- Пароли хэшируй через Argon2id (например, Bouncy Castle/Spring Security), bcrypt, scrypt или PBKDF2 с разумной стоимостью; не используй MD5/SHA-1/SHA-256 без соли для паролей.
- Сравнение секретов и подписей — `MessageDigest.isEqual()`/`constantTimeEquals`, а не `equals`.
- Симметричное шифрование — AES-GCM (`AES/GCM/NoPadding`) с уникальным случайным nonce/IV на каждое шифрование; не используй ECB и не переиспользуй IV.
- Случайность для токенов и ключей — `SecureRandom`, не `Random`/`Math.random()`.
- Ключи и пароли — в секрет-хранилище (Vault, AWS/GCP Secrets Manager, Kubernetes Secrets с ограничением доступа) или переменных окружения; не в коде, `application.properties`, `Dockerfile` и Git.
- TLS: минимум TLS 1.2, предпочтительно TLS 1.3; явные truststore/keystore, проверка имени хоста включена; отключи SSLv3/TLS 1.0/1.1.
- JWT: проверяй подпись, алгоритм (`alg` не `none`), срок действия, издателя и аудиторию; не доверяй заголовкам без проверки.

### Аутентификация, авторизация, сессии

- Проверь, что каждый эндпоинт с данными требует аутентификации и проверяет права на конкретный объект (IDOR).
- Сессии: `HttpOnly`, `Secure`, `SameSite`, ротация идентификатора после логина; таймауты и отзыв токенов.
- CORS: явный белый список источников, без `*` для credentialed-запросов.
- Ошибки не раскрывают стектрейсы, SQL и внутренние идентификаторы в продакшене.

### Секреты и цепочка поставок

- Проверь историю Git и артефакты на случайно закоммиченные ключи; при находке считай ключ скомпрометированным и требуй ротации.
- В CI используй секреты, а не переменные в открытом виде; ограничивай права токенов и действия сторонних GitHub Actions.
- Зафиксируй версии зависимостей, используй BOM, не подключай SNAPSHOT в продакшене.
- Проверь, что сборка не тянет зависимости из недоверенных репозиториев и что плагины сборки закреплены по версиям.

## Шаг 5. Формат итогового отчёта

Оформляй результат структурированно:

1. **Область проверки и ограничения** — что проверено, к каким окружениям и секретам не было доступа; отсутствие находок без проверки не означает безопасность.
2. **Инвентарь версий** — JDK, сборщик, фреймворки, ключевые библиотеки, базовые образы.
3. **Таблица находок** от `Critical` к `Low`:
   - серьёзность и CVE/GHSA (если применимо);
   - компонент и доказательство (файл, строка, вывод команды);
   - сценарий эксплуатации и условия достижимости;
   - конкретное исправление (целевая версия и временная митигация);
   - способ проверки после исправления.
4. **План срочных действий**: приоритет 1 — критические уязвимости JDK/фреймворков и утечки секретов (с ротацией), приоритет 2 — исправления кода (десериализация, инъекции, XXE, TLS), приоритет 3 — усиление конфигурации, зависимостей и CI.

## Критерий завершения

Аудит завершён, когда:

- фактические версии JDK, сборщика и зависимостей сопоставлены с актуальными официальными источниками;
- выполнен автоматический скан зависимостей (Dependency-Check/Grype/OSV) и проверены результаты;
- проверены опасные паттерны кода и конфигурации из шага 4;
- каждая находка подтверждена файлом или командой, а непроверенные области перечислены явно.
