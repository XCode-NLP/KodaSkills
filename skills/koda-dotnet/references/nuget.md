# Управление зависимостями через NuGet

Руководство описывает источники пакетов, воспроизводимость восстановления, файлы блокировки, аудит уязвимостей и обновление зависимостей.

## Шаг 1. Проверь окружение и источники

Перед операциями с пакетами проверь версию SDK, источники и кэш:

```bash
dotnet --info
dotnet nuget list source
dotnet nuget locals all --list
```

Проверь `nuget.config` в корне репозитория и в родительских каталогах, а также пользовательский конфигурационный файл. Убедись, что:

- все источники работают по HTTPS;
- нет лишних источников, зеркал и неизвестных лент;
- для приватных лент используются учётные данные из переменных окружения или credential provider, а не пароль в репозитории;
- в CI используются те же источники, что и локально.

## Шаг 2. Настрой `nuget.config` безопасно

Пример минимальной конфигурации с явным источником и привязкой пакетов:

```xml
<?xml version="1.0" encoding="utf-8"?>
<configuration>
  <packageSources>
    <clear />
    <add key="nuget.org" value="https://api.nuget.org/v3/index.json" />
  </packageSources>

  <packageSourceMapping>
    <packageSource key="nuget.org">
      <package pattern="*" />
    </packageSource>
  </packageSourceMapping>

  <auditSources>
    <clear />
    <add key="nuget.org" value="https://data.nuget.org/v3/index.json" />
  </auditSources>
</configuration>
```

Правила:

- `<clear />` убирает унаследованные источники из пользовательского профиля и машинных настроек; это делает восстановление предсказуемым.
- Привязка источников (package source mapping) обязательна, если источников несколько: она решает предупреждение NU1507 при центральном управлении версиями и снижает риск подмены пакета.
- `auditSources` позволяет получать данные об уязвимостях отдельно от источника загрузки пакетов; `https://data.nuget.org/v3/index.json` отдаёт только данные об уязвимостях.
- Не подключай непроверенные сторонние ленты и `vcs`-репозитории; не отключай проверку подписи пакетов, если политика требует её включения (`signatureValidationMode` и `trustedSigners`).
- Для добавления источника используй `dotnet nuget add source <url> --name <имя>`, а не ручное редактирование глобальных файлов.

## Шаг 3. Обеспечь воспроизводимость: файлы блокировки

- **Приложения:** коммить `packages.lock.json` в Git и восстанавливай в CI в режиме только чтения:

```bash
dotnet restore --locked-mode
```

- Включить файл блокировки для проекта или в `Directory.Build.props`:

```xml
<PropertyGroup>
  <RestorePackagesWithLockFile>true</RestorePackagesWithLockFile>
</PropertyGroup>
```

- Файл блокировки создаётся рядом с проектом (`packages.lock.json`). При изменении зависимостей его нужно обновить осознанно:

```bash
dotnet restore --force-evaluate
```

- В CI режим только чтения можно включить свойством `<RestoreLockedMode>true</RestoreLockedMode>` или параметром `--locked-mode`; при расхождении графа сборка должна падать, а не молча обновлять пакеты.
- Для библиотек файл блокировки обычно не коммитят, если политика репозитория не требует обратного; проверяй совместимость на нижней и верхней границах версий.
- При использовании файла блокировки зафиксируй SDK в `global.json` с `rollForward: disable` (см. [структуру решения](solution.md)).
- Не правь `packages.lock.json` вручную: обновляй его через `dotnet restore --force-evaluate` и проверяй дифф в pull request.

## Шаг 4. Аудит уязвимостей

Начиная с .NET 8, `dotnet restore` выполняет аудит пакетов (NuGet Audit). Проверь настройки в `Directory.Build.props` или проекте:

```xml
<PropertyGroup>
  <NuGetAudit>true</NuGetAudit>
  <NuGetAuditMode>all</NuGetAuditMode>
  <NuGetAuditLevel>moderate</NuGetAuditLevel>
  <WarningsAsErrors>$(WarningsAsErrors);NU1903;NU1904</WarningsAsErrors>
</PropertyGroup>
```

Правила:

