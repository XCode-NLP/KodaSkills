# Корутины и Flow в Kotlin

Руководство описывает структурную конкурентность, области корутин, диспетчеры, отмену и исключения, потоки данных `Flow` и `StateFlow`/`SharedFlow`, а также тестирование. Определи версию `kotlinx-coroutines-core` по каталогу версий и сверь API с [документацией kotlinx.coroutines](https://kotlinlang.org/api/kotlinx.coroutines/) и [примечаниями к релизам](https://github.com/Kotlin/kotlinx.coroutines/releases). Не опирайся на фиксированную версию из навыка.

## База: `suspend`, области и запуск

- `suspend fun` может приостанавливаться без блокировки потока. Вызывать её можно только из другой `suspend`-функции или из корутины.
- `CoroutineScope` связывает корутины с жизненным циклом. Не создавай `GlobalScope`: передавай область явно или создавай её у владельца (сервис, компонент, приложение).
- `launch` возвращает `Job` и не возвращает результат; `async` возвращает `Deferred<T>`, результат получают через `await()`.
- `coroutineScope { ... }` ждёт всех детей и пробрасывает их ошибки наружу; `supervisorScope { ... }` изолирует сбой каждого ребёнка.
- `withContext(dispatcher)` переключает контекст на время блока и возвращает результат.
- `runBlocking` — только на границе программы (точка входа `main`, тест, мост из блокирующего API). Внутри `suspend`-кода и в библиотеках он запрещён.

```kotlin
class UserService(
    private val repository: UserRepository,
    private val dispatcher: CoroutineDispatcher = Dispatchers.IO,
) {
    suspend fun load(id: UserId): User = withContext(dispatcher) {
        repository.findById(id) ?: error("Пользователь $id не найден")
    }
}
```

Передавай диспетчер или область через конструктор — так код тестируется без реальных потоков и `Dispatchers.setMain`.

## Структурная конкурентность и жизненный цикл

- Родительская корутина ждёт завершения детей. Отмена родителя отменяет детей.
- Обычный `Job` при падении одного ребёнка отменяет остальных и родителя. `SupervisorJob` не отменяет братьев, но ошибки всё равно нужно обрабатывать.
- Долгоживущую область создавай как `CoroutineScope(SupervisorJob() + Dispatchers.Default)` и отменяй при остановке компонента (`scope.cancel()`).
- Не запускай `launch` внутри `launch` без необходимости: вложенная корутина теряет связь с вызывающим кодом и усложняет отмену.
- В Android используй готовые области жизненного цикла (`viewModelScope`, `lifecycleScope`); в серверных фреймворках — область запроса или приложения. Это отдельный слой, не дублируй его настройку здесь.
- Не держи ссылку на область дольше её владельца и не передавай `CoroutineScope` туда, где достаточно `suspend`-функции.

## Диспетчеры

| Диспетчер | Назначение |
|---|---|
| `Dispatchers.Default` | вычисления на CPU, по умолчанию в `launch`/`async` |
| `Dispatchers.IO` | блокирующие операции: файлы, JDBC, сетевые клиенты без асинхронности |
| `Dispatchers.Main` | UI-поток (Android, Swing) |
| `Dispatchers.Unconfined` | только тесты и особые случаи; не используй в прикладном коде |

- `Dispatchers.IO` имеет собственный пул; ограничивай параллелизм через `limitedParallelism(n)`, если внешний ресурс не выдерживает нагрузку.
- Не вызывай блокирующие API на `Dispatchers.Default`: это голодает пул вычислений.
- `withContext` не делает блокирующий вызов неблокирующим — он лишь переносит его на другой поток.
- Не смешивай потоки и корутины без нужды: если библиотека синхронная, оборачивай вызов в `withContext(Dispatchers.IO)` на границе.

## Отмена

Отмена кооперативная: корутина должна сама дойти до точки приостановки или проверки.

- В долгих циклах проверяй `isActive`, вызывай `ensureActive()` или `yield()`.
- `delay`, `withContext`, `emit` и другие `suspend`-точки проверяют отмену сами.
- `withTimeout(duration) { ... }` бросает `TimeoutCancellationException`; `withTimeoutOrNull` возвращает `null`.
- `finally` и `catch` выполняются при отмене. Для очистки с приостановкой используй `withContext(NonCancellable) { ... }`.
- `CancellationException` — это управляющий сигнал, а не ошибка. Не глотай его: в `catch (e: Exception)` обязательно перебрось отмену, а `runCatching` в `suspend`-коде оборачивай так, как показано в [идиомах](idioms.md#result-и-ошибки).
- Для колбэкных API используй `suspendCancellableCoroutine` и регистрируй очистку через `invokeOnCancellation`.

## Исключения

- Исключение в `launch` поднимается к родителю и может отменить область. `CoroutineExceptionHandler` на корневой корутине или области обрабатывает только необработанные исключения корневых `launch`; на `async` он не срабатывает — ошибка приходит в `await()`.
- В `async` перехватывай исключение у `await()` (например, `try/catch` или `Deferred.exceptionOrNull()`), иначе оно всплывёт в родителя.
- Для независимых фоновых задач используй `SupervisorJob` или `supervisorScope` и обрабатывай ошибку каждой задачи отдельно.
- Не используй исключения для штатного ветвления: возвращай `Result` или `sealed`-результат.

## Каналы

- `Channel` — низкоуровневая очередь между корутинами; `capacity`, `produce`, `receive`, `send`, `close`.
- Для потоков значений предпочитай `Flow`; `Channel` оставь для случаев, где нужен явный буфер и ручное закрытие.
- `receiveAsFlow()` и `consumeAsFlow()` превращают канал в поток; `consumeAsFlow` можно собрать только один раз, а при завершении сбора он отменяет канал.

## `Flow`: холодные потоки

- `Flow` холодный: код построителя выполняется на каждого коллектора. Последовательное выполнение без параллелизма по умолчанию.
- Построители: `flow { emit(...) }`, `flowOf`, `asFlow`, `callbackFlow { ... awaitClose { ... } }`, `channelFlow { ... }`.
- Внутри `flow { }` нельзя вызывать `emit` из другого контекста: для смены диспетчера используй `flowOn`, для параллельных отправок — `channelFlow`.
- `flowOn(dispatcher)` меняет контекст только для операторов выше по течению (источника), а не для коллектора.
- Операторы: `map`, `filter`, `transform`, `onEach`, `onStart`, `onCompletion`, `take`, `drop`, `distinctUntilChanged`, `combine`, `zip`, `merge`.
- `catch { ... }` перехватывает исключения источника и операторов выше по течению; ошибки ниже по течению он не ловит. Не глотай `CancellationException` и в `catch`.
- `retry`, `retryWhen` — повтор при ошибках; ограничивай число попыток и добавляй задержку.
- `buffer`, `conflate`, `collectLatest` — управление медленным коллектором; `flatMapLatest` отменяет предыдущий внутренний поток.
- Операторы, помеченные `@FlowPreview` или `@ExperimentalCoroutinesApi` (например, `debounce`, `sample`), подключай осознанно с явным opt-in и проверкой версии библиотеки.
- Терминальные операции: `collect`, `collectIndexed`, `toList`, `first`, `firstOrNull`, `single`, `fold`, `launchIn(scope)`.

## Горячие потоки: `StateFlow` и `SharedFlow`

- `StateFlow` — всегда имеет значение, конфлюирует обновления и уведомляет только при изменении значения по `equals`. Начальное значение обязательно.
- `MutableStateFlow` не отдавай наружу: публикуй `StateFlow` и обновляй через `update { }` (атомарная замена) или `value = ...` внутри владельца.
- `SharedFlow` — горячий поток с настраиваемым `replay`, `extraBufferCapacity` и `onBufferOverflow`. Нулевой `replay` не доставит значения новым подписчикам.
- `stateIn(scope, SharingStarted.WhileSubscribed(5_000), initialValue)` — превращает холодный `Flow` в `StateFlow`; `WhileSubscribed` с таймаутом предотвращает лишнюю работу после отписки. `Eagerly` и `Lazily` выбирай осознанно.
- `shareIn` — аналогично для `SharedFlow`.
- Не подписывайся на поток в `init` без области: коллектор переживёт объект и будет течь. Запускай сбор через `launchIn(scope)` или `scope.launch { flow.collect { ... } }`.
- Не используй `StateFlow` для однократных событий (навигация, снекбар): для них подходит `SharedFlow` или `Channel`, потому что `StateFlow` повторно доставляет последнее значение.

## Тестирование корутин

Подробности и примеры — в [руководстве по тестированию](testing.md#тестирование-корутин). Ключевое:

- `kotlinx-coroutines-test` подключай только как `testImplementation`.
- `runTest { }` пропускает `delay` по виртуальному времени, ловит необработанные исключения и завершается по таймауту (по умолчанию 60 секунд).
- `StandardTestDispatcher` выполняет задачи по планировщику (нужен `advanceUntilIdle`/`runCurrent`), `UnconfinedTestDispatcher` — сразу при запуске.
- `Dispatchers.setMain(dispatcher)` в `@BeforeEach` и `Dispatchers.resetMain()` в `@AfterEach` подменяют `Dispatchers.Main`.
- Для бесконечных фоновых потоков используй `backgroundScope` у `TestScope`.
- `Flow` проверяй через Turbine (`flow.test { awaitItem(); awaitComplete() }`) или `toList()` для конечных потоков.

## Типичные ошибки

- `GlobalScope.launch` и `runBlocking` в библиотечном коде.
- `async` без `await()`: ошибка теряется или неожиданно валит родителя.
- `catch (e: Exception)` без переброса `CancellationException`.
- Захардкоженные `Dispatchers.IO` в глубине логики вместо внедрения диспетчера.
- `flowOn` после коллектора или ожидание, что он сменит контекст коллектора.
- `stateIn` с `SharingStarted.Eagerly` для потока, который нужен только при подписке.
- Сбор `Flow` в `init` без отмены и без привязки к жизненному циклу.
- Смешение блокирующих вызовов и `suspend` без `withContext`.

## Контрольный список

- [ ] Нет `GlobalScope` и `runBlocking` внутри `suspend`-кода.
- [ ] Области корутин привязаны к жизненному циклу и отменяются при остановке.
- [ ] Диспетчеры внедряются и не захардкожены в логике.
- [ ] `CancellationException` не подавляется, очистка в `finally` корректна.
- [ ] Для событий и состояния выбраны подходящие `StateFlow`/`SharedFlow`/`Flow`.
- [ ] `MutableStateFlow` не утекает в публичный API.
- [ ] Корутины и потоки покрыты тестами на `runTest` и Turbine.
