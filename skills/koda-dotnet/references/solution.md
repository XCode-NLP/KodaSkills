# Структура решения и MSBuild

Руководство описывает устройство решения .NET: файлы решения, проекты, общие свойства MSBuild и центральное управление версиями пакетов.

## Шаг 1. Инвентаризация решения

Прежде чем менять структуру, проверь, что уже есть в репозитории:

```bash
dotnet --info
dotnet sln list
```

Проверь:

- файлы решения и фильтры: `*.sln`, `*.slnx`, `*.slnf`;
- файлы проектов `*.csproj` (SDK-стиль, `TargetFramework`, `OutputType`, `LangVersion`);
- `Directory.Build.props` и `Directory.Build.targets` в корне и подкаталогах;
- `Directory.Packages.props` с центральным управлением версиями;
- `global.json` (версия SDK и `rollForward`);
- `nuget.config` и настройки источников;
- `.editorconfig`, `dotnet-tools.json` (локальные инструменты);
- `.gitignore` — каталоги `bin/` и `obj/` не должны попадать в Git.

Если структура уже устоялась, не перестраивай её без задачи: добавляй проекты и настройки в существующую схему.

## Шаг 2. Решение: `.sln`, `.slnx` и фильтры

- Начиная с .NET 10 команда `dotnet new sln` создаёт файл `.slnx` (в .NET 9 и старше — `.sln`).
- Перевести существующий `.sln` в `.slnx` можно командой:

```bash
dotnet sln migrate
```

- Добавляй проекты в решение через CLI, чтобы не править файл вручную:

```bash
dotnet sln add src/App/App.csproj --solution-folder src
dotnet sln add tests/App.Tests/App.Tests.csproj --include-references
```

- Для больших решений полезны фильтры `.slnf`, которые собирают подмножество проектов (в .NET 11 создаются через `dotnet new slnf --name MyApp.slnf`).
- Согласуй имена файлов решения и проектов; не дублируй один проект в нескольких решениях без причины.

## Шаг 3. Раскладка проектов

Типовая раскладка:

```text
.
├── MyApp.slnx
├── global.json
├── Directory.Build.props
├── Directory.Packages.props
├── nuget.config
├── .editorconfig
├── src/
│   ├── MyApp.Domain/
│   ├── MyApp.Infrastructure/
│   └── MyApp.Desktop/
└── tests/
    ├── MyApp.Domain.Tests/
    └── MyApp.IntegrationTests/
```

Правила:

- разделяй доменную логику, инфраструктуру и точку входа; настольные приложения (`WinForms`/`WPF`) не должны содержать бизнес-логику в формах и окнах;
- тестовые проекты держи в `tests/`, чтобы их можно было исключать из публикации;
- не создавай проект ради одного класса без причины; следи за направлением ссылок (домен не зависит от инфраструктуры);
- ссылки между проектами оформляй через `<ProjectReference Include="..." />`, а не через копирование файлов.

## Шаг 4. SDK-стиль проекта

Современный проект использует SDK-стиль и минимальный набор свойств:

```xml
<Project Sdk="Microsoft.NET.Sdk">
  <PropertyGroup>
    <OutputType>Exe</OutputType>
    <TargetFramework>net10.0</TargetFramework>
    <Nullable>enable</Nullable>
    <ImplicitUsings>enable</ImplicitUsings>
  </PropertyGroup>

  <ItemGroup>
    <ProjectReference Include="..\MyApp.Domain\MyApp.Domain.csproj" />
  </ItemGroup>
</Project>
```

- Для библиотек задавай `TargetFrameworks` (множественное число), если нужна поддержка нескольких платформ; для приложений обычно достаточно одного `TargetFramework`.
- Для настольных приложений Windows используй TFM вида `netX.0-windows` и свойства `UseWindowsForms`/`UseWPF` (подробности в [WinForms](winforms.md) и [WPF](wpf.md)).
- Не храни версии пакетов в каждом `.csproj`, если в репозитории включено центральное управление версиями.
- Не отключай `Nullable` и не подавляй предупреждения в проекте целиком без причины.

## Шаг 5. `Directory.Build.props` и `Directory.Build.targets`

`Directory.Build.props` автоматически подключается MSBuild из ближайшего каталога вверх по дереву. В нём задают общие свойства для всех проектов:

