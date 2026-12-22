# View-система, адаптивность и локализация

Руководство кратко описывает классическую View-систему (Activity, Fragment, XML-разметка), выбор между View и Compose, а также общие для обоих подходов вопросы адаптивности, тёмной темы и локализации.

## Выбор подхода

- **Compose** — для новых экранов и приложений: меньше шаблонного кода, состояние и разметка в одном месте, удобные превью и тесты. Основные материалы — в [Compose](compose.md).
- **View-система** — если проект уже на XML, если нужен сложный платформенный View, `SurfaceView`, `WebView` или сторонняя библиотека без Compose-обёртки.
- Смешивать можно: `ComposeView` в Activity/Fragment или `AndroidView` для View внутри Compose. Не переписывай весь экран ради одной кнопки и не встраивай Compose-экран в каждый существующий Fragment.
- Выбирай один подход на экран и не дублируй навигацию и состояние в двух системах.

## Activity и Fragment

- Базовые классы — `ComponentActivity` или `AppCompatActivity`; для edge-to-edge вызывай `enableEdgeToEdge()` и учитывай `WindowInsets` через `ViewCompat.setOnApplyWindowInsetsListener`.
- `viewBinding` включай в `buildFeatures` и используй вместо `findViewById`: типобезопасные ссылки на элементы разметки.
- `registerForActivityResult` вызывай при инициализации Activity/Fragment, а не в обработчике клика.
- `Fragment` подключай через `FragmentContainerView`; доступ к View — только через `viewLifecycleOwner` и в пределах `onViewCreated`–`onDestroyView`.
- Обнуляй ссылку на binding в `onDestroyView`, иначе Fragment удержит View и утечёт.
- Не храни View и `Context` Activity в `ViewModel` и долгоживущих объектах; для строк и ресурсов используй `Application`-контекст или `ViewModel` с ресурсами.
- Навигацию в View-проекте веди через Navigation Component (`NavHostFragment`, граф в `res/navigation/`) или через принятый в проекте механизм; не смешивай с ручным `FragmentManager` без причины.
- `SavedStateHandle` в `ViewModel` хранит аргументы и восстанавливаемое состояние; `onSaveInstanceState` используй для коротких значений View.

## RecyclerView

- Используй `ListAdapter` с `DiffUtil.ItemCallback` и стабильными идентификаторами; для нескольких типов элементов — `ConcatAdapter`.
- `ViewHolder` создавай с `viewBinding`, `onBindViewHolder` не должен выполнять тяжёлую работу и сетевые запросы.
- Для фиксированного размера элемента вызывай `setHasFixedSize(true)`; для сложной разметки — `ConstraintLayout`.
- `RecyclerView` не вкладывай в `ScrollView`; для секций используй разные типы элементов или `ConcatAdapter`.
- Пагинацию подключай через Paging 3 (`PagingDataAdapter`), а не догружай вручную в `onBindViewHolder`.
- Следи за утечками: адаптер не должен держать ссылку на Activity дольше жизненного цикла View.

## Темы и стили

- Тема приложения — Material 3 (`Theme.Material3.DayNight.NoActionBar` или аналог из проекта); цвета задавай через атрибуты темы (`?attr/colorSurface`, `?attr/colorOnPrimary`).
- Тёмная тема: `values-night/themes.xml` и `values-night/colors.xml`, либо `DayNight`-тема; в Compose — `isSystemInDarkTheme()` и отдельная `ColorScheme`.
- Не отключай тёмную тему принудительно; если она не готова, оставь системное поведение и доведи цвета.
- `AppCompatDelegate.setDefaultNightMode` используй только для явного переключателя темы; сохраняй выбор пользователя в `DataStore`.
- Стили и атрибуты выноси в `themes.xml`/`styles.xml`; не дублируй цвета в каждом layout.

## Адаптивность

- Проектируй под разные размеры окон: телефоны, планшеты, складные устройства, многозадачный режим и свободное изменение размера окна.
- Используй `WindowSizeClass` (Compose) и квалификаторы ресурсов `layout-sw600dp`, `values-sw600dp`, `layout-land` для View-разметки.
- Не блокируй ориентацию и не фиксируй соотношение сторон: на Android 16 для `targetSdk 36` ограничения игнорируются на экранах от `sw600dp`.
- Разметка должна выдерживать поворот, разделённый экран и изменение размера окна: проверяй `onConfigurationChanged` и восстановление состояния.
- Для складных устройств учитывай `FoldingFeature` (`WindowInfoTracker`/`WindowLayoutInfo`) и не размещай важный контент на сгибе.
- Проверяй макеты на нескольких размерах в Android Studio и на эмуляторах с разными разрешениями и плотностями.
- Избегай фиксированных `px` и абсолютных высот; используй `dp`, `wrap_content`, `match_parent`, веса и `ConstraintLayout`.

## Локализация

- Все пользовательские строки — в `res/values/strings.xml`, переводы — в `values-<locale>/strings.xml`; в коде не должно быть литералов интерфейса.
- Множественные формы — в `plurals` (`quantityString`), с учётом правил языка; не склеивай число и слово вручную.
- Плейсхолдеры оформляй с позицией (`%1$s`, `%2$d`) и передавай через `getString(R.string.x, arg)` / `stringResource(R.string.x, arg)`.
- Форматируй числа, даты и валюты с явной локалью (`Locale.getDefault()` или локаль пользователя), а не с системной по умолчанию; помни, что в Android 15 ужесточена проверка формата строк.
- Для языков справа налево включай `supportsRtl` и используй `start`/`end` вместо `left`/`right`, а в Compose — `LayoutDirection`.
- Поддерживаемые локали объявляй в `localeConfig` и ограничивай список ресурсов, если переводы неполные; для смены языка внутри приложения используй per-app language API (`AppCompatDelegate.setApplicationLocales`).
- Тексты не должны обрезаться при увеличенном шрифте: избегай фиксированной высоты, используй `maxLines` осознанно и проверяй `fontScale`.
- Даты и время показывай с учётом часового пояса и формата локали; храни время в UTC.

## Контрольный список

- [ ] Подход выбран осознанно, смешение Compose и View точечное.
- [ ] Binding обнуляется в `onDestroyView`, View не удерживается в долгоживущих объектах.
- [ ] Списки используют `DiffUtil` и стабильные ключи, тяжёлая работа не в `onBindViewHolder`.
- [ ] Тёмная тема поддержана через ресурсы и `DayNight`.
- [ ] Макеты проверены на разных размерах окна и ориентациях, ограничения не ломают планшеты.
- [ ] Все строки в ресурсах, формы и плейсхолдеры корректны, RTL и крупный шрифт проверены.
