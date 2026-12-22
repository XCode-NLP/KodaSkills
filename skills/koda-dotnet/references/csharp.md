# Современный C#

Руководство задаёт практические правила написания, рефакторинга и проверки кода на C#. Идиомы ниже относятся к современному C# без привязки к конкретной версии: перед применением проверь, что выбранная конструкция доступна в версии языка проекта.

## Шаг 1. Определи версию языка и ограничения проекта

Прежде чем писать код, проверь SDK, целевой фреймворк и настройки компилятора:

```bash
dotnet --info
```

Проверь также:

- `global.json` — `sdk.version` и `rollForward`;
- `*.csproj` и `Directory.Build.props` — `TargetFramework`/`TargetFrameworks`, `LangVersion`, `Nullable`, `ImplicitUsings`;
- `Directory.Packages.props` — версии пакетов, если используется центральное управление версиями;
- матрицу CI и `Dockerfile` — там может быть закреплён другой SDK.

**Жёсткое правило:** используй только те возможности языка, которые поддерживает `LangVersion` проекта и установленный SDK. Если конструкция недоступна, выбери совместимый вариант. Не меняй `LangVersion` и `TargetFramework` без необходимости.

## Шаг 2. Обязательная база для новых файлов

- Включай `<Nullable>enable</Nullable>` и `<ImplicitUsings>enable</ImplicitUsings>` в новых проектах.
- Используй файловую область имён (`namespace Billing;`) и не смешивай её с блочной в одном файле.
- Указывай явные типы там, где это улучшает читаемость; `var` применяй, когда тип очевиден из правой части.
- Не подавляй предупреждения о null через `!` без обоснования: сначала проверь значение или используй `Try*`-метод.
- Для публичных входных параметров применяй `ArgumentNullException.ThrowIfNull`, `ArgumentException.ThrowIfNullOrWhiteSpace`, `ArgumentOutOfRangeException.ThrowIfNegative` и другие методы `ThrowIf*` (доступны в .NET 6+ / .NET 8+).
- Помечай обязательные свойства `required`, а неизменяемые — `init`; для чтения используй `IReadOnlyList<T>`/`IReadOnlyCollection<T>`.

## Шаг 3. Типы и современные конструкции

### Nullable reference types

- Различай `string` и `string?` в сигнатурах и явно описывай поведение при `null`.
- Используй `[NotNullWhen(true)]`, `[MaybeNull]`, `[MemberNotNull]` для методов вроде `TryGetValue`.
- Проверяй результат `Try*`-методов через `if (!dict.TryGetValue(key, out var value))`, а не через `value!`.

### Records и неизменяемость

- `record` и `record struct` подходят для значений-данных: результатов, DTO, ключей, событий.
- `readonly record struct` используй для небольших значений без изменяемых полей.
- Не применяй позиционные `record` для сущностей ORM с изменяемым состоянием и идентификатором — там обычно нужен обычный класс.
- `with` создаёт копию записи; помни, что вложенные ссылочные коллекции при этом не копируются.

### Primary constructors

