# Сборка и публикация

Руководство описывает команды сборки и публикации, свойства MSBuild, идентификаторы среды выполнения (RID), автономную публикацию, усечение кода (trimming), Native AOT и особенности публикации настольных приложений.

## Шаг 1. Проверь конфигурацию сборки

Перед сборкой определи SDK, конфигурацию и целевую платформу:

```bash
dotnet --info
dotnet build -c Release
```

Проверь:

- `TargetFramework`/`TargetFrameworks` и `RuntimeIdentifier`/`RuntimeIdentifiers` в проектах;
- `Directory.Build.props` — общие свойства, анализаторы, `TreatWarningsAsErrors`;
- `global.json` — версию SDK;
- `Dockerfile` и CI — там может быть закреплена другая версия SDK или RID;
- `Properties/PublishProfiles/*.pubxml` — профили публикации, если они есть.

Используй `-c Release` явно, даже если SDK по умолчанию выбирает `Release` для проектов на `net8.0` и новее.

## Шаг 2. Основные команды

```bash
dotnet restore
dotnet build -c Release --no-restore
dotnet test -c Release --no-build
dotnet pack -c Release
dotnet publish -c Release -r win-x64 --self-contained true
```

Правила:

- В CI разделяй `restore`, `build`, `test` и передавай `--no-restore`/`--no-build`, чтобы не восстанавливать и не собирать повторно.
- Не подавляй ошибки через `|| true`; ненулевой код выхода должен ломать сборку.
- Для диагностики MSBuild используй бинарный лог: `dotnet build -bl:build.binlog`, затем открой его в MSBuild Structured Log Viewer.
- Свойства передавай через `-p:Имя=Значение`; для нескольких свойств разделяй их `;` или повторяй `-p`.
- Для изолированного вывода используй `--artifacts-path <каталог>` (доступно в .NET 8+), но передавай этот параметр во все зависимые команды.

## Шаг 3. Идентификаторы среды выполнения и режим публикации

