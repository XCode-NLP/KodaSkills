# Jetpack Compose

Руководство описывает Compose в Android-приложении: состояние, рекомпозицию, списки, навигацию, Material 3, превью и доступность. Общие принципы архитектуры и данных — в [архитектуре и данных](architecture-data.md), тесты Compose — в [тестировании](testing.md).

Перед правками проверь в проекте: подключён ли плагин `org.jetbrains.kotlin.plugin.compose`, используется ли Compose BOM, какая версия Compose и навигации. Версии сверяй с [примечаниями к релизам Jetpack](https://developer.android.com/jetpack/androidx/releases/compose).

## Подключение

```kotlin
plugins {
    alias(libs.plugins.kotlin.compose)
}

android {
    buildFeatures {
        compose = true
    }
}

dependencies {
    implementation(platform(libs.androidx.compose.bom))
    implementation(libs.androidx.compose.ui)
    implementation(libs.androidx.compose.material3)
    implementation(libs.androidx.compose.ui.tooling.preview)
    debugImplementation(libs.androidx.compose.ui.tooling)
    implementation(libs.androidx.activity.compose)
    implementation(libs.androidx.lifecycle.runtime.compose)
}
```

- С Kotlin 2.0+ компилятор Compose поставляется плагином `org.jetbrains.kotlin.plugin.compose`; блок `composeOptions { kotlinCompilerExtensionVersion }` оставлен для старых версий.
- `ui-tooling` подключай только для debug, `ui-tooling-preview` — для аннотаций `@Preview`.
- Не указывай версии артефактов Compose при использовании BOM.

## Состояние

- Держи одно состояние на экран: `data class HomeUiState(...)` или `sealed interface` с состояниями загрузки, успеха и ошибки.
- Владелец состояния — `ViewModel`; UI получает состояние и отправляет события вверх, не меняя его напрямую.
- Поднимай состояние: composable без состояния принимает значение и колбэк (`value: String, onValueChange: (String) -> Unit`), а владелец хранит его в `remember`.
- `remember { mutableStateOf(...) }` переживает рекомпозицию, но не конфигурационные изменения и не смерть процесса.
- `rememberSaveable { mutableStateOf(...) }` сохраняет примитивы, `Parcelable`, `Serializable` и типы с `Saver`; не клади туда большие объекты и `Context`.
- `derivedStateOf { }` используй для значения, вычисляемого из других состояний, чтобы уменьшить число рекомпозиций.
- `StateFlow` из `ViewModel` собирай через `collectAsStateWithLifecycle()` из `lifecycle-runtime-compose`, а не через `collectAsState()`.
- Одноразовые события (показ снекбара, навигация) передавай через `SharedFlow` или `Channel` и обрабатывай в `LaunchedEffect`; не храни их в состоянии как флаг без сброса.
- Не вызывай `state.value = ...` из тела composable; побочные эффекты — в `LaunchedEffect`, `DisposableEffect`, `SideEffect`.
- `LaunchedEffect(key)` перезапускается при смене ключа; для подписки на внешние источники используй `DisposableEffect` с очисткой.
- Не храни `Context` в `remember`: для строк используй `stringResource`, для разрешений — `LocalContext.current` только в момент вызова.

## Рекомпозиция и стабильность

- Composable перерисовывается, когда меняются прочитанные им состояния. Разделяй крупные composable на маленькие, чтобы локальное состояние не перерисовывало весь экран.
- Параметры composable должны быть стабильными: `data class` с неизменяемыми полями, `Immutable`/`Stable` для коллекций и классов с изменяемым состоянием.
- Передавай лямбды как параметры и оборачивай тяжёлые вычисления в `remember(key) { ... }`.
- `key(...)` в списках и циклах сохраняет идентичность элементов при перестановке.
- Не читай `State` в теле функции, если значение нужно только для условия — вынеси чтение в `derivedStateOf` или в отдельный composable.
- Включай отчёты компилятора Compose (`reportsDestination`, `metricsDestination` в опциях компилятора) при поиске лишних рекомпозиций.
- Изменение размера, темы и локали вызывает рекомпозицию — не делай в ней тяжёлых операций и сетевых запросов.

## Списки

```kotlin
LazyColumn(
    modifier = Modifier.fillMaxSize(),
    contentPadding = PaddingValues(16.dp),
    verticalArrangement = Arrangement.spacedBy(8.dp),
) {
    items(
        items = state.items,
        key = { it.id },
        contentType = { it.type },
    ) { item ->
        ItemRow(item = item)
    }
}
```

- `LazyColumn`, `LazyRow`, `LazyVerticalGrid` и `HorizontalPager` создают только видимые элементы.
- Всегда задавай `key`, если элементы можно переставлять или удалять; `contentType` помогает переиспользовать элементы разных типов.
- Не вкладывай прокручиваемый список в другой прокручиваемый список без ограничения высоты; для вложенных списков используй `LazyColumn` с разными типами элементов.
- `PagerState` и `LazyListState` храни через `rememberPagerState`/`rememberLazyListState`; при необходимости сохраняй позицию в `rememberSaveable`.
- Не создавай тяжёлые объекты внутри `items { }`: поднимай их в `remember` или `ViewModel`.

## Разметка, тема и Material 3

- Основа экрана — `Scaffold` с `topBar`, `bottomBar`, `snackbarHost` и `contentPadding`; не игнорируй `paddingValues` — иначе контент уйдёт под системные панели.
- Тема задаётся `MaterialTheme(colorScheme, typography, shapes)`: цвета, шрифты и формы бери из темы, а не из литералов.
- Динамические цвета доступны на Android 12+; проверяй версию и предусматривай запасную схему.
- Включай edge-to-edge (`enableEdgeToEdge()` в `ComponentActivity`) и учитывай `WindowInsets`: `Modifier.safeDrawingPadding()`, `Modifier.imePadding()`, `Modifier.systemBarsPadding()`. На Android 15+ edge-to-edge обязателен для `targetSdk 35`.
- Модификаторы применяются по порядку: `Modifier.padding().background()` и `Modifier.background().padding()` дают разный результат.
- Размеры задавай в `dp`, шрифты — через `sp` и `Typography`; не фиксируй высоты строк текста.
- Для адаптивности используй `WindowSizeClass` (`androidx.compose.material3.windowsizeclass` или `material3-adaptive`) и перестраивай разметку для компактных, средних и расширенных экранов; не блокируй ориентацию.

## Навигация

- Используй `androidx.navigation.compose`: `rememberNavController()`, `NavHost`, `composable("home") { ... }`.
- В новых версиях Navigation доступны типобезопасные маршруты через `@Serializable`-классы; проверь версию навигации в каталоге и используй тот стиль, который уже принят в проекте.
- Передавай между экранами идентификаторы, а не крупные объекты; аргументы читай из `SavedStateHandle` или параметров маршрута.
- ViewModel экрана создавай через `viewModel()` или `hiltViewModel()`; не создавай её вручную в composable.
- Вложенные графики и общие элементы (`navigation(startDestination = ...)`) помогают разделить потоки; back stack не должен расти бесконечно — используй `popUpTo` и `launchSingleTop`.
- Глубокие ссылки подключай через `navDeepLink` и проверяй параметры, как описано в [манифесте и разрешениях](manifest-permissions.md#intent-filter-и-глубокие-ссылки).
- Если проект использует Navigation 3 или собственную навигацию, следуй ей и не добавляй вторую библиотеку.

## Превью

- `@Preview` показывает composable в Android Studio без запуска приложения; параметры `name`, `showBackground`, `uiMode`, `locale`, `fontScale` помогают проверить тёмную тему и крупный шрифт.
- Для вариаций данных используй `PreviewParameterProvider`; тяжёлые зависимости в превью подменяй заглушками.
- Превью должно быть без побочных эффектов и сетевых вызовов; не вызывай `ViewModel` напрямую.
- Многотиповые превью объявляй через `@Preview` на аннотации (`@PreviewLightDark`, собственные multipreview-аннотации).
- Держи превью рядом с composable или в отдельном файле `*Previews.kt`; не тащи в основной код тестовые зависимости.

## Доступность

- У каждого значимого изображения и иконки должен быть `contentDescription`; декоративным передавай `null`.
- Кнопки и интерактивные элементы должны иметь текстовую метку или `contentDescription`; не используй иконку без подписи как единственный способ понять действие.
- Задавай `Modifier.semantics { }`: `heading()`, `stateDescription`, `role`, `liveRegion` для объявлений изменений.
- Минимальный размер сенсорной цели — 48dp; проверяй попадание пальцем, а не только визуальный размер.
- Не передавай смысл только цветом; добавляй текст, иконку или форму.
- Проверяй экран с TalkBack, крупным шрифтом (`fontScale`) и увеличенным контрастом; тестируй `testTag` для UI-тестов, но не заменяй им доступность.
- `Modifier.testTag("...")` используй для тестов; не полагайся на него как на единственный идентификатор в продакшене.

## Взаимодействие с View и производительность

- Для встраивания View в Compose используй `AndroidView(factory, update)`; не создавай View в теле composable без `remember`.
- Тяжёлые списки и сложные View оставляй в View-системе и встраивай точечно.
- Следи за стабильностью параметров, `key` в списках и отсутствием работы в главном потоке; профилирование и Baseline Profiles — в [производительности](performance.md).
- Не используй `CompositionLocal` для бизнес-данных; он подходит для темы, локали и конфигурации.

## Контрольный список

- [ ] Состояние поднято, UI не мутирует его напрямую, `StateFlow` собран с учётом жизненного цикла.
- [ ] `rememberSaveable` используется для восстанавливаемого состояния, `remember` — только для временного.
- [ ] Параметры composable стабильны, в списках есть `key`, тяжёлая работа не в композиции.
- [ ] Тема Material 3 и edge-to-edge настроены, отступы учитывают `WindowInsets`.
- [ ] Навигация типобезопасна или соответствует принятому в проекте стилю, back stack управляется.
- [ ] Есть превью для светлой и тёмной темы, доступность проверена с TalkBack и крупным шрифтом.