- Primary constructors (C# 12) удобны для внедрения зависимостей и обёрток:

```csharp
public sealed class OrderService(IOrderRepository repository, ILogger<OrderService> logger)
{
    public async Task<Order?> FindAsync(string id, CancellationToken cancellationToken)
    {
        logger.LogDebug("Поиск заказа {OrderId}", id);
        return await repository.FindAsync(id, cancellationToken).ConfigureAwait(false);
    }
}
```

- Помни, что параметр primary constructor захватывается замыканием, если используется в методах. Не превращай его в публичное свойство случайно: для этого объяви свойство явно.

### Сопоставление с образцом

- Предпочитай `switch`-выражения вместо цепочек `if`/`else` и проверок `is` с приведениями.
- Используй свойства, отношения, логические операторы и списки в образцах:

```csharp
public static string Describe(Order order) => order switch
{
    { Items.Count: 0 } => "Пустой заказ",
    { Total: > 100_000 } => "Крупный заказ",
    { Status: OrderStatus.Cancelled } => "Отменён",
    _ => "Обычный заказ",
};
```

- Обрабатывай все варианты перечисления и завершай выражение веткой `_` с понятным исключением, если значение неожиданное.

### Коллекции и коллекционные выражения

- Коллекционные выражения (C# 12): `int[] values = [1, 2, 3];`, `[..first, ..second]`, `[]` для пустой коллекции.
- Для поиска по ключу используй `Dictionary<TKey, TValue>` и `TryGetValue`; для уникальности — `HashSet<T>`.
- Для неизменяемых снимков после заполнения подходят `ImmutableArray<T>`, `FrozenDictionary<TKey, TValue>` и `FrozenSet<T>` (.NET 8+).
- Для потокобезопасного доступа используй `ConcurrentDictionary<TKey, TValue>` и `ConcurrentQueue<T>`, а не ручную блокировку вокруг обычного словаря.
- Заранее задавай ёмкость (`new List<T>(capacity)`, `new Dictionary<K, V>(capacity)`), если размер известен.

## Шаг 4. async/await и `CancellationToken`

- Протаскивай `CancellationToken` через все асинхронные методы; делай его последним параметром со значением по умолчанию `default`, если это допустимо API.
- Проверяй отмену через `cancellationToken.ThrowIfCancellationRequested()` в длительных циклах и передавай токен во все вызовы ввода-вывода.
- Не используй `async void`, кроме обработчиков событий UI; в обработчике всегда перехватывай исключения.
- Не блокируй асинхронный код через `.Result`, `.Wait()` и `.GetAwaiter().GetResult()` в UI-потоке и в ASP.NET Core — это приводит к взаимоблокировке.
- В библиотеках и коде без привязки к контексту используй `ConfigureAwait(false)`. В обработчиках событий WinForms и WPF не ставь `ConfigureAwait(false)`, если после `await` нужно вернуться в UI-поток.
- Возвращай `Task` по умолчанию; `ValueTask` применяй только в горячих путях и когда результат обычно доступен синхронно.
- Для параллельных операций используй `Task.WhenAll`, `Parallel.ForEachAsync` и `Channel<T>`; для периодических задач — `PeriodicTimer`.
- Ограничивай параллелизм через `SemaphoreSlim` или `ParallelOptions.MaxDegreeOfParallelism`.
- Задачи «запустил и забыл» должны наблюдать исключения: сохраняй задачу, логируй ошибку или используй явный обработчик.
- Для таймаутов используй `Task.WaitAsync(TimeSpan, CancellationToken)` или связанный `CancellationTokenSource`.

```csharp
public async Task<IReadOnlyList<Order>> LoadAsync(
    IReadOnlyList<string> ids,
    CancellationToken cancellationToken)
{
    using var scope = CancellationTokenSource.CreateLinkedTokenSource(cancellationToken);
    scope.CancelAfter(TimeSpan.FromSeconds(30));

    var tasks = ids.Select(id => _repository.FindAsync(id, scope.Token));
    var orders = await Task.WhenAll(tasks).ConfigureAwait(false);
    return orders.Where(order => order is not null).ToList()!;
}
```

## Шаг 5. LINQ и его производительность

- Помни, что LINQ отложен: запрос выполняется при перечислении. Не перечисляй одну последовательность несколько раз — материализуй её один раз через `ToList()`/`ToArray()`.
- Не используй LINQ в горячих путях без замера: цикл по массиву или `Span<T>` часто быстрее и не создаёт аллокаций.
- Проверяй наличие свойства `Count` вместо вызова `Count()` (правило CA1829), а `Any()` — вместо `Count() > 0`.
- В публичных API возвращай `IReadOnlyList<T>`/`IReadOnlyCollection<T>`, если вызывающему нужен размер или многократное перечисление.
- Для больших выборок используй проекции (`Select`) и фильтруй как можно раньше; не загружай лишние поля из базы.
- `Enumerable.Cast<T>` и `OfType<T>` применяй осознанно: несовместимые типы дадут исключение или пустую последовательность (правило CA2021).

## Шаг 6. Память и строки

### Span и Memory

- `Span<T>` и `ReadOnlySpan<T>` — для синхронной работы с участками памяти без копирования: разбор строк, `stackalloc`, срезы массивов.
- `Span<T>` — `ref struct`: его нельзя хранить в полях класса, использовать в `async`-методах и коллекциях.
- `stackalloc` применяй только для небольших буферов и не внутри циклов (правило CA2014).
- Для асинхронных методов и полей используй `Memory<T>`/`ReadOnlyMemory<T>`.
- Для повторного использования буферов бери массивы через `ArrayPool<T>.Shared.Rent` и обязательно возвращай в `finally` через `Return`.

### Интерполяция строк

- `$"..."` использует текущую культуру. Для машинных форматов (JSON, логи, протоколы, имена файлов) передавай `CultureInfo.InvariantCulture` или используй `FormattableString.Invariant`.
- Не склеивай строки в цикле через `+=` — используй `StringBuilder` или `string.Create`.
- Сравнивай строки с явным `StringComparison.Ordinal`/`StringComparison.OrdinalIgnoreCase`; для словарей задавай `StringComparer.Ordinal` или `StringComparer.OrdinalIgnoreCase`.
- Не используй `string.ToLower()`/`ToUpper()` для сравнения без культуры — применяй `Equals(..., StringComparison.OrdinalIgnoreCase)`.

## Шаг 7. Ресурсы и исключения

### IDisposable и IAsyncDisposable

- Освобождай ресурсы через `using var` и `await using`; объявляй `using` как можно ближе к месту использования.
- В собственных классах с неуправляемыми ресурсами реализуй `IDisposable` (и при необходимости `IAsyncDisposable`) по шаблону `Dispose(bool)`, помечай класс `sealed`, вызывай `GC.SuppressFinalize(this)`.
- Финализатор добавляй только при наличии неуправляемых ресурсов; для дескрипторов используй `SafeHandle`.
- Не делай `Dispose` идемпотентным «на глаз»: предусмотри повторный вызов и потокобезопасность, если объект используется из нескольких потоков.

### Исключения

- Бросай конкретные типы исключений и сообщения с контекстом; не бросай `Exception` напрямую.
- Не перехватывай `Exception` молча: либо логируй с контекстом и возвращай контролируемый результат на границе приложения, либо пробрасывай дальше.
- Для повторного броска используй `throw;`, а не `throw ex;` (правило CA2200).
- Используй фильтры исключений (`catch (IOException ex) when (ex.HResult == ...)`), если это улучшает обработку.
- Не применяй исключения для управления обычным потоком выполнения; для ожидаемых ошибок используй `Try*`-методы или результат-тип.

## Пример: современный сервис

```csharp
using System.Net.Http.Json;
using Microsoft.Extensions.Logging;

namespace Billing;

public enum PaymentStatus
{
    Pending,
    Paid,
    Failed,
}

public sealed record PaymentResult(string Id, PaymentStatus Status, int AmountMinor)
{
    public string Label => Status switch
    {
        PaymentStatus.Pending => "Ожидает оплаты",
        PaymentStatus.Paid => "Оплачен",
        PaymentStatus.Failed => "Ошибка оплаты",
        _ => throw new ArgumentOutOfRangeException(nameof(Status)),
    };
}

public interface IPaymentGateway
{
    Task<PaymentResult> ChargeAsync(
        string orderId,
        int amountMinor,
        CancellationToken cancellationToken);
}

public sealed class GatewayClient(HttpClient http, ILogger<GatewayClient> logger) : IPaymentGateway
{
    public async Task<PaymentResult> ChargeAsync(
        string orderId,
        int amountMinor,
        CancellationToken cancellationToken)
    {
        ArgumentException.ThrowIfNullOrWhiteSpace(orderId);
        ArgumentOutOfRangeException.ThrowIfNegativeOrZero(amountMinor);

        using var response = await http.PostAsJsonAsync(
            "/payments",
            new { OrderId = orderId, AmountMinor = amountMinor },
            cancellationToken).ConfigureAwait(false);

        response.EnsureSuccessStatusCode();

        var result = await response.Content
            .ReadFromJsonAsync<PaymentResult>(cancellationToken)
            .ConfigureAwait(false);

        logger.LogInformation(
            "Оплата {OrderId} завершена со статусом {Status}",
            orderId,
            result?.Status);

        return result ?? throw new InvalidOperationException("Пустой ответ платёжного шлюза.");
    }
}
```

## Чек-лист перед сдачей

- [ ] Версия языка и `TargetFramework` проверены; использованные конструкции поддерживаются проектом.
- [ ] Включены nullable reference types; нет необоснованных `!` и подавлений предупреждений.
- [ ] Все асинхронные методы принимают и передают `CancellationToken`; нет `.Result`/`.Wait()` в UI-потоке.
- [ ] LINQ не используется в горячих путях без замера; последовательности не перечисляются повторно.
- [ ] Ресурсы освобождаются через `using`/`await using`; `Span<T>` не хранится в полях и не используется в `async`.
- [ ] Исключения конкретны, перехватываются осознанно и пробрасываются через `throw;`.
- [ ] Строковые сравнения и форматирование используют явную культуру и `StringComparison`.
