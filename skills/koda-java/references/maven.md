# Maven: сборка, зависимости и публикация

Руководство для проектов на Maven: обёртка, структура POM, управление версиями, плагины и публикация артефактов.

## Обёртка и версии

Всегда используй обёртку из репозитория: `./mvnw` (на Windows — `mvnw.cmd`). Она фиксирует версию Maven в `.mvn/wrapper/maven-wrapper.properties`. Если обёртки нет, не добавляй её без согласования; проверь `mvn -v` и `pom.xml` (`maven.compiler.release`, версия плагинов).

Полезные команды:

```bash
./mvnw -v
./mvnw help:effective-pom
./mvnw validate
./mvnw clean verify
./mvnw -pl module-a -am test
./mvnw -T 1C verify
./mvnw dependency:tree
./mvnw dependency:tree -Dincludes=groupId:artifactId
./mvnw versions:display-dependency-updates
./mvnw versions:display-plugin-updates
```

Не запускай `versions:use-latest-versions` вслепую: обновляй зависимости осознанно и проверяй тестами. В CI добавляй `-B` (batch mode) и `-ntp` (без прогресс-бара) для чистого лога.

## Структура POM

- Наследуйся от родительского POM осознанно: `spring-boot-starter-parent`, корпоративный parent или собственный aggregator-POM.
- Свойства версий выноси в `<properties>` и не дублируй версии в `<dependencies>`.
- `dependencyManagement` задаёт версии, но не подключает зависимость. Для импорта BOM используй:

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
```

- BOM импортируй в `dependencyManagement`, а не в `<dependencies>`.
- Области зависимостей: `compile` (по умолчанию), `provided`, `runtime`, `test`, `system` (избегай), `import` (только в `dependencyManagement`).
- Исключения (`<exclusions>`) используй точечно и объясняй, зачем они нужны. Проверяй результат через `dependency:tree`.
- Не подключай одну библиотеку в разных версиях: конфликт версий решается через `dependencyManagement` или BOM, а не случайным порядком в POM.
- Для библиотек указывай `maven.compiler.release` (а не только `source`/`target`), чтобы компилировать против API целевой версии и не использовать методы из более новых JDK.
- Компилятор настраивай с `-parameters` (нужен для именования параметров в рефлексии и фреймворках) и предупреждениями:

```xml
<plugin>
    <groupId>org.apache.maven.plugins</groupId>
    <artifactId>maven-compiler-plugin</artifactId>
    <configuration>
        <release>${maven.compiler.release}</release>
        <parameters>true</parameters>
        <compilerArgs>
            <arg>-Xlint:all,-processing</arg>
        </compilerArgs>
    </configuration>
</plugin>
```

## Multi-module

- Реактор собирает модули в порядке зависимостей; используй `-pl` и `-am` для точечной сборки.
- Общие версии и плагины держи в родительском POM, не копируй между модулями.
- Избегай циклических зависимостей между модулями; выноси общие типы в отдельный модуль.
- Для параллельной сборки проверяй, что плагины потокобезопасны (`-T 1C`).

## Плагины и жизненный цикл

Жизненный цикл: `validate → compile → test → package → verify → install → deploy`. Привязывай проверки к `verify`, чтобы `./mvnw verify` запускал всё необходимое.

- `maven-enforcer-plugin`: правила версии Maven, JDK, запрет дублирующихся зависимостей и конфликтов.
- `maven-surefire-plugin` — модульные тесты (`*Test`), `maven-failsafe-plugin` — интеграционные (`*IT`, фазы `integration-test`/`verify`).
- `jacoco-maven-plugin` — покрытие, см. [качество](quality.md).
- `maven-jar-plugin`/`maven-shade-plugin`/`maven-assembly-plugin` — упаковка; для исполняемых JAR указывай `Main-Class` в манифесте.
- `maven-source-plugin` и `maven-javadoc-plugin` — исходники и документация для публикации библиотек.
- `flatten-maven-plugin` — корректные версии в опубликованном POM при использовании CI-friendly версий (`${revision}`).
- Плагины закрепляй по версиям; не полагайся на версии по умолчанию из супер-POM.

## Профили и настройки

- Профили (`<profiles>`) — для различий окружений и сборок; не прячь в них обязательные зависимости.
- `settings.xml` (обычно `~/.m2/settings.xml`) содержит зеркала, серверы и учётные данные. Никогда не коммить `settings.xml` с паролями и токенами; в CI используй переменные окружения или секреты.
- Для офлайн-сборок применяй `-o`, но помни, что репозиторий должен быть прогрет.
- Кэш локального репозитория (`~/.m2/repository`) в CI кэшируй по хэшу `pom.xml`/`mvnw`.

## Публикация

- Для Maven Central используй актуальные требования Central Portal (проверь на [central.sonatype.com](https://central.sonatype.com/)): координаты, `name`, `description`, `url`, лицензия, разработчики, SCM, источники, javadoc, подписи GPG.
- `distributionManagement` описывает репозиторий релизов и снапшотов; учётные данные бери из `settings.xml`/секретов CI.
- Снапшоты не публикуй как релизы; версии без `-SNAPSHOT` не перезаписывай.
- Для воспроизводимых сборок задай `project.build.outputTimestamp` (например, дату коммита) и проверяй, что повторная сборка даёт тот же артефакт.
- Перед публикацией запусти `./mvnw clean verify` и проверь `dependency:tree` на неожиданные зависимости.

## Проверка результата

- [ ] Сборка идёт через `./mvnw`, версия Maven и плагинов закреплена.
- [ ] `./mvnw help:effective-pom` не показывает неожиданных версий и дубликатов.
- [ ] `dependency:tree` не содержит конфликтов и лишних транзитивных зависимостей.
- [ ] `./mvnw verify` проходит без ошибок, тесты и интеграционные тесты запускаются.
- [ ] Секреты не хранятся в `pom.xml` и не коммитятся в `settings.xml`.
