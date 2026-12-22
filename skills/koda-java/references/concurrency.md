# Конкурентность и HTTP-клиент

Руководство по `java.util.concurrent`, виртуальным потокам, structured concurrency, `ScopedValue` и `java.net.http.HttpClient`.

## База: `java.util.concurrent`

- Используй пулы потоков и `ExecutorService`, а не создание `new Thread()` на каждую задачу.
- Закрывай исполнители: `ExecutorService` реализует `AutoCloseable` (JDK 19+), используй try-with-resources или явный `shutdown()`/`awaitTermination()`.
- `Future.get(timeout, unit)` — всегда с таймаутом; отменяй задачи через `cancel(true)`.
- `CompletableFuture`: `thenApply`, `thenCompose`, `thenCombine`, `allOf`, `exceptionally`, `handle`, `orTimeout`, `completeOnTimeout`. Не игнорируй исключения — логируй или обрабатывай.
- Коллекции: `ConcurrentHashMap`, `CopyOnWriteArrayList` (для редкой записи), `ConcurrentLinkedQueue`, `ArrayBlockingQueue`, `LinkedBlockingQueue`.
- Синхронизация: `ReentrantLock`, `ReadWriteLock`, `StampedLock`, `Semaphore`, `CountDownLatch`, `CyclicBarrier`, `Phaser`; атомарные типы `AtomicInteger`, `AtomicReference`, `LongAdder`.
- Не используй `Collections.synchronizedMap` и ручные `synchronized` для горячих структур, если есть `ConcurrentHashMap`.
- `ThreadLocal` очищай в `finally`/`remove()` при работе с пулами потоков, иначе возможны утечки и «загрязнение» контекста между задачами.

## Виртуальные потоки

Виртуальные потоки финально доступны с JDK 21. Они дёшевы и хорошо подходят для блокирующего ввода-вывода (HTTP, JDBC, файлы), но не ускоряют CPU-нагрузку.

```java
try (var executor = Executors.newVirtualThreadPerTaskExecutor()) {
    List<Future<String>> futures = requests.stream()
        .map(request -> executor.submit(() -> callRemote(request)))
        .toList();

    for (Future<String> future : futures) {
        results.add(future.get(5, TimeUnit.SECONDS));
    }
}
```

- Создавай виртуальные потоки через `Thread.ofVirtual().name("worker-", 0).start(task)` или исполнитель на задачу; **не пулируй** виртуальные потоки — пул не нужен и вреден.
- Ограничивай параллелизм семафором или отдельным ограничителем, если внешний сервис не выдерживает много одновременных запросов.
- На JDK до 24 блокировка внутри `synchronized` может «пришпиливать» виртуальный поток к носителю (pinning); JEP 491 в JDK 24 устранил это. На старых JDK предпочитай `ReentrantLock` в блокирующих секциях.
- Не используй `ThreadLocal` с тяжёлыми объектами в виртуальных потоках; для контекста запроса смотри `ScopedValue`.
- Проверяй `Thread.currentThread().isVirtual()` только для диагностики, не для логики.

## Структурированная конкурентность (structured concurrency)

Structured concurrency (API предпросмотра, статус и сигнатуры менялись между JDK — сверяй с документацией установленной версии) объединяет связанные задачи в область, которая завершает или отменяет дочерние задачи при выходе из блока.

Типичный сценарий — два независимых вызова и объединение результатов:

- создай область `StructuredTaskScope.open(...)` с нужной политикой объединения;
- запусти дочерние задачи через `scope.fork(Callable)`;
- дождись завершения (`join()`/`joinUntil(...)`), проверь ошибки и получи результаты;
- при ошибке область отменяет оставшиеся задачи.

Не используй preview-API в продакшене без явного решения команды; проверь, требует ли сборка `--enable-preview`.

## ScopedValue

`ScopedValue` (финально в JDK 25) передаёт неизменяемый контекст вниз по стеку вызовов без явных параметров и без `ThreadLocal`:

```java
private static final ScopedValue<String> TENANT = ScopedValue.newInstance();

void handleRequest(String tenant, Runnable work) {
    ScopedValue.where(TENANT, tenant).run(work);
}

String currentTenant() {
    return TENANT.get();
}
```

- Значение доступно только внутри `run`/`call` и автоматически очищается при выходе.
- Проверяй привязку через `TENANT.isBound()` перед `get()`, если значение необязательно.
- Не используй `ScopedValue` для изменяемого состояния; для этого есть обычные структуры с синхронизацией.

## `java.net.http.HttpClient`

`HttpClient` (JDK 11+) потокобезопасен: создавай один экземпляр на приложение и переиспользуй.

```java
HttpClient client = HttpClient.newBuilder()
    .connectTimeout(Duration.ofSeconds(5))
    .followRedirects(HttpClient.Redirect.NORMAL)
    .executor(Executors.newVirtualThreadPerTaskExecutor())
    .build();

HttpRequest request = HttpRequest.newBuilder()
    .uri(URI.create("https://api.example.com/items"))
    .timeout(Duration.ofSeconds(10))
    .header("Accept", "application/json")
    .GET()
    .build();

HttpResponse<String> response = client.send(request, HttpResponse.BodyHandlers.ofString());
if (response.statusCode() >= 400) {
    throw new IllegalStateException("HTTP " + response.statusCode() + ": " + response.body());
}
```

- Задавай `connectTimeout` у клиента и `timeout` у запроса; для асинхронных вызовов — `sendAsync(...).orTimeout(...)`.
- Обрабатывай статусы и тела ошибок; не считай любой ответ успешным.
- Для больших тел используй `BodyHandlers.ofInputStream()`/`ofFile()` и закрывай поток.
- Не отключай проверку TLS и не подменяй `SSLContext` на «доверять всем» (см. [безопасность](security-audit.md)).
- Версия HTTP согласуется автоматически; HTTP/2 включён по умолчанию, HTTP/3 поддерживается в новых JDK — проверь release notes целевой версии.
- Для повторных запросов задавай лимит попыток и паузу между ними, не повторяй неидемпотентные запросы без ключа идемпотентности.
- Если передаёшь `HttpClient` собственный исполнитель, закрывай его при остановке приложения.

## Проверка результата

- [ ] Нет ручного создания потоков на каждую задачу и незакрытых исполнителей.
- [ ] Все блокирующие вызовы имеют таймауты, отмена и обработка ошибок предусмотрены.
- [ ] Виртуальные потоки не пулируются, параллелизм ограничен при необходимости.
- [ ] Preview-API не используются в продакшене без явного решения.
- [ ] `HttpClient` переиспользуется, TLS-проверки не отключены.