- RID задаёт ОС и архитектуру: `win-x64`, `win-arm64`, `linux-x64`, `linux-arm64`, `osx-x64`, `osx-arm64`. Полный список — в [каталоге RID](https://learn.microsoft.com/dotnet/core/rid-catalog).
- При использовании `-r` явно указывай режим: `--self-contained true` или `--no-self-contained`. Не полагайся на неявное поведение.
- **Framework-dependent** (зависимая от среды выполнения) — приложение требует установленного .NET Runtime на целевой машине; публикация меньше.
- **Self-contained** (автономная) — среда выполнения включается в публикацию; на целевой машине .NET не нужен, но размер больше.
- Для настольных приложений Windows выбирай RID под архитектуру пользователей (`win-x64`, при необходимости `win-arm64`) и явно фиксируй режим публикации.
- `PublishSingleFile=true` упаковывает приложение в один исполняемый файл и включает автономную публикацию; указывай свойство в проекте, а не только в командной строке.
- `PublishReadyToRun=true` компилирует сборки заранее (R2R) для ускорения запуска; проверяй размер и совместимость, включай осознанно. Для предупреждений о зависимостях используй `PublishReadyToRunShowWarnings=true`.

## Шаг 4. Усечение кода (trimming)

- `PublishTrimmed=true` удаляет неиспользуемый код из автономной публикации. Усечение поддерживается только для self-contained приложений.
- Усечение может сломать приложение из-за рефлексии: сериализаторы на рефлексии, динамическая загрузка сборок, `System.Reflection.Emit`, встроенный COM, C++/CLI.
- Включай `PublishTrimmed` в файле проекта, чтобы анализатор предупреждал уже на этапе `dotnet build`.
- Для библиотек задавай `IsTrimmable=true` и `EnableTrimAnalyzer=true`; проверяй предупреждения IL2xxx и исправляй их, а не подавляй.
- Для `System.Text.Json` используй генератор исходного кода (`JsonSerializerContext` с `[JsonSerializable]`) и при необходимости отключай рефлексию:

```xml
<PropertyGroup>
  <JsonSerializerIsReflectionEnabledByDefault>false</JsonSerializerIsReflectionEnabledByDefault>
</PropertyGroup>
```

- Усечение WPF и WinForms в SDK отключено: эти платформы используют рефлексию и встроенный COM, поэтому `PublishTrimmed` для них не применяй.
- После публикации обязательно запусти усечённое приложение и проверь основные сценарии на целевой ОС.

## Шаг 5. Native AOT

- `PublishAot=true` компилирует приложение в нативный код во время публикации. Требуется RID и автономная публикация:

```bash
dotnet publish -r linux-x64 -c Release
```

- AOT даёт быстрый запуск и меньший объём памяти, но имеет ограничения: нет динамической загрузки сборок и `Reflection.Emit`, нет C++/CLI, на Windows нет встроенного COM, требуется усечение, `System.Linq.Expressions` работают в интерпретируемом режиме.
- Для библиотек задавай `IsAotCompatible=true` (включает анализаторы усечения, single-file и AOT); при необходимости включай `VerifyReferenceAotCompatibility=true`, чтобы проверять зависимости (предупреждение IL3058).
- Нативный бинарник привязан к платформе и архитектуре; собирай его под каждый целевой RID.
- Отладочные символы по умолчанию выносятся в отдельный файл (`.dbg`, `.pdb`, `.dSYM`); на Unix при необходимости встраивания задай `StripSymbols=false`.
- Native AOT не применяй к WPF и WinForms; актуальный статус поддержки проверяй в [документации по Native AOT](https://learn.microsoft.com/dotnet/core/deploying/native-aot/).

## Шаг 6. Single-file и особые свойства публикации

- `EnableCompressionInSingleFile=true` уменьшает размер файла, но увеличивает время запуска и потребление памяти; проверяй замером.
- `IncludeNativeLibrariesForSelfExtract=true` встраивает нативные библиотеки для извлечения при запуске.
- `DebugType=embedded` встраивает PDB в сборку, если символы нужны внутри единого файла.
- В single-file приложении не используй `Assembly.Location` и `Assembly.CodeBase`: они возвращают пустую строку или бросают исключение. Для путей используй `AppContext.BaseDirectory` и `Environment.ProcessPath`.
- Если приложение извлекает файлы при запуске, каталог извлечения задаётся переменной окружения `DOTNET_BUNDLE_EXTRACT_BASE_DIR`; не используй для него общедоступные `/tmp` и `/var/tmp`.
- Для публикации настольных приложений под Windows с Linux/ macOS задай `<EnableWindowsTargeting>true</EnableWindowsTargeting>`, иначе сборка Windows-целей упадёт.

## Шаг 7. Свойства версии и воспроизводимость

- Версию задавай через `<Version>`/`<VersionPrefix>`/`<VersionSuffix>`; для сборок используй `AssemblyVersion`, `FileVersion`, `InformationalVersion`.
- В CI включай `<ContinuousIntegrationBuild>true</ContinuousIntegrationBuild>` и сохраняй `Deterministic=true` (значение по умолчанию), чтобы сборка была воспроизводимой.
- Для отладочных символов выбирай `portable` (по умолчанию) или `embedded`; не публикуй полные PDB в продакшен без необходимости.
- Публикация через профиль: `dotnet publish -p:PublishProfile=<имя>`. Помни, что часть свойств `.pubxml` действует только в Visual Studio и игнорируется CLI.
- Для библиотек публикуй пакет через `dotnet pack` и проверяй его содержимое перед `dotnet nuget push`.

## Шаг 8. Публикация настольных приложений

- Для WinForms и WPF используй TFM `netX.0-windows` и свойства `UseWindowsForms`/`UseWPF`; подробности — в [WinForms](winforms.md) и [WPF](wpf.md).
- Не включай усечение и Native AOT для этих платформ; для уменьшения размера используй R2R, single-file и компрессию, если это допустимо.
- Самостоятельно проверяй запуск опубликованного приложения на чистой машине без установленного SDK.
- Подпись кода, установщик (MSIX, WiX, Inno Setup) и автообновление настраиваются отдельными инструментами и не входят в `dotnet publish`; не выдумывай свойства SDK для этих задач.

## Чек-лист перед сдачей

- [ ] Сборка выполнена в конфигурации `Release` с тем же SDK, что в `global.json` и CI.
- [ ] При использовании `-r` явно задан `--self-contained` или `--no-self-contained`.
- [ ] Усечение и Native AOT применены только там, где они поддерживаются; предупреждения анализаторов исправлены.
- [ ] Опубликованное приложение проверено на целевой ОС и архитектуре, включая сценарии с файлами и настройками.
- [ ] Версия и символы настроены; в публикации нет секретов и лишних файлов.
- [ ] Для Windows-целей на не-Windows раннере задан `EnableWindowsTargeting=true`.