```xml
<Project>
  <PropertyGroup>
    <Nullable>enable</Nullable>
    <ImplicitUsings>enable</ImplicitUsings>
    <LangVersion>latest</LangVersion>
    <TreatWarningsAsErrors>true</TreatWarningsAsErrors>
    <AnalysisLevel>latest</AnalysisLevel>
    <AnalysisMode>Recommended</AnalysisMode>
    <Deterministic>true</Deterministic>
    <ContinuousIntegrationBuild Condition="'$(CI)' == 'true'">true</ContinuousIntegrationBuild>
  </PropertyGroup>
</Project>
```

Правила:

- Не задавай в общем файле `TargetFramework` для всех проектов, если у них разные платформы: переопределяй его в конкретных проектах.
- `Directory.Build.targets` подключается после проектов и подходит для общих целей MSBuild, но не для обычных свойств.
- Если в репозитории несколько файлов `Directory.Build.props`, MSBuild подключает только ближайший; родительский подключай явно через `<Import>`.
- Не помещай в `Directory.Build.props` задачи `Exec` и произвольный код без необходимости: это исполняемый код при каждой сборке, особенно опасный в чужих pull request.
- Для воспроизводимой сборки в CI включай `ContinuousIntegrationBuild=true` (например, по переменной окружения `CI`).

## Шаг 6. Центральное управление версиями пакетов

Центральное управление версиями (Central Package Management) включает файл `Directory.Packages.props` в корне:

```xml
<Project>
  <PropertyGroup>
    <ManagePackageVersionsCentrally>true</ManagePackageVersionsCentrally>
    <CentralPackageTransitivePinningEnabled>true</CentralPackageTransitivePinningEnabled>
  </PropertyGroup>

  <ItemGroup>
    <!-- версии подставь из проекта или с nuget.org -->
    <PackageVersion Include="Microsoft.Extensions.Logging" Version="x.y.z" />
    <PackageVersion Include="xunit" Version="x.y.z" />

    <GlobalPackageReference Include="StyleCop.Analyzers" Version="x.y.z" />
  </ItemGroup>
</Project>
```

Файл можно создать командой `dotnet new packagesprops`.

Правила:

- В проектах указывай `<PackageReference Include="..." />` без атрибута `Version` — версия берётся из `PackageVersion`.
- `GlobalPackageReference` подключает пакет ко всем проектам (анализаторы, средства сборки) и автоматически задаёт `PrivateAssets="All"` и `IncludeAssets` для инструментов.
- `CentralPackageTransitivePinningEnabled=true` позволяет переопределять транзитивные зависимости через `PackageVersion`, но запрещает понижение версии (ошибка NU1109).
- Для точечного исключения используй `VersionOverride` на `PackageReference`; при необходимости запрети его через `<CentralPackageVersionOverrideEnabled>false</CentralPackageVersionOverrideEnabled>`.
- Если версия зависит от TFM, задавай `PackageVersion` с условием `Condition="'$(TargetFramework)' == '...'"`.
- При нескольких источниках NuGet центральное управление выдаёт предупреждение NU1507: настрой привязку источников к пакетам (package source mapping) в `nuget.config`.

## Шаг 7. `global.json` и локальные инструменты

- Файл `global.json` фиксирует версию SDK и политику `rollForward`; создаётся командой `dotnet new globaljson --sdk-version <версия> --roll-forward latestFeature`.
- Если используется файл блокировки зависимостей, документация рекомендует `rollForward: disable`, чтобы версия SDK и граф пакетов не расходились.
- В .NET 10+ в `global.json` можно выбрать средство запуска тестов:

```json
{
  "sdk": {
    "version": "x.y.znn",
    "rollForward": "latestFeature"
  },
  "test": {
    "runner": "Microsoft.Testing.Platform"
  }
}
```

- Локальные инструменты (например, `dotnet-ef`) закрепляй в манифесте `.config/dotnet-tools.json` и восстанавливай через `dotnet tool restore`; не полагайся на глобально установленные инструменты в CI.
- Не указывай в `global.json` версию, которой нет в CI; сверь её с матрицей сборки и образом контейнера.

## Чек-лист перед сдачей

- [ ] Проект добавлен в решение через `dotnet sln`; структура каталогов не нарушает существующую раскладку.
- [ ] Общие свойства вынесены в `Directory.Build.props`; `TargetFramework` задан там, где он действительно различается.
- [ ] Версии пакетов управляются централизованно через `Directory.Packages.props`, если это принято в репозитории.
- [ ] `global.json` соответствует SDK в CI; локальные инструменты закреплены в манифесте.
- [ ] `bin/` и `obj/` исключены из Git; в общих MSBuild-файлах нет необоснованных `Exec`-задач.
- [ ] Сборка проходит с тем же SDK и конфигурацией, что и в CI.
