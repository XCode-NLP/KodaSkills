# Жизненный цикл, процессы и главный поток

Руководство описывает жизненный цикл Android-компонентов, конфигурационные изменения, восстановление после смерти процесса, утечки памяти, ANR и работу с главным потоком. Корутины, `Flow` и диспетчеры разобраны в [навыке koda-kotlin](../../koda-kotlin/references/coroutines.md).

## Жизненный цикл

- `LifecycleOwner` (Activity, Fragment, `ProcessLifecycleOwner`) сообщает о состояниях `CREATED`, `STARTED`, `RESUMED` и событиях `ON_CREATE`, `ON_START`, `ON_RESUME`, `ON_PAUSE`, `ON_STOP`, `ON_DESTROY`.
- В Compose подписывайся на `Flow` через `collectAsStateWithLifecycle()`; в View — через `repeatOnLifecycle(Lifecycle.State.STARTED) { flow.collect { ... } }`.
- `lifecycleScope` отменяется при уничтожении владельца; во Fragment используй `viewLifecycleOwner.lifecycleScope` для работы с View.
- `viewModelScope` живёт до очистки `ViewModel` и переживает конфигурационные изменения, но не смерть процесса.
- `ProcessLifecycleOwner` подходит для определения перехода приложения в фон и возврата; не запускай в нём долгую работу.
- Регистрируй и снимай слушатели в парных методах (`onStart`/`onStop`, `DisposableEffect`), иначе получишь утечку или двойную подписку.
- Не запускай корутины в `GlobalScope` и не сохраняй `Job` без отмены; при уничтожении экрана отменяй всё, что с ним связано.

## Конфигурационные изменения

- Поворот экрана, смена языка, тёмной темы, размера шрифта, размера окна и разделённый экран пересоздают Activity и Fragment.
- `ViewModel` переживает пересоздание, поэтому логика и загрузка данных должны жить в нём, а не в Activity.
- Восстанавливаемое состояние UI сохраняй через `rememberSaveable` (Compose) или `onSaveInstanceState` (View); `SavedStateHandle` во ViewModel хранит аргументы и небольшие значения.
- `android:configChanges` — не способ избежать пересоздания; используй его только для осознанных случаев (например, собственный обработчик клавиатуры), иначе теряется адаптивность.
- После пересоздания проверяй, что данные не загружаются повторно и не дублируются; для этого сравнивай состояние в `ViewModel`.
- Не держи в `Bundle` крупные объекты: ограничение размера транзакции (`TransactionTooLargeException`) проявится при восстановлении.

## Смерть процесса

- Система может убить процесс приложения в фоне, сохранив стек задач; при возврате пользователя Activity создаётся заново с `savedInstanceState`.
- Восстанавливай только то, что действительно нужно: `rememberSaveable`, `SavedStateHandle`, `onSaveInstanceState`. Важные данные сохраняй в Room или DataStore по мере изменения.
- Не рассчитывай на статические переменные, синглтоны и `ViewModel` как на постоянное хранилище — после смерти процесса они пусты.
- Проверяй сценарий смерти процесса:

```bash
adb shell am kill <package>
adb shell am kill-all
```

  В настройках для разработчиков включи «Не сохранять активности» и проверь переходы между экранами. `adb shell am force-stop` завершает приложение принудительно и не заменяет проверку смерти процесса.
- Восстановление навигации и аргументов экрана должно работать после возврата из фона; deep link и уведомление тоже могут открыть экран с нуля.
- Пользовательские черновики и незавершённые операции сохраняй по мере ввода или в `SavedStateHandle`, чтобы не терять данные.

## Утечки памяти

- Основные причины: `Context` Activity в синглтоне, `ViewModel`, статическом поле или долгоживущем объекте; незавершённые корутины; незарегистрированные приёмники и слушатели; `Handler` и `Runnable`; `WebView`; `Dialog`, не закрытый при уничтожении экрана; адаптер `RecyclerView`, держащий View.
- Для объектов, которым нужен контекст, используй `applicationContext` или `@ApplicationContext`; для UI-операций — контекст Activity только в пределах её жизни.
- Снимай слушатели и приёмники в `onStop`/`onDestroy` или через `DisposableEffect`; `registerReceiver` на Android 13+ требует явного флага `RECEIVER_NOT_EXPORTED` или `RECEIVER_EXPORTED`.
- Отменяй корутины и подписки при уничтожении; не сохраняй `Job` в глобальных переменных.
- Подключай `LeakCanary` только в debug:

