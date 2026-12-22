# Доступ к данным

Руководство описывает работу с базами данных из .NET: ADO.NET, Dapper, Entity Framework Core, пулы соединений, транзакции, миграции и защиту от SQL-инъекций.

## Шаг 1. Инвентаризация

Проверь:

- провайдер базы данных и пакет (`Microsoft.Data.SqlClient`, `Npgsql`, `MySqlConnector`, `Microsoft.Data.Sqlite`, `Oracle.ManagedDataAccess.Core`);
- используемый слой доступа: ADO.NET, Dapper, EF Core или смесь;
- строки подключения и способ хранения секретов (переменные окружения, хранилище секретов, менеджер учётных данных);
- настройки пула соединений и таймаутов;
- миграции: `Migrations/`, `dotnet ef`, SQL-скрипты, отдельный проект миграций;
- версии пакетов и совместимость с `TargetFramework`.

Для нового кода выбирай `Microsoft.Data.SqlClient`, а не устаревший `System.Data.SqlClient`; для PostgreSQL — `Npgsql`, для MySQL — `MySqlConnector`.

## Шаг 2. ADO.NET

- Открывай соединение непосредственно перед операцией и закрывай как можно раньше: `await using var connection = new SqlConnection(connectionString);`
- Используй только параметризованные команды; значения передавай через параметры, а не через конкатенацию строк.
- Передавай `CancellationToken` во все асинхронные методы (`OpenAsync`, `ExecuteReaderAsync`, `ExecuteScalarAsync`, `ExecuteNonQueryAsync`).
- Задавай `CommandTimeout` осознанно; для длительных операций предусматривай отмену.
- Читай результат через `DbDataReader` с проверкой `IsDBNull` и доступом по имени/индексу; не загружай лишние строки в память.
- Транзакции оформляй через `BeginTransactionAsync` и обязательно завершай `CommitAsync`/`RollbackAsync` в `try`/`catch`.
- Не храни `DbConnection`, `DbCommand` и `DbDataReader` в долгоживущих объектах и не используй их из нескольких потоков одновременно.

```csharp
await using var connection = new SqlConnection(connectionString);
await connection.OpenAsync(cancellationToken).ConfigureAwait(false);

await using var command = connection.CreateCommand();
command.CommandText = "SELECT Id, Status FROM Orders WHERE Id = @Id";
command.Parameters.Add(new SqlParameter("@Id", SqlDbType.UniqueIdentifier) { Value = orderId });

await using var reader = await command.ExecuteReaderAsync(cancellationToken).ConfigureAwait(false);
if (await reader.ReadAsync(cancellationToken).ConfigureAwait(false))
{
    var id = reader.GetGuid(0);
    var status = reader.GetString(1);
}
```

## Шаг 3. Пулы соединений

- В `Microsoft.Data.SqlClient` и `Npgsql` пул соединений включён по умолчанию; не отключай его без причины.
- Управляй параметрами пула в строке подключения: `Pooling=true`, `Min Pool Size`, `Max Pool Size`, `Connection Lifetime` (названия зависят от провайдера).
- Не открывай соединение на всё время жизни приложения или окна; открывай на время операции.
- Не увеличивай `Max Pool Size` вслепую: сначала найди причину исчерпания пула (долгие транзакции, утечки соединений).
- Не используй `ClearPool`/`ClearAllPools` в обычном коде: это дорогая операция, нужная только в особых случаях.
- В настольных приложениях не выполняй запросы в UI-потоке; используй асинхронные методы и `CancellationToken`.

## Шаг 4. Dapper

- Dapper подходит для явных SQL-запросов и лёгкого маппинга:

```csharp
var orders = await connection.QueryAsync<Order>(
    "SELECT Id, Total FROM Orders WHERE CustomerId = @CustomerId",
    new { CustomerId = customerId });
```

- Передавай параметры объектом или `DynamicParameters`; никогда не подставляй значения в SQL через `$"..."`.
- Для вызовов хранимых процедур указывай `commandType: CommandType.StoredProcedure`.
- Для больших выборок используй `buffered: false`, чтобы не загружать все строки в память.
- Имена таблиц, колонок и направление сортировки, приходящие снаружи, ограничивай белым списком.
- Не смешивай в одном методе Dapper и EF Core для одной операции без причины.

## Шаг 5. Entity Framework Core

- `DbContext` — короткоживущий объект. В настольных приложениях используй `IDbContextFactory<T>` и создавай контекст на операцию:

