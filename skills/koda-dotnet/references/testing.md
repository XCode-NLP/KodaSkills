# Тестирование .NET-проектов

Руководство описывает выбор тестовой платформы, модульные и интеграционные тесты, библиотеки утверждений и моков, Testcontainers и измерение покрытия.

## Шаг 1. Инвентаризация тестовой инфраструктуры

Проверь:

- тестовые проекты (`tests/`, `*.Tests.csproj`) и используемые платформы: xUnit, NUnit, MSTest, TUnit;
- `global.json` — выбор средства запуска тестов (`test.runner`, доступно в .NET 10+);
- `Directory.Build.props` — общие настройки тестов;
- пакеты утверждений, моков и покрытия;
- команды запуска тестов в CI и существующие фильтры.

Не добавляй вторую тестовую платформу в один проект без причины; следуй принятому в репозитории выбору.

## Шаг 2. Выбор платформы и запуск

- **xUnit** — распространённый выбор для новых проектов: `[Fact]`, `[Theory]`, `[InlineData]`, `[MemberData]`, `IClassFixture<T>`, `IAsyncLifetime`.
- **NUnit** — `[Test]`, `[TestCase]`, `[SetUp]`, `[TearDown]`.
- **MSTest** — `[TestClass]`, `[TestMethod]`, `[DataRow]`.
- Шаблоны проектов: `dotnet new xunit`, `dotnet new nunit`, `dotnet new mstest`.

Базовые команды:

```bash
dotnet test -c Release --no-build
dotnet test -c Release --filter "FullyQualifiedName~OrderService"
dotnet test -c Release --logger "console;verbosity=detailed"
dotnet test -c Release --logger trx --results-directory TestResults
```

Правила:

- В CI разделяй `dotnet build` и `dotnet test --no-build`, чтобы не собирать проект дважды.
- Используй `--filter` для точечного запуска при отладке, но в CI запускай весь набор.
- Сохраняй результаты в `TestResults` и публикуй их как артефакт.
- В .NET 10+ средство запуска выбирается в `global.json`:

```json
{
  "test": {
    "runner": "Microsoft.Testing.Platform"
  }
}
```

- При использовании Microsoft.Testing.Platform (MTP) доступны его параметры, например `dotnet test --coverage --coverage-output-format cobertura`; для проектов на MTP подключай `Microsoft.Testing.Extensions.CodeCoverage` или `coverlet.MTP`.

## Шаг 3. Качество тестов

- Один тест проверяет одно поведение; название описывает ожидаемое поведение и условие.
- Структура теста: подготовка (Arrange), действие (Act), проверка (Assert).
- Тесты детерминированы: не используй реальные часы, случайные значения, `Thread.Sleep` и внешнюю сеть. Для времени применяй `TimeProvider` (.NET 8+) и `FakeTimeProvider` из `Microsoft.Extensions.TimeProvider.Testing`.
- Тесты независимы друг от друга и не зависят от порядка запуска; общее состояние сбрасывай в фикстурах.
- Не проверяй приватные методы через рефлексию: тестируй публичное поведение.
- Для асинхронного кода передавай `CancellationToken` и проверяй отмену.

## Шаг 4. Утверждения и моки

### FluentAssertions

- FluentAssertions даёт читаемые утверждения (`result.Should().Be(expected)`, `collection.Should().ContainSingle()`).
- Перед подключением проверь условия лицензии текущей версии пакета: они менялись, и для части сценариев может требоваться коммерческая лицензия.
- Не смешивай в одном проекте несколько библиотек утверждений без причины; в простых случаях достаточно встроенных `Assert` xUnit/NUnit/MSTest.

### Моки и подделки

- **NSubstitute** — `Substitute.For<T>()`, `Returns`, `Received`.
- **Moq** — `new Mock<T>()`, `Setup`, `Verify`.
- **FakeItEasy** — `A.Fake<T>()`, `A.CallTo`.
- Для простых интерфейсов пиши ручные подделки (fakes): они читаемее и не требуют библиотеки.
- Проверяй только значимые взаимодействия; не завязывай тест на каждую деталь вызова.
- Не мокируй типы, которые не принадлежат проекту, без необходимости: лучше изолировать адаптер и подменить его.

## Шаг 5. Интеграционные тесты и Testcontainers

- Интеграционные тесты проверяют взаимодействие с реальной базой данных, брокером или внешним сервисом; держи их отдельно от быстрых модульных тестов.
- **Testcontainers for .NET** поднимает контейнеры в тестах: пакеты `Testcontainers`, `Testcontainers.PostgreSql`, `Testcontainers.MsSql`, `Testcontainers.MySql` и другие.
- Запускай контейнер в `IAsyncLifetime`/фикстуре, дожидайся готовности через стратегии ожидания и останавливай после тестов.
- Для Testcontainers нужен Docker; в CI проверь его доступность на раннере (на `ubuntu-latest` обычно доступен).
- Применяй миграции к тестовой базе перед тестами и очищай данные между тестами.
- Для ASP.NET Core используй `WebApplicationFactory<T>`; это отдельный слой, не смешивай его с модульными тестами домена.

## Шаг 6. Покрытие кода

Для VSTest (xUnit, NUnit, MSTest):

```bash
dotnet test -c Release --collect:"XPlat Code Coverage"
```

- `XPlat Code Coverage` — сборщик Coverlet; результат `coverage.cobertura.xml` появится в каталоге `TestResults`.
- Встроенный сборщик Microsoft вызывается именем `"Code Coverage"` и создаёт двоичный `.coverage`.
- Для преобразования и отчётов используй `dotnet-coverage` и ReportGenerator (`dotnet tool install --global dotnet-reportgenerator-globaltool`).
- Для MTP используй `dotnet test --coverage --coverage-output-format cobertura` и пакет `Microsoft.Testing.Extensions.CodeCoverage`.
- Не гонись за 100%: покрывай критичные ветки и граничные случаи; исключай сгенерированный код и миграции.
- Задавай порог покрытия только после стабилизации набора тестов; падение ниже порога должно ломать CI.

## Шаг 7. Отчёты в CI

- Сохраняй `TestResults` как артефакт при любом исходе (`if: always()` в GitHub Actions, `when: always` в GitLab CI).
- Для GitLab CI с JUnit подключи пакет `JunitXml.TestLogger` и используй `--logger "junit;LogFilePath=TestResults/test-results.xml"`, либо преобразуй TRX в JUnit.
- Не скрывай падения тестов через `continue-on-error` без явного решения.

## Чек-лист перед сдачей

- [ ] Тестовый проект использует принятую в репозитории платформу; новая платформа не добавлена без причины.
- [ ] `dotnet test -c Release` проходит локально и в CI; результаты сохранены как артефакт.
- [ ] Тесты детерминированы, изолированы и не зависят от порядка запуска.
- [ ] Для времени и случайности используются подменяемые абстракции, а не реальные часы и `Random`.
- [ ] Моки проверяют значимые взаимодействия; для простых зависимостей есть ручные подделки.
- [ ] Интеграционные тесты с Testcontainers требуют Docker и корректно останавливают контейнеры.
- [ ] Покрытие собирается выбранным способом; порог (если задан) согласован с командой.