```kotlin
debugImplementation(libs.leakcanary.android)
```

  Он сообщает об утечках после сборки мусора и показывает цепочку ссылок; исправляй причину, а не скрывай утечку.
- `StrictMode` в debug помогает заметить утечки `Closeable`-объектов, работу с диском и сетью в главном потоке:

```kotlin
if (BuildConfig.DEBUG) {
    StrictMode.setThreadPolicy(
        StrictMode.ThreadPolicy.Builder().detectDiskReads().detectDiskWrites().detectNetwork().penaltyLog().build(),
    )
    StrictMode.setVmPolicy(
        StrictMode.VmPolicy.Builder().detectLeakedClosableObjects().detectLeakedSqlLiteObjects().penaltyLog().build(),
    )
}
```

## ANR и главный поток

- ANR возникает, когда главный поток не отвечает на ввод или не завершает обработку системного события (опрос, сервис, приёмник). Порог зависит от типа события; точные значения смотри в [документации по ANR](https://developer.android.com/topic/performance/vitals/anr).
- На главном потоке нельзя: выполнять сетевые запросы, читать и писать файлы, делать тяжёлые SQL-запросы, парсить большие JSON, декодировать большие изображения, ждать `Thread.sleep` и `CountDownLatch`.
- Переводи работу в `Dispatchers.IO` (диск, сеть, база) или `Dispatchers.Default` (вычисления) через `withContext`; Room и Retrofit поддерживают `suspend`, поэтому обёртки не нужны.
- `runBlocking` на главном потоке запрещён; в тестах используй `runTest`, в продакшене — `suspend`-функции.
- Следи за бюджетом кадра: при 60 Гц — около 16 мс, при 120 Гц — около 8 мс; тяжёлая разметка, рекомпозиция и синхронные вызовы в главном потоке вызывают jank.
- Для диагностики ANR используй `adb logcat -b events | grep am_anr`, трассировки ANR в `adb bugreport` и `ActivityManager.getHistoricalProcessExitReasons` (`ApplicationExitInfo`) для анализа завершений процесса.
- Ловите исключения в корутинах на границах (`CoroutineExceptionHandler` или `try/catch`), но не глотайте `CancellationException`.
- Проверяй главный поток в `Application.onCreate` и `Activity.onCreate`: инициализация библиотек и чтение настроек должны быть ленивыми или асинхронными.

## Корутины на Android

- Используй `viewModelScope` и `lifecycleScope`; для параллельных задач — `coroutineScope` и `supervisorScope`, для отмены — структурированную конкурентность.
- `Dispatchers.Main.immediate` подходит для обновления UI, `Dispatchers.IO` — для блокирующих операций, `Dispatchers.Default` — для CPU.
- Не передавай `Context` в корутины, живущие дольше экрана; для доступа к ресурсам используй `Application`-контекст.
- `Flow` из Room и DataStore собирай с учётом жизненного цикла; `stateIn` с `WhileSubscribed` не даёт потоку работать в фоне.
- Подробности о диспетчерах, исключениях и тестировании — в [навыке koda-kotlin](../../koda-kotlin/references/coroutines.md).

## Контрольный список

- [ ] Подписки и слушатели привязаны к жизненному циклу и снимаются при уничтожении.
- [ ] Состояние восстанавливается после поворота и смерти процесса, крупные данные не в `Bundle`.
- [ ] В debug подключён LeakCanary, утечки исправлены, а не подавлены.
- [ ] Главный поток не блокируется, сеть и диск только на `IO`/`Default`.
- [ ] Обработаны отмена корутин и исключения, `CancellationException` не проглатывается.
- [ ] Сценарий смерти процесса и «Не сохранять активности» проверены вручную.
