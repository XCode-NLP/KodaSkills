# CI для .NET-проектов

Руководство по настройке сборки, проверок, тестов и кэширования в CI для проектов на C# и .NET.

## Общие правила

- Используй тот же SDK, что зафиксирован в `global.json`, и не полагайся на предустановленную версию в образе агента.
- Запускай те же команды, что и разработчик: `dotnet restore`, `dotnet build -c Release`, `dotnet test -c Release`, `dotnet format --verify-no-changes`.
- Порядок шагов: восстановление зависимостей → сборка → быстрые проверки (формат) → тесты → тяжёлые проверки (интеграционные тесты, публикация, аудит).
- Не подавляй ошибки через `|| true` и `continue-on-error` без явного решения.
- Сохраняй результаты тестов и бинарные логи сборки как артефакты.
- Кэшируй пакеты NuGet (`~/.nuget/packages` или `NUGET_PACKAGES`) по хэшу файлов сборки.
- В pull request из форков не раскрывай секреты; ограничивай права токена (`permissions: contents: read`).
- Для внешних действий фиксируй мажорную версию или SHA и проверяй поставщика.
- Для настольных приложений Windows используй Windows-раннер или задавай `EnableWindowsTargeting=true` при сборке на Linux/macOS.

## GitHub Actions

Пример для обычного проекта:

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
    steps:
      - uses: actions/checkout@v4

      - uses: actions/setup-dotnet@v4
        with:
          global-json-file: global.json

      - name: Cache NuGet packages
        uses: actions/cache@v4
        with:
          path: ~/.nuget/packages
          key: ${{ runner.os }}-nuget-${{ hashFiles('**/packages.lock.json', '**/Directory.Packages.props', '**/*.csproj') }}
          restore-keys: |
            ${{ runner.os }}-nuget-

      - name: Restore
        run: dotnet restore --locked-mode

      - name: Build
        run: dotnet build -c Release --no-restore -p:TreatWarningsAsErrors=true

      - name: Test
        run: dotnet test -c Release --no-build --logger trx --results-directory TestResults

      - name: Check formatting
        run: dotnet format --verify-no-changes --no-restore

      - name: Audit dependencies
        run: dotnet package list --vulnerable --include-transitive

      - name: Upload test results
        if: always()
        uses: actions/upload-artifact@v4
        with:
          name: test-results
          path: TestResults
```

Замечания:

- Для SDK 9 и старше замени `dotnet package list` на `dotnet list package`.
- Если `global.json` нет, задавай версию через `dotnet-version` (например, `10.0.x`) или добавь `global.json` в репозиторий.
- В `actions/setup-dotnet@v4` есть встроенная настройка кэша (`cache: true` и `cache-dependency-path`), но явный `actions/cache@v4` проще контролировать.
- Для библиотек полезна матрица версий:

```yaml
    strategy:
      fail-fast: false
      matrix:
        dotnet: ["8.0.x", "10.0.x"]
    steps:
      - uses: actions/checkout@v4
      - uses: actions/setup-dotnet@v4
        with:
          dotnet-version: ${{ matrix.dotnet }}
```

- Для настольных приложений Windows задавай `runs-on: windows-latest` и публикуй артефакт:

```yaml
      - name: Publish
        run: dotnet publish src/MyApp.Desktop/MyApp.Desktop.csproj -c Release -r win-x64 --self-contained true -o publish
      - uses: actions/upload-artifact@v4
        with:
          name: desktop-win-x64
          path: publish
```

- Для тестов с Testcontainers на `ubuntu-latest` Docker обычно доступен; на других раннерах проверь его наличие.
- Аудит зависимостей можно вынести в отдельный ночной запуск по расписанию (`schedule`), так как база уязвимостей обновляется часто.

## GitLab CI

```yaml
image: mcr.microsoft.com/dotnet/sdk:10.0

variables:
  NUGET_PACKAGES: "$CI_PROJECT_DIR/.nuget/packages"

cache:
  key:
    files:
      - global.json
      - Directory.Packages.props
  paths:
    - .nuget/packages

build-and-test:
  script:
    - dotnet restore --locked-mode
    - dotnet build -c Release --no-restore -p:TreatWarningsAsErrors=true
    - dotnet test -c Release --no-build --logger trx --results-directory TestResults
    - dotnet format --verify-no-changes --no-restore
    - dotnet package list --vulnerable --include-transitive
  artifacts:
    when: always
    paths:
      - TestResults
```

Замечания:

- Версию образа `mcr.microsoft.com/dotnet/sdk` согласуй с `global.json`; не используй `latest`.
- Для отчётов JUnit в GitLab подключи пакет `JunitXml.TestLogger` и используй `--logger "junit;LogFilePath=TestResults/test-results.xml"`; иначе публикуй `TestResults` как артефакт.
- Для Windows-задач используй отдельный runner с тегом Windows и образом с установленным SDK.
- Если в проекте несколько решений или фильтров `.slnf`, передавай нужный файл явно.

## Кэширование и восстановление

- Каталог глобального кэша NuGet можно узнать через `dotnet nuget locals all --list`; обычно это `~/.nuget/packages` (на Windows `%USERPROFILE%\.nuget\packages`).
- Переменная окружения `NUGET_PACKAGES` задаёт альтернативный каталог; используй её для кэширования в пределах рабочей области CI.
- Ключ кэша строй по `global.json`, `Directory.Packages.props` и `packages.lock.json`; не кэшируй `bin/` и `obj/` между разными коммитами.
- Восстанавливай зависимости в режиме `--locked-mode`, чтобы CI не менял граф пакетов.
- Для публикации используй `--no-restore` и `--no-build` только после соответствующего шага сборки.

## Проверки перед слиянием

Минимальный набор для .NET-проекта:

- [ ] Сборка в `Release` с предупреждениями как ошибками.
- [ ] Форматирование и стиль (`dotnet format --verify-no-changes`).
- [ ] Модульные тесты и, при наличии Docker, интеграционные тесты.
- [ ] Покрытие с согласованным порогом (если задан).
- [ ] Аудит уязвимостей NuGet (`dotnet package list --vulnerable --include-transitive` или `NuGetAudit` при restore).
- [ ] Проверка, что `packages.lock.json` не изменился неожиданно.
- [ ] Публикация настольного приложения (если применимо) и запуск smoke-проверки.
- [ ] В логах CI и артефактах нет секретов.