- `NuGetAuditMode=all` проверяет и прямые, и транзитивные пакеты; для проектов на `net10.0` и новее это значение по умолчанию, для более старых — `direct`.
- `NuGetAuditLevel` задаёт минимальную серьёзность предупреждений (`low`, `moderate`, `high`, `critical`).
- Коды предупреждений: NU1900 (ошибка связи с источником), NU1901–NU1904 (уязвимости от low до critical), NU1905 (источник не отдаёт базу уязвимостей).
- `NuGetAuditSuppress` применяй только как крайнюю меру и с обоснованием: укажи URL бюллетеня и причину, почему уязвимость неприменима.
- Не отключай `NuGetAudit=false` в проекте без явного решения команды.
- Для проверки из командной строки используй:

```bash
dotnet package list --vulnerable --include-transitive
dotnet package list --vulnerable --include-transitive --format json
```

В .NET SDK 9 и старше команда называется `dotnet list package --vulnerable --include-transitive`; в .NET 10+ используется форма `dotnet package list`. Опция `--vulnerable` в .NET 9.0.300+ умеет брать данные из `auditSources`.

- Чтобы понять, откуда пришёл транзитивный пакет, используй `dotnet nuget why <проект> <пакет>`.
- В .NET 10+ доступна команда `dotnet package update --vulnerable` для обновления уязвимых пакетов до первой версии без известных уязвимостей; проверь дифф после её запуска.
- Если исправления нет: проверь условия эксплуатации в бюллетене, ищи замену или зафиксируй временную митигацию и заведи задачу.

## Шаг 5. Обновление пакетов

- Смотри доступные обновления:

```bash
dotnet package list --outdated
dotnet package list --outdated --include-prerelease
dotnet package list --outdated --highest-patch
dotnet package list --outdated --highest-minor
```

- Для SDK 9 и старше используй форму `dotnet list package --outdated`.
- Обновляй пакеты точечно, а не все сразу: так проще найти причину регрессии и откатить изменение.
- В .NET 10+ для обновления используй `dotnet package update <пакет>`; в .NET 9 и старше — `dotnet add package <пакет>`.
- Перед обновлением прочитай примечания к выпуску и раздел breaking changes; проверяй мажорные обновления отдельно от патчей.
- Для транзитивной уязвимости сначала обнови ближайший прямой пакет; если это невозможно — добавь исправленную версию прямым `PackageReference` или используй транзитивное закрепление через `PackageVersion`.
- После обновления прогони `dotnet restore --force-evaluate` (если используется lock-файл), сборку, тесты и аудит.

## Шаг 6. Метаданные `PackageReference`

- `PrivateAssets="all"` — пакет нужен только текущему проекту и не передаётся потребителям (анализаторы, тестовые библиотеки, генераторы).
- `IncludeAssets`/`ExcludeAssets` — точный контроль над тем, что берётся из пакета (`compile`, `runtime`, `contentFiles`, `build`, `analyzers`, `native`).
- `GeneratePathProperty="true"` — если путь к пакету нужен в MSBuild-целях.
- Условие `Condition="'$(TargetFramework)' == '...'"` — если пакет нужен только для одного TFM.
- Не используй плавающие версии (`1.2.*`) в приложениях: они ломают воспроизводимость.

## Шаг 7. Публикация собственных пакетов

- Для библиотек задавай `PackageId`, `Version`/`VersionPrefix`, `Authors`, `Description`, `PackageLicenseExpression` и при необходимости `GeneratePackageOnBuild`.
- Собирай пакет командой `dotnet pack -c Release`, проверяй содержимое через `dotnet nuget push` только после просмотра `.nupkg`.
- Публикуй в приватную ленту с явным источником: `dotnet nuget push <пакет> --source <лента> --api-key <из переменной окружения>`.
- Не публикуй пакеты с секретами, тестовыми файлами и отладочными символами, если они не нужны.

## Чек-лист перед сдачей

- [ ] `dotnet nuget list source` не содержит лишних источников; все источники используют HTTPS, при необходимости настроены `packageSourceMapping` и `auditSources`.
- [ ] `dotnet restore --locked-mode` проходит без ошибок; `packages.lock.json` закоммичен для приложений.
- [ ] `dotnet package list --vulnerable --include-transitive` (или `dotnet list package ...`) не выявляет уязвимостей выше допустимого уровня.
- [ ] `NuGetAudit` включён; подавления `NuGetAuditSuppress` имеют обоснование.
- [ ] Обновления пакетов проверены сборкой, тестами и диффом зависимостей.
- [ ] В проектах нет плавающих версий и версий, продублированных вне `Directory.Packages.props`.
