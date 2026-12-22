# Анализаторы, стиль и форматирование

Руководство описывает встроенные анализаторы .NET, настройку предупреждений, `.editorconfig`, `dotnet format` и дополнительные анализаторы.

## Шаг 1. Инвентаризация существующих настроек

Прежде чем включать новые правила, проверь, что уже настроено:

- `.editorconfig` в корне и подкаталогах;
- `Directory.Build.props` — `AnalysisLevel`, `AnalysisMode`, `TreatWarningsAsErrors`, `NoWarn`;
- пакеты анализаторов в `Directory.Packages.props` и проектах (`StyleCop.Analyzers`, `Roslynator.Analyzers`, `SonarAnalyzer.CSharp`, `Meziantou.Analyzer`);
- предупреждения текущей сборки: `dotnet build -c Release`;
- команды форматирования в CI и скриптах проекта.

Если конфигурация уже есть, адаптируй её, а не перезаписывай с нуля.

## Шаг 2. Встроенные анализаторы SDK

Для проектов на .NET 5+ анализаторы качества кода включены по умолчанию. Основные свойства:

```xml
<PropertyGroup>
  <EnableNETAnalyzers>true</EnableNETAnalyzers>
  <AnalysisLevel>latest</AnalysisLevel>
  <AnalysisMode>Recommended</AnalysisMode>
  <EnforceCodeStyleInBuild>true</EnforceCodeStyleInBuild>
  <TreatWarningsAsErrors>true</TreatWarningsAsErrors>
</PropertyGroup>
```

- `AnalysisLevel` задаёт набор правил и их поведение по умолчанию: `latest`, конкретная версия (`10.0`) или составное значение с режимом. Если нужно зафиксировать правила на версии SDK, укажи её явно.
- `AnalysisMode` управляет объёмом правил: `Default`, `Minimum`, `Recommended`, `All`. Не включай `All` на существующем коде без поэтапной стратегии — сначала исправь критичные категории.
- `TreatWarningsAsErrors=true` превращает все предупреждения (компилятор, анализаторы, NuGet) в ошибки. Если это ломает сборку из-за внешних предупреждений, используй `WarningsNotAsErrors` точечно, а не отключай правило.
- `CodeAnalysisTreatWarningsAsErrors=false` исключает предупреждения анализаторов из `-warnaserror`, если это нужно политикой проекта.
- `EnforceCodeStyleInBuild=true` включает правила стиля (IDExxxx) в сборку; без него они работают только в IDE.
- `NoWarn` применяй только с обоснованием и ссылкой на задачу; не подавляй правило глобально без причины.

## Шаг 3. `.editorconfig`

Правила стиля и серьёзность диагностик задаются в `.editorconfig`:

```ini
root = true

[*.cs]
indent_style = space
indent_size = 4
end_of_line = lf
charset = utf-8
insert_final_newline = true

dotnet_diagnostic.CA1822.severity = error
dotnet_diagnostic.CA2007.severity = none

dotnet_style_qualification_for_field = false:suggestion
csharp_style_var_for_built_in_types = true:suggestion
csharp_style_namespace_declarations = file_scoped:warning
```

Правила:

- Указывай серьёзность через `dotnet_diagnostic.<ID>.severity`; для стиля — `dotnet_style_*` и `csharp_style_*`.
- Не отключай правило, не понимая, что оно проверяет; прочитай описание CAxxxx/IDExxxx в [документации по правилам](https://learn.microsoft.com/dotnet/fundamentals/code-analysis/quality-rules/).
- Держи форматирование (отступы, переводы строк, кодировку) в `.editorconfig` и не спорь с ним в коде.
- Для сгенерированных файлов (`*.Designer.cs`, `*.g.cs`, миграции) можно ослабить правила через отдельную секцию `[**/*.Designer.cs]`, но не исключай их из проверки без причины.

## Шаг 4. `dotnet format`

`dotnet format` применяет стиль и исправления анализаторов по `.editorconfig`:

```bash
dotnet format --verify-no-changes --no-restore
dotnet format style --verify-no-changes
dotnet format analyzers --verify-no-changes
dotnet format whitespace
```

Правила:

- В CI используй только `--verify-no-changes`: команда завершается с ненулевым кодом, если нужны изменения.
- Локально для исправления применяй `dotnet format` без `--verify-no-changes`, но проверяй дифф: автоматические исправления могут менять смысл кода.
- Ограничивай область через `--include`/`--exclude`; фильтруй диагностики через `--diagnostics` и `--severity`.
- Помни, что `dotnet format` может восстанавливать пакеты, собирать проект и запускать анализаторы. Запускай его только на доверенном коде.
- В `--severity` допустимы `info`, `warn`, `error`; по умолчанию исправляются предупреждения.

## Шаг 5. Дополнительные анализаторы

Сторонние анализаторы подключай только при необходимости и осознанно настраивай:

- **StyleCop.Analyzers** — правила оформления (SAxxxx); конфигурация в `stylecop.json` и `.editorconfig`. Не включай все правила сразу: выбери согласованный набор.
- **Roslynator.Analyzers** — дополнительные правила качества и рефакторинга (RCSxxxx).
- **SonarAnalyzer.CSharp** — правила безопасности и качества (Sxxxx); проверяй производительность анализа на больших решениях.
- **Meziantou.Analyzer** — дополнительные проверки API и производительности (MAxxxx).

Правила подключения:

- Анализаторы, которые нужны всем проектам, подключай через `GlobalPackageReference` в `Directory.Packages.props`.
- Для проектов с анализаторами задавай `PrivateAssets="all"`, чтобы они не текли в публикуемые пакеты.
- Настраивай серьёзность конкретных правил в `.editorconfig`, а не отключай пакет целиком.
- Следи за временем сборки: десятки анализаторов на большом решении могут замедлить CI.

## Шаг 6. Проверки перед слиянием

- Сборка в `Release` с `TreatWarningsAsErrors=true` проходит без предупреждений.
- `dotnet format --verify-no-changes` возвращает нулевой код.
- Новые правила не отключены глобально; все подавления обоснованы.
- Анализаторы не конфликтуют между собой (например, StyleCop и встроенные правила стиля).

## Чек-лист перед сдачей

- [ ] Существующие `.editorconfig` и настройки анализаторов изучены и сохранены.
- [ ] `AnalysisLevel`/`AnalysisMode` и `TreatWarningsAsErrors` настроены в общем файле, а не размазаны по проектам.
- [ ] `dotnet build -c Release` и `dotnet format --verify-no-changes` проходят без ошибок.
- [ ] Подавления `NoWarn` и `dotnet_diagnostic.*.severity = none` имеют обоснование.
- [ ] Сторонние анализаторы подключены через `GlobalPackageReference` и не попадают в публикуемые пакеты.
