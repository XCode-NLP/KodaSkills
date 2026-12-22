---
name: koda-dotnet
description: "Используй при разработке, рефакторинге, сборке, тестировании, профилировании, проверке и аудите безопасности проектов на C# и .NET: WinForms, WPF, NuGet, MSBuild, анализаторы кода, CI."
license: MIT
metadata:
  author: koda
  version: "1.0.0"
  tags: [csharp, dotnet, winforms, wpf, безопасность]
---

# Разработка на C# и .NET

Сначала уточни задачу и ограничения проекта. Не полагайся на память: определи установленный SDK и целевую платформу:

```bash
dotnet --info
dotnet --list-sdks
dotnet --list-runtimes
```

Проверь `global.json` (`sdk.version`, `rollForward`, `test.runner`), файлы `*.csproj` и `Directory.Build.props` (`TargetFramework`, `LangVersion`, `Nullable`, `RuntimeIdentifier`), `Directory.Packages.props`, `nuget.config`, матрицу CI и образы в `Dockerfile`. Актуальные версии, сроки поддержки и уязвимости сверяй по [политике поддержки .NET](https://dotnet.microsoft.com/platform/support/policy/dotnet-core), [документации о выпусках](https://learn.microsoft.com/dotnet/core/releases-and-support), [NuGet](https://www.nuget.org/), [GitHub Security Advisories](https://github.com/advisories) и [NVD](https://nvd.nist.gov/). В навыке версии не зафиксированы. Загружай только материалы по задаче.

## Язык и идиомы

- [Современный C#](references/csharp.md): nullable reference types, records, сопоставление с образцом, `async/await` и `CancellationToken`, LINQ и его производительность, `Span<T>`/`Memory<T>`, интерполяция строк, primary constructors, коллекции, `IDisposable`/`IAsyncDisposable`, исключения.

## Решение, NuGet и сборка

- [Структура решения](references/solution.md): `.sln`/`.slnx`, проекты, `Directory.Build.props`, `Directory.Packages.props` с центральным управлением версиями.
- [NuGet](references/nuget.md): источники и `nuget.config`, файлы блокировки, аудит уязвимостей, обновление пакетов.
- [Сборка и публикация](references/build-publish.md): `dotnet build/test/publish`, свойства MSBuild, RID, self-contained, trimming и Native AOT.

## Качество, тесты и производительность

- [Анализаторы и форматирование](references/quality.md): `TreatWarningsAsErrors`, `AnalysisLevel`, `.editorconfig`, `dotnet format`, StyleCop и Roslynator.
- [Тестирование](references/testing.md): xUnit, NUnit, MSTest, FluentAssertions, моки, Testcontainers, покрытие.
- [Производительность](references/performance.md): BenchmarkDotNet, `dotnet-counters`, `dotnet-trace`, `dotnet-dump`, сборка мусора.

## Данные, логирование и настольные приложения

- [Доступ к данным](references/data-access.md): ADO.NET, Dapper, EF Core, пулы соединений, миграции, параметризованные запросы.
- [Логирование](references/logging.md): `Microsoft.Extensions.Logging`, структурированные логи, обработка необработанных исключений.
- [WinForms](references/winforms.md): поток UI, `Invoke`, привязка данных, жизненный цикл, DPI, упаковка.
- [WPF](references/wpf.md): MVVM, привязки, команды, шаблоны, ресурсы, потоки, `ObservableCollection`.

## Безопасность и CI

- [Аудит безопасности](references/security-audit.md): валидация ввода, инъекции, десериализация, криптография, секреты, TLS, OWASP, аудит зависимостей.
- [CI](references/ci.md): GitHub Actions и GitLab CI, матрица версий, кэширование NuGet.

ASP.NET Core здесь не расписывается: для веб-приложений подключай отдельный навык, а сюда обращайся за общими вопросами C#, .NET и сборки.

## Проверка результата

Запусти применимые проверки проекта: `dotnet build`, `dotnet test`, `dotnet format --verify-no-changes`, `dotnet package list --vulnerable --include-transitive` (для SDK 9 и старше — `dotnet list package --vulnerable --include-transitive`). В отчёте отделяй ошибки от рекомендаций, укажи изменённые файлы и проверки, которые выполнить не удалось.
