# Производительность и диагностика

Руководство описывает замеры через BenchmarkDotNet, диагностические инструменты .NET, анализ сборки мусора и оптимизацию по результатам профилирования.

## Шаг 1. Правила работы

- Не оптимизируй без замера: сначала подтверди проблему профилем или бенчмарком, затем меняй код и сравнивай результаты.
- Замеряй в конфигурации `Release`, на той же архитектуре и с тем же SDK, что в продакшене.
- Отделяй микробенчмарки (BenchmarkDotNet) от профилирования реального приложения (`dotnet-counters`, `dotnet-trace`, `dotnet-dump`).
- Фиксируй исходные и итоговые цифры в отчёте: время, аллокации, потребление памяти, число исключений.

## Шаг 2. BenchmarkDotNet

- Пакет `BenchmarkDotNet` подключай в отдельный проект, а не в основной.
- Помечай методы атрибутом `[Benchmark]`, класс — `[MemoryDiagnoser]` для замера аллокаций; используй `[Params]` и `[GlobalSetup]` для подготовки данных.
- Запускай через `dotnet run -c Release` из проекта бенчмарков; не запускай в `Debug`.
- Используй `Consumer.Consume(result)`, чтобы JIT не выбросил вычисление как неиспользуемое.
- Сравнивай не менее двух вариантов и смотри на медиану и распределение, а не на единичный запуск.
- Сохраняй результаты в артефакты CI или в отдельный каталог; не делай бенчмарки частью каждого pull request, если они долгие.

```csharp
using BenchmarkDotNet.Attributes;

[MemoryDiagnoser]
public class StringJoinBenchmarks
{
    private readonly string[] _values = Enumerable.Range(0, 1000).Select(i => i.ToString()).ToArray();

    [Benchmark]
    public string StringJoin() => string.Join(',', _values);

    [Benchmark]
    public string StringBuilder()
    {
        var builder = new System.Text.StringBuilder();
        foreach (var value in _values)
        {
            builder.Append(value).Append(',');
        }
        return builder.ToString();
    }
}
```

## Шаг 3. `dotnet-counters`

- Установка: `dotnet tool install --global dotnet-counters`; в .NET 10+ доступен запуск без установки через `dnx dotnet-counters`.
- Мониторинг процесса:

```bash
dotnet-counters ps
dotnet-counters monitor -p <pid> --counters System.Runtime
dotnet-counters collect -p <pid> --format csv --output counters.csv
```

- Смотри на CPU, размер кучи, частоту и длительность пауз GC, скорость аллокаций, число исключений, длину очереди и число потоков пула.
- Инструмент требует запуска от того же пользователя, что и целевой процесс (или от root), и совпадения разрядности.

## Шаг 4. `dotnet-trace`

- Установка: `dotnet tool install --global dotnet-trace`.
- Сбор CPU-профиля:

```bash
dotnet-trace collect -p <pid> --profile cpu-sampling --output trace.nettrace
dotnet-trace report trace.nettrace topN -n 20
dotnet-trace convert --format speedscope trace.nettrace
```

- Профили: `cpu-sampling` для CPU, `gc-verbose` и `gc-collect` для сборки мусора, `database` для событий провайдеров.
- Для анализа используй Visual Studio, PerfView или Speedscope (формат, полученный через `convert`).
- Собирай трассу под нагрузкой, воспроизводящей проблему, и сохраняй её вместе с описанием сценария.

## Шаг 5. `dotnet-dump` и `dotnet-gcdump`

- Установка: `dotnet tool install --global dotnet-dump` и `dotnet tool install --global dotnet-gcdump`.
- Снять дамп процесса:

```bash
dotnet-dump collect -p <pid> --output dump.dmp
dotnet-dump analyze dump.dmp
```

- В интерактивном режиме SOS используй команды `clrstack`, `dumpheap -stat`, `gcroot <адрес>`, `dumpobj <адрес>`, `pe` для анализа потоков, объектов и корней.
- Для быстрого анализа кучи без полного дампа используй `dotnet-gcdump collect -p <pid>`.
- Дампы могут содержать секреты и персональные данные: храни их безопасно и не прикладывай к публичным задачам.
- Для взаимоблокировок и высокой загрузки CPU начни с `dotnet-counters`, затем снимай дамп или трассу.

## Шаг 6. Сборка мусора и аллокации

- Помни, что управляемая память освобождается сборщиком мусора; оптимизируй число и размер аллокаций, а не только объём кучи.
- Крупные объекты (от 85 000 байт) попадают в LOH и могут вызывать фрагментацию; переиспользуй буферы через `ArrayPool<T>`.
- Избегай частых аллокаций в горячих циклах: LINQ, замыкания, конкатенация строк, упаковка значимых типов, `params`-массивы.
- Используй `Span<T>`, `stackalloc` для небольших буферов, `StringBuilder`, `ValueTask` и `struct` там, где это подтверждено замером.
- Не вызывай `GC.Collect()` в продакшене: это останавливает приложение и обычно ухудшает ситуацию.
- На серверных сценариях оцени `ServerGarbageCollection=true`; для настольных приложений обычно оставляют режим рабочей станции.
- Ищи утечки памяти: статические события без отписки, долгоживущие подписки, незакрытые `IDisposable`, растущие кэши без ограничений, `ConditionalWeakTable` и `WeakReference` для слабых связей.
- Настройки GC и лимиты памяти задавай в `runtimeconfig.json` через свойства MSBuild (`ServerGarbageCollection`, `ConcurrentGarbageCollection`, `GCHeapHardLimit`), а не магическими переменными окружения.

## Шаг 7. Профилирование настольных приложений

- Для WinForms и WPF проверяй отзывчивость UI-потока: длительные операции выполняй в фоне и возвращай результат через `Invoke`/`Dispatcher`.
- Ищи блокировки UI-потока: синхронные вызовы ввода-вывода, `.Result`/`.Wait()`, тяжёлые обработчики событий, частые обновления привязок.
- В WPF следи за виртуализацией списков и числом обновлений `ObservableCollection<T>`; массовые изменения лучше делать одним пакетом.
- В WinForms избегай перерисовки всего списка при каждом изменении; используй `SuspendLayout`/`ResumeLayout` и пакетные обновления.

## Чек-лист перед сдачей

- [ ] Проблема подтверждена замером или профилем до изменения кода.
- [ ] Сравнение выполнено в `Release` на одинаковом окружении; результаты сохранены.
- [ ] Микробенчмарки вынесены в отдельный проект и не замедляют обычную сборку.
- [ ] Аллокации в горячих путях проверены; нет `GC.Collect()` и бесконечных кэшей.
- [ ] Для диагностики использованы подходящие инструменты (`dotnet-counters`, `dotnet-trace`, `dotnet-dump`), дампы не содержат утечек секретов.
- [ ] Изменения не ухудшили читаемость и покрыты тестами.
