# Архитектура и данные

Руководство описывает слои Android-приложения, управление состоянием, внедрение зависимостей, хранение данных, сеть, фоновую работу и кэширование. Принципы корутин и `Flow` — в [навыке koda-kotlin](../../koda-kotlin/references/coroutines.md), жизненный цикл и утечки — в [жизненном цикле и процессах](lifecycle-process.md).

## Слои

```text
UI (Compose или View)  ->  ViewModel  ->  domain (use case)  ->  data (repository)
                                  UI-состояние и события            локальные и удалённые источники
```

- **UI** отображает состояние и отправляет события; не содержит бизнес-логики и не обращается к сети или базе напрямую.
- **ViewModel** держит состояние экрана, вызывает домен или репозитории и переживает конфигурационные изменения.
- **domain** (если выделен) содержит use case и модели; для небольших приложений допустимо обходиться репозиториями.
- **data** содержит репозитории, локальные источники (Room, DataStore, файлы) и удалённые (Retrofit/Ktor). Репозиторий скрывает, откуда взяты данные.
- Зависимости направляй к внутренним слоям: UI знает о domain/data через интерфейсы, data не знает об UI.
- Не передавай между слоями DTO сети, сущности Room и модели UI как один класс без необходимости; преобразование — в мапперах.

## ViewModel и UI-состояние

- Состояние экрана описывай одним типом:

```kotlin
data class ItemsUiState(
    val isLoading: Boolean = false,
    val items: List<Item> = emptyList(),
    val error: String? = null,
)

class ItemsViewModel(
    private val repository: ItemsRepository,
) : ViewModel() {
    private val query = MutableStateFlow("")
    val uiState: StateFlow<ItemsUiState> = query
        .debounce(300)
        .flatMapLatest { repository.observeItems(it) }
        .map { ItemsUiState(items = it) }
        .stateIn(
            scope = viewModelScope,
            started = SharingStarted.WhileSubscribed(5_000),
            initialValue = ItemsUiState(isLoading = true),
        )

    fun onQueryChange(value: String) {
        query.value = value
    }
}
```

- Используй `StateFlow` для состояния и `SharedFlow`/`Channel` для одноразовых событий.
- `stateIn` с `WhileSubscribed` останавливает поток, когда UI не подписан; не создавай `GlobalScope` и не запускай бесконечные корутины в `init` без отмены.
- События пользователя передавай методами ViewModel (`onQueryChange`, `onRetry`), а не меняй состояние из UI.
- Ошибки превращай в часть состояния или в событие; не роняй приложение и не показывай технические сообщения пользователю.
- `SavedStateHandle` используй для аргументов навигации и короткого восстанавливаемого состояния; крупные данные храни в репозитории.
- Не создавай `ViewModel` вручную с `Context`: используй фабрику или DI-фреймворк.

## Внедрение зависимостей

- Если в проекте уже используется Hilt, следуй ему: `@HiltAndroidApp` на `Application`, `@AndroidEntryPoint` на Activity/Fragment, `@HiltViewModel` на ViewModel, `hiltViewModel()` в Compose.
- Модули Hilt: `@Module`, `@InstallIn(SingletonComponent::class)`, `@Provides` для сторонних классов и `@Binds` для интерфейсов.
- Внедряй `@ApplicationContext`, а не `Context` или Activity; не держи Activity в синглтонах.
- Koin подключай, если он уже в проекте: `module { single { ... }; factory { ... }; viewModel { ... } }`, `koinViewModel()` в Compose, `by viewModel()` во View.
- Не добавляй второй DI-фреймворк; для маленького приложения допустимо ручное внедрение через фабрики и `Application`.
- Области жизни зависимостей: синглтон для репозиториев и клиентов сети, фабрика или ViewModel для сценариев экрана.

## Навигация

- Одно Activity и граф экранов — типовой подход для Compose; в View-проекте допустимы несколько Activity.
- Аргументы маршрута — примитивы и идентификаторы; проверяй их наличие и формат.
- Навигационные решения принимай в UI-слое или в отдельном координаторе, а не в репозитории.
- Глубокие ссылки разбирай в одном месте и преобразуй во внутренний маршрут; не доверяй параметрам ссылки.

## Room и SQLite

```kotlin
@Entity(tableName = "items")
data class ItemEntity(
    @PrimaryKey val id: String,
    val title: String,
    val updatedAt: Long,
)

@Dao
interface ItemDao {
    @Query("SELECT * FROM items ORDER BY updatedAt DESC")
    fun observeAll(): Flow<List<ItemEntity>>

    @Upsert
    suspend fun upsertAll(items: List<ItemEntity>)
}

@Database(entities = [ItemEntity::class], version = 1, exportSchema = true)
abstract class AppDatabase : RoomDatabase() {
    abstract fun itemDao(): ItemDao
}
```

- `@Database` с `exportSchema = true` и каталог `schemas/` в репозитории — основа миграций; не отключай экспорт схемы.
- Миграции описывай явно (`Migration(from, to)` и `addMigrations(...)`) или через `@AutoMigration`; проверяй их на копии реальной базы.
- `fallbackToDestructiveMigration()` допустим только в debug/тестовых сборках, но не в release: иначе обновление сотрёт данные пользователя.
- Запросы `@Query` возвращай как `Flow` или `suspend`; не вызывай их на главном потоке и не включай `allowMainThreadQueries()`.
- Для составных изменений используй `@Transaction`; индексы добавляй под реальные запросы, а не «на всякий случай».
- Компилятор Room подключай через KSP: `ksp(libs.room.compiler)`.
- Для пагинации используй `PagingSource` и `Pager`, для сложных выборок — `@RawQuery` с параметрами, а не склейку SQL.
- Устаревший `SQLiteOpenHelper` оставляй, если он уже используется; новый код пиши на Room.