```csharp
await using var context = await _factory.CreateDbContextAsync(cancellationToken);
var orders = await context.Orders
    .AsNoTracking()
    .Where(order => order.CustomerId == customerId)
    .ToListAsync(cancellationToken);
```

- Для чтения без изменений применяй `AsNoTracking()`; для проекций — `Select` в DTO, чтобы не тянуть лишние колонки.
- Избегай N+1: используй `Include`/`ThenInclude` или явные проекции; при необходимости разделяй запросы через `AsSplitQuery()`.
- Для массовых обновлений и удалений используй `ExecuteUpdateAsync`/`ExecuteDeleteAsync`, если версия EF Core их поддерживает.
- Параметризуй сырой SQL: `FromSqlInterpolated($"SELECT * FROM Orders WHERE Id = {id}")` безопасен, а `FromSqlRaw` с конкатенацией — нет.
- Включай `EnableSensitiveDataLogging` только в разработке; в продакшене логирование параметров может раскрыть персональные данные.
- Настройки контекста и подключения задавай через `DbContextOptionsBuilder`; не создавай `DbContext` вручную с захардкоженной строкой подключения.

### Миграции EF Core

- Установи инструмент: `dotnet tool install --global dotnet-ef` или закрепи его в локальном манифесте `.config/dotnet-tools.json` и восстанавливай через `dotnet tool restore`.
- В проекте миграций или основном проекте подключи `Microsoft.EntityFrameworkCore.Design`.
- Создавай миграцию с осмысленным именем:

```bash
dotnet ef migrations add AddOrderStatus
dotnet ef database update
```

- Просматривай сгенерированные файлы миграции и SQL перед применением; правь миграцию вручную только осознанно.
- Не используй `EnsureCreated()` в продакшене: он не обновляет схему и конфликтует с миграциями.
- Для продакшена готовь пакет миграций (`dotnet ef migrations bundle`) или применяй миграции отдельным шагом развёртывания; не запускай миграции одновременно из нескольких экземпляров приложения.
- Для отката и проверки используй `dotnet ef migrations list` и план миграции; перед изменением схемы делай резервную копию.

## Шаг 6. Транзакции, согласованность и устойчивость

- Объединяй связанные изменения в одну транзакцию с нужным уровнем изоляции; не держи транзакцию открытой во время пользовательского ввода или сетевых вызовов.
- Обрабатывай транзиентные ошибки (обрыв соединения, взаимоблокировка) с повторной попыткой и экспоненциальной задержкой; для EF Core и SQL Server доступна `EnableRetryOnFailure`.
- Делай операции идемпотентными, если повтор возможен (например, по уникальному ключу или ключу идемпотентности).
- Используйте оптимистичную блокировку (`rowversion`/`xmin`, `[ConcurrencyCheck]`) для редактирования данных из настольных приложений.
- Не полагайся на порядок строк без `ORDER BY`; не используй `SELECT *` в продакшен-коде.

## Шаг 7. Безопасность работы с данными

- Все значения передавай только через параметры; идентификаторы — только из белого списка.
- Используй отдельного пользователя БД с минимальными правами; не давай приложению права владельца схемы.
- Шифруй подключение: для SQL Server задавай `Encrypt=True` и `TrustServerCertificate=False`, если сертификат валиден.
- Не логируй строки подключения, параметры запросов с персональными данными и содержимое таблиц.
- Ограничивай размер выборок (`TOP`/`LIMIT`), глубину вложенности и время выполнения запросов.
- Для настольных приложений не храни учётные данные БД в открытом виде: используй менеджер учётных данных Windows, DPAPI (`ProtectedData`) или токен, а не строку подключения с паролем в файле настроек.

## Чек-лист перед сдачей

- [ ] Все SQL-запросы параметризованы; идентификаторы приходят только из белого списка.
- [ ] Соединения открываются на время операции и освобождаются через `using`/`await using`; пул не отключён без причины.
- [ ] Асинхронные операции принимают `CancellationToken`; в UI-потоке нет синхронных запросов к БД.
- [ ] `DbContext` создаётся на операцию (в настольных приложениях — через `IDbContextFactory<T>`); чтения используют `AsNoTracking`.
- [ ] Миграции проверены, применяются отдельным шагом и не конфликтуют с `EnsureCreated`.
- [ ] Транзакции короткие, предусмотрены повторные попытки и оптимистичная блокировка.
- [ ] Секреты подключения не хранятся в репозитории и не попадают в логи.
