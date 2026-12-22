# Производительность и размер приложения

Руководство описывает измерение и оптимизацию старта, плавности, размера APK и AAB, а также инструменты контроля: Macrobenchmark, Baseline Profiles, R8, Android Vitals. Профилирование в Android Studio — в [инструментах](tools-debug.md#android-studio-и-профилирование).

## Сначала измерь

- Оценивай производительность только на release-сборке без отладчика: debug и `isDebuggable = true` искажают картину.
- Используй Macrobenchmark (`androidx.benchmark:benchmark-macro-junit4`) для старта и кадров, Android Studio Profiler — для CPU, памяти и сети, Android Vitals в Play Console — для реальных пользователей.
- Сравнивай замеры до и после изменения на одном устройстве и одной сборке; фиксируй методику.
- Метрики Play Console (ANR, сбои, время старта, jank) смотри после каждого релиза и на поэтапной выкладке.

## Старт приложения

- Различай холодный, тёплый и горячий старт; холодный старт — самый дорогой и наиболее заметный для пользователя.
- Убирай тяжёлую работу из `Application.onCreate` и `Activity.onCreate`: инициализацию SDK, чтение больших файлов, миграции базы, синхронные сетевые вызовы.
- Используй ленивую инициализацию: `App Startup` (`Initializer`) или ручной провайдер, чтобы библиотеки стартовали по мере необходимости.
- Показывай `SplashScreen` (`androidx.core:core-splashscreen`) вместо пустого экрана и не задерживай его дольше реальной загрузки.
- Измеряй старт Macrobenchmark:

```kotlin
@RunWith(AndroidJUnit4::class)
class StartupBenchmark {
    @get:Rule
    val benchmarkRule = MacrobenchmarkRule()

    @Test
    fun coldStartup() = benchmarkRule.measureRepeated(
        packageName = "ru.example.app",
        metrics = listOf(StartupTimingMetric()),
        iterations = 5,
        startupMode = StartupMode.COLD,
    ) {
        pressHome()
        startActivityAndWait()
    }
}
```

- Для точных замеров используй отдельный `benchmark`-модуль или `androidTest` с release-подобной сборкой; не запускай бенчмарки в debug.

## Плавность и jank

- Бюджет кадра: около 16 мс при 60 Гц и около 8 мс при 120 Гц; превышение даёт пропущенные кадры.
- Главный поток не должен блокироваться: тяжёлые вычисления, разбор JSON, декодирование изображений, чтение файлов и сеть — вне главного потока.
- В Compose следи за стабильностью параметров, `key` в списках, `derivedStateOf`, отсутствием тяжёлой работы в композиции; Layout Inspector показывает рекомпозиции.
- В View-системе избегай вложенных `RecyclerView` в `ScrollView`, сложных иерархий и работы в `onBindViewHolder`; используй `ConstraintLayout` и `DiffUtil`.
- Измеряй кадры через `FrameTimingMetric()` в Macrobenchmark и `JankStats` в работающем приложении.
- Для глубокого анализа используй Perfetto и системные трассировки, `dumpsys gfxinfo <package> framestats`.
- Загружай изображения с учётом размера (`Coil`/`Glide`, `BitmapFactory.Options.inSampleSize`), не декодируй полноразмерные снимки в маленькие `ImageView`.

## Baseline Profiles

- Baseline Profile заранее компилирует критические пути в AOT и ускоряет первый запуск и навигацию; для генерации используй Baseline Profile Gradle Plugin (`androidx.baselineprofile`).
- Минимальные версии инструментов (AGP, Macrobenchmark, Profile Installer) смотри в [документации Baseline Profiles](https://developer.android.com/topic/performance/baselineprofiles/overview); не фиксируй их в навыке.
- Профиль генерируется на необфусцированной сборке, а применяется к release-сборке с R8; плагин сам настраивает нужный вариант.
- Генерируй профиль тестом с `BaselineProfileRule` и покрывай старт, навигацию, прокрутку и ключевые пользовательские сценарии:

```kotlin
class BaselineProfileGenerator {
    @get:Rule
    val rule = BaselineProfileRule()

    @Test
    fun startupAndFeed() = rule.collect(packageName = "ru.example.app") {
        startActivityAndWait()
        device.wait(Until.hasObject(By.res("feed_list")), 5_000)
        device.findObject(By.res("feed_list")).fling(Direction.DOWN)
    }
}
```

- Задачи генерации зависят от версии AGP и плагина; сверься с документацией проекта (`./gradlew :app:tasks | grep -i baselineProfile`).
- Подключай `androidx.profileinstaller:profileinstaller` в release, если библиотека ещё не подключена транзитивно.
- Для старта можно генерировать startup profile (`includeInStartupProfile`), который влияет на раскладку DEX; включай его для сценариев первого экрана.
- Проверяй размер профиля (ориентир — до 1,5 МБ) и что он попал в APK/AAB (`assets/dexopt/baseline.prof`).

## R8 и оптимизация release

- В release включай `isMinifyEnabled = true` и `isShrinkResources = true`; это уменьшает код и ресурсы и ускоряет выполнение.
- Используй `proguard-android-optimize.txt` и минимальные собственные правила; не отключай оптимизацию ради «стабильности».
- R8 full mode включён по умолчанию в новых версиях AGP — проверь, что правила совместимы, и не отключай его без причины.
- Сохраняй только классы, используемые через отражение, сериализацию и JNI; проверяй release на устройстве после каждого изменения правил.
- `mapping.txt` сохраняй для деобфускации стектрейсов и загружай в Play Console.
- Для удаления отладочных логов используй `assumenosideeffects` для `Log` аккуратно, не затрагивая нужные вызовы.

## Размер APK и AAB

- Анализируй размер через APK Analyzer в Android Studio или `apkanalyzer`:

```bash
apkanalyzer apk summary app-release.apk
apkanalyzer dex packages app-release.apk
```

- Для AAB оценивай размер доставки через `bundletool get-size total --apks=app.apks --dimensions=SDK,ABI` (доступные измерения сверь с версией `bundletool`).
- Уменьшай размер: R8 и `shrinkResources`, удаление неиспользуемых библиотек и ресурсов, векторные иконки и `webp`, разделение по ABI, плотности и языкам через App Bundle.
- Не храни в APK большие статические файлы: используй загрузку по сети или Play Asset Delivery/Feature Delivery.
- Проверяй, что сторонние SDK не приносят лишние нативные библиотеки и ресурсы; исключай ненужные ABI через `abiFilters` или конфигурацию зависимостей.
- Для нативных библиотек следи за выравниванием под 16 КБ страницы и требованиями Play.

## Память и батарея

- Следи за потреблением памяти в Profiler: избегай утечек (`LeakCanary`), освобождай `Bitmap`, `Cursor`, потоки и `WebView`.
- Не держи в памяти большие списки и изображения целиком; используй пагинацию и кэш с ограничением размера.
- Сокращай фоновую работу: WorkManager с ограничениями, пакетная синхронизация, отмена задач при выходе из аккаунта.
- Не используй wake lock и частые будильники без необходимости; проверяй энергопотребление в Energy Profiler.
- Соблюдай лимиты фоновых сервисов и Doze: подробнее — в [архитектуре и данных](architecture-data.md#workmanager-и-фоновая-работа).

## Android Vitals и мониторинг

- В Play Console смотри Android Vitals: частоту ANR, сбоев, время старта, jank и энергопотребление; пороги и рекомендации обновляются, сверяйся с консолью.
- Используй `ApplicationExitInfo` для анализа причин завершения процесса на устройстве.
- Добавляй собственные трассировки (`androidx.tracing`, `Trace`) для ключевых операций и следи за ними в отчётах.
- Для регрессий производительности запускай Macrobenchmark в CI на выделенном устройстве или эмуляторе и сравнивай с базовыми значениями.
- Не оптимизируй вслепую: сначала профиль и метрика, затем изменение и повторный замер.

## Контрольный список

- [ ] Замеры выполнены на release-сборке, старт и кадры измерены Macrobenchmark.
- [ ] Тяжёлая инициализация убрана из `Application` и `Activity`, используется ленивый старт.
- [ ] Baseline Profile сгенерирован, проверен и применяется к release.
- [ ] R8 и shrinking включены, release проверен на устройстве.
- [ ] Размер APK/AAB проанализирован, лишние ресурсы и ABI исключены.
- [ ] Android Vitals и отчёты о падениях отслеживаются после релиза.