## DataStore и SharedPreferences

- `Preferences DataStore` — для настроек и простых значений: `val Context.dataStore by preferencesDataStore("settings")`, чтение через `dataStore.data`, запись через `dataStore.edit { }`.
- `Proto DataStore` — для типизированных структур со схемой `.proto` и `Serializer`.
- `SharedPreferences` — только для унаследованного кода; новые настройки пиши в DataStore.
- `EncryptedSharedPreferences` из `androidx.security:security-crypto` объявлен устаревшим в версии 1.1.0; проверяй актуальный статус и для секретов используй Android Keystore напрямую или проверенную библиотеку — см. [безопасность](security.md#шаг-2-секреты-и-хранилище).
- Не храни в DataStore и SharedPreferences крупные списки, изображения и токены в открытом виде.
- Чтение и запись выполняй в корутине; исключения записи обрабатывай, а не игнорируй.

## Сеть

- Стек по проекту: Retrofit + OkHttp + kotlinx.serialization (или Moshi/Gson), либо Ktor Client. Не вводи второй HTTP-клиент без причины.
- API описывай `suspend`-функциями или `Flow`; результат оборачивай в `Result` или собственный тип ошибки, различая сеть, HTTP-код и сериализацию.
- Базовый URL и флаги бери из `BuildConfig` варианта сборки, но не храни там секреты.
- Заголовки и авторизацию добавляй через `Interceptor`; обновление токена — через `Authenticator` с защитой от параллельных обновлений.
- Задавай таймауты (`connect`, `read`, `write`), не оставляй бесконечные по умолчанию.
- `HttpLoggingInterceptor` включай только в debug (`BuildConfig.DEBUG`); тела запросов и заголовки могут содержать персональные данные.
- Для сериализации настраивай `ignoreUnknownKeys = true` и явные значения по умолчанию, чтобы сервер мог добавлять поля.
- Ktor: `HttpClient(OkHttp)` или `Android`-движок, `ContentNegotiation` с `Json`, `HttpTimeout`, `defaultRequest`.
- Ошибки сети показывай с возможностью повторить запрос; не делай бесконечный retry в цикле.
- TLS, certificate pinning и network security config — в [безопасности](security.md#шаг-3-сеть-и-tls).

## WorkManager и фоновая работа

- WorkManager — для отложенной и гарантированной работы: синхронизация, загрузка файлов, периодические задачи. Для точного времени используй `AlarmManager` с соответствующим разрешением, для длительных активных задач — foreground-сервис.
- `CoroutineWorker` с `doWork()` возвращает `Result.success()`, `Result.retry()` или `Result.failure()`; `Result.retry()` сочетается с `BackoffPolicy`.
- Ограничения задавай явно: `Constraints.Builder().setRequiredNetworkType(NetworkType.CONNECTED).setRequiresBatteryNotLow(true).build()`.
- Периодическая работа — не чаще минимального интервала (15 минут); для уникальных задач используй `enqueueUniquePeriodicWork` / `enqueueUniqueWork` с политикой `KEEP` или `REPLACE`.
- Длительную работу переводи в foreground через `setForeground` с уведомлением и типом сервиса; учитывай лимиты типов foreground-сервисов (например, `dataSync` на Android 15 — 6 часов в сутки).
- В Doze и App Standby система откладывает сеть, задания и будильники: не рассчитывай на выполнение в точное время и не используй wake lock без необходимости.
- Отлаживай задания через `adb shell dumpsys jobscheduler` и `WorkManager` diagnostics; в тестах используй `WorkManagerTestInitHelper`.

## Кэширование

- Строй offline-first: единственный источник истины — локальная база, сеть обновляет её, UI читает из базы.
- Для HTTP-кэша используй `Cache` в OkHttp с разумным размером и учитывай заголовки `Cache-Control`, `ETag`.
- Для справочников и списков — Room с полем времени обновления и правилом устаревания; не держи копии одних данных в нескольких местах.
- Настройки и небольшие флаги — DataStore; файлы и изображения — внутреннее хранилище с очисткой по сроку.
- Инвалидацию кэша привязывай к событиям (выход из аккаунта, смена пользователя, обновление версии), а не только к времени.
- Очищай кэш при выходе из аккаунта, если он содержит персональные данные.

## Контрольный список

- [ ] Слои разделены, UI не обращается к сети и базе напрямую.
- [ ] UI-состояние описано одним типом, `StateFlow` собран с учётом жизненного цикла.
- [ ] DI-фреймворк один и соответствует проекту, Activity не попадает в синглтоны.
- [ ] Room экспортирует схему, миграции явные, деструктивная миграция не в release.
- [ ] Настройки в DataStore, секреты не в открытых файлах.
- [ ] Сетевой стек один, таймауты и логирование настроены, ошибки обработаны.
- [ ] Фоновая работа через WorkManager с ограничениями, лимиты версий Android учтены.
- [ ] Кэш имеет единый источник истины и стратегию инвалидации.
