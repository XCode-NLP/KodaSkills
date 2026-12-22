# Логирование

Руководство описывает структурированное логирование через `Microsoft.Extensions.Logging`, настройку провайдеров и обработку необработанных исключений в приложениях .NET.

## Шаг 1. Инвентаризация

Проверь:

- используемую библиотеку логирования (`Microsoft.Extensions.Logging`, Serilog, NLog, log4net);
- настройки в `appsettings.json`, переменных окружения и коде запуска;
- уровни логирования и фильтры по категориям;
- куда пишутся логи (консоль, файл, Event Log, внешняя система);
- обработчики необработанных исключений в точке входа.

Не добавляй вторую библиотеку логирования, если в проекте уже есть рабочая; используй `ILogger<T>` как фасад.

## Шаг 2. Базовое подключение `Microsoft.Extensions.Logging`

- Используй абстракции `Microsoft.Extensions.Logging.Abstractions` в библиотеках и конкретные провайдеры только в точке входа.
- Внедряй `ILogger<T>` через конструктор; не создавай логгер вручную в каждом классе.
- В приложении настрой `LoggerFactory` или контейнер зависимостей (`ServiceCollection`):

```csharp
using Microsoft.Extensions.Logging;

using var loggerFactory = LoggerFactory.Create(builder =>
{
    builder
        .SetMinimumLevel(LogLevel.Information)
        .AddConsole();
});

var logger = loggerFactory.CreateLogger<Program>();
logger.LogInformation("Приложение запущено");
```

- Провайдеры: `AddConsole`, `AddDebug`, `AddEventSource`, `AddEventLog` (Windows). Для записи в файл используй проверенный провайдер (например, Serilog/NLog) или собственный обработчик, а не самодельную запись в файл без ротации.
- Уровни: `Trace`, `Debug`, `Information`, `Warning`, `Error`, `Critical`. Не логируй всё на `Information` в горячих путях.
- Для библиотек используй категорию типа (`ILogger<T>`), чтобы фильтры в приложении могли управлять выводом по пространствам имён.

## Шаг 3. Структурированные сообщения

- Используй шаблоны сообщений с именованными заполнителями:

```csharp
logger.LogInformation("Заказ {OrderId} создан для клиента {CustomerId}", orderId, customerId);
logger.LogWarning("Повторная попытка {Attempt} для заказа {OrderId}", attempt, orderId);
```

- Не используй интерполяцию строк `$"..."` для сообщений логов: значения теряют структуру и могут стать частью шаблона. Правило CA2254 предупреждает о нестатическом шаблоне.
- Не склеивай сообщения через `+`; передавай параметры в `Log*`-метод.
- Для высоконагруженных мест используй генератор `[LoggerMessage]`:

```csharp
public static partial class Log
{
    [LoggerMessage(EventId = 1001, Level = LogLevel.Information, Message = "Заказ {OrderId} создан")]
    public static partial void OrderCreated(ILogger logger, string orderId);
}
```

- Исключение передавай первым аргументом: `logger.LogError(ex, "Не удалось сохранить заказ {OrderId}", orderId);`.
- Используй области (`BeginScope`) для корреляции операций:

```csharp
using (logger.BeginScope("OrderId={OrderId}", orderId))
{
    logger.LogInformation("Начата обработка");
}
```

- Не логируй пароли, токены, номера карт, персональные данные и содержимое запросов целиком; маскируй или исключай чувствительные поля.

## Шаг 4. Конфигурация

- В приложении используй `Microsoft.Extensions.Configuration` (`appsettings.json`, переменные окружения, аргументы командной строки) и секцию `Logging`:

```json
{
  "Logging": {
    "LogLevel": {
      "Default": "Information",
      "Microsoft.Hosting.Lifetime": "Information",
      "MyApp.Infrastructure": "Warning"
    }
  }
}
```

- Не храни секреты в `appsettings.json`; используй переменные окружения или хранилище секретов.
- Разные уровни для разработки и продакшена задавай через `appsettings.Development.json` и переменные окружения, а не правкой кода.
- Не включай подробное логирование EF Core и HTTP-запросов с параметрами в продакшене.
- Если используете Serilog/NLog, настраивайте его через конфигурацию и не смешивайте с ручным форматированием сообщений.

## Шаг 5. Обработка необработанных исключений

- Настрой обработчики до запуска основного цикла приложения.
- **WinForms:**

```csharp
Application.SetUnhandledExceptionMode(UnhandledExceptionMode.CatchException);
Application.ThreadException += (_, e) =>
    logger.LogError(e.Exception, "Необработанное исключение UI-потока");
AppDomain.CurrentDomain.UnhandledException += (_, e) =>
    logger.LogCritical(e.ExceptionObject as Exception, "Необработанное исключение процесса");
TaskScheduler.UnobservedTaskException += (_, e) =>
{
    logger.LogError(e.Exception, "Необработанное исключение задачи");
    e.SetObserved();
};
```

- **WPF:**

```csharp
DispatcherUnhandledException += (_, e) =>
{
    logger.LogError(e.Exception, "Необработанное исключение UI-потока");
    e.Handled = true;
};
AppDomain.CurrentDomain.UnhandledException += (_, e) =>
    logger.LogCritical(e.ExceptionObject as Exception, "Необработанное исключение процесса");
TaskScheduler.UnobservedTaskException += (_, e) =>
{
    logger.LogError(e.Exception, "Необработанное исключение задачи");
    e.SetObserved();
};
```

- После логирования показывай пользователю понятное сообщение, не раскрывая внутренние детали и стек.
- Не подавляй исключения молча: либо логируй и восстанавливай работу, либо завершай приложение корректно.
- Для фоновых задач и таймеров всегда логируй ошибки внутри обработчика, иначе они потеряются.

## Шаг 6. Наблюдаемость и отчёты

- Добавляй идентификатор корреляции (например, `OrderId` или `OperationId`) в область логирования, чтобы связывать сообщения.
- Для метрик и трассировок при необходимости используй `System.Diagnostics.Metrics`, `Activity` и OpenTelemetry; не заменяй ими обычное логирование ошибок.
- Проверяй, что логи не растут бесконечно: настрой ротацию и срок хранения в провайдере.
- В тестах используй `NullLogger<T>` или тестовый провайдер, а не реальную запись в файл.

## Чек-лист перед сдачей

- [ ] В библиотеках используется `ILogger<T>`, провайдеры подключены только в точке входа.
- [ ] Сообщения структурированы, без интерполяции строк и склейки; в горячих путях используется `[LoggerMessage]`.
- [ ] Чувствительные данные не попадают в логи и сообщения об ошибках.
- [ ] Уровни логирования настроены через конфигурацию; в продакшене нет избыточного вывода.
- [ ] Обработчики необработанных исключений установлены для UI-потока, процесса и задач.
- [ ] Логи не содержат секретов, а файловые провайдеры имеют ротацию.
