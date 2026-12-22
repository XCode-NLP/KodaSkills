# Разработка на WPF

Руководство описывает настольные приложения WPF на .NET: MVVM, привязки, команды, шаблоны и ресурсы, работу с потоками, коллекции, жизненный цикл и публикацию.

## Шаг 1. Инвентаризация проекта

Проверь:

- `TargetFramework` вида `netX.0-windows` и `<UseWPF>true</UseWPF>`;
- `<OutputType>WinExe</OutputType>`;
- `App.xaml`/`App.xaml.cs` — `StartupUri`, `OnStartup`, `ShutdownMode`;
- используемый MVVM-подход (CommunityToolkit.Mvvm, Prism, ReactiveUI, собственный);
- структуру ресурсов (`ResourceDictionary`, `MergedDictionaries`, темы);
- настройки публикации, манифест DPI и подпись.

Пример свойств проекта:

```xml
<Project Sdk="Microsoft.NET.Sdk">
  <PropertyGroup>
    <OutputType>WinExe</OutputType>
    <TargetFramework>net10.0-windows</TargetFramework>
    <UseWPF>true</UseWPF>
    <Nullable>enable</Nullable>
    <ImplicitUsings>enable</ImplicitUsings>
  </PropertyGroup>
</Project>
```

TFM бери из проекта: пример выше показывает форму записи, а не обязательную версию.

## Шаг 2. MVVM и разделение ответственности

- View (XAML) отвечает за отображение, ViewModel — за состояние и команды, Model — за данные.
- ViewModel не должен ссылаться на типы `System.Windows.Controls` и управлять окнами напрямую; взаимодействие с UI оформляй через команды, события или сервисы.
- `DataContext` задавай в `App.xaml.cs` или через DI; не создавай ViewModel в конструкторе View без причины.
- Реализуй `INotifyPropertyChanged` в ViewModel. Можно использовать `ObservableObject` из `CommunityToolkit.Mvvm`, `[ObservableProperty]` и `[RelayCommand]` — но только если пакет уже принят в проекте.
- Не смешивай бизнес-логику с обработчиками `Click` в code-behind; code-behind оставляй для чисто визуальных задач.

Пример ViewModel без сторонних пакетов:

```csharp
public sealed class MainViewModel : INotifyPropertyChanged
{
    private string _status = "Готово";

    public string Status
    {
        get => _status;
        set
        {
            if (_status == value)
            {
                return;
            }

            _status = value;
            PropertyChanged?.Invoke(this, new PropertyChangedEventArgs(nameof(Status)));
        }
    }

    public event PropertyChangedEventHandler? PropertyChanged;
}
```

## Шаг 3. Привязки и валидация

- Используй `{Binding Path=..., Mode=..., UpdateSourceTrigger=...}`; для двусторонних привязок явно указывай `Mode=TwoWay` и `UpdateSourceTrigger=PropertyChanged`, если нужно обновление по мере ввода.
- Для форматирования применяй `StringFormat`; для преобразования типов — `IValueConverter`, а не логику в code-behind.
- Для валидации реализуй `INotifyDataErrorInfo` (или `IDataErrorInfo` в старых проектах) и показывай ошибки через стили/шаблоны.
- Обращайся к другим элементам через `ElementName`, к родительским — через `RelativeSource`; не используй хрупкие строковые пути без необходимости.
- Для отладки привязок включай `PresentationTraceSources.TraceLevel=High` и смотри окно вывода.
- Не задавай `DataContext` одновременно в XAML и в коде для одного элемента: это приводит к неожиданной потере привязок.

## Шаг 4. Команды

- Используй `ICommand` для действий пользователя; в ViewModel реализуй команду или применяй `RelayCommand`/`DelegateCommand`.
- Передавай параметр через `CommandParameter` и проверяй его тип.
- Реализуй `CanExecute` и уведомляй об изменении через `CanExecuteChanged`; для асинхронных команд блокируй повторный запуск.
- В асинхронной команде перехватывай исключения и показывай понятное сообщение, а не оставляй необработанную задачу.
- Не вызывай `MessageBox` из ViewModel напрямую: используй сервис диалогов или событие.

## Шаг 5. Шаблоны, стили и ресурсы

- Используй `DataTemplate` для визуализации элементов списков, `ControlTemplate` — для изменения структуры контрола, `Style` и триггеры — для состояний.
- Общие ресурсы выноси в `ResourceDictionary` и подключай через `MergedDictionaries` в `App.xaml`.
- `StaticResource` применяй для ресурсов, известных на этапе загрузки; `DynamicResource` — для тем и ресурсов, которые могут меняться во время работы.
- Не дублируй цвета и размеры по всему XAML: задавай их в ресурсах и темах.
- Следи за временем жизни ресурсов и подписок: `EventSetter`, анимации и таймеры могут удерживать объекты.
- Для локализации используй `.resx` и `ResourceManager` или `xml:lang`/`Language`; не хардкодь строки в разметке, если приложение многоязычное.

## Шаг 6. Потоки и коллекции

- WPF-элементы принадлежат потоку диспетчера; изменять их можно только в этом потоке.
- Проверяй доступ через `Dispatcher.CheckAccess()` и переходи в UI-поток через `Dispatcher.Invoke` или `Dispatcher.BeginInvoke`.
- В обработчиках событий используй `async`/`await`; после `await` продолжение вернётся в UI-поток.
- `ObservableCollection<T>` изменяй в UI-потоке. Если изменения идут из фонового потока, используй `BindingOperations.EnableCollectionSynchronization` и синхронизацию, либо возвращайся в диспетчер.
- Для фильтрации, сортировки и группировки используй `CollectionViewSource`/`ICollectionView`, а не пересоздавай коллекцию вручную.
- Включай виртуализацию для больших списков (`VirtualizingStackPanel`, `IsVirtualizing=true`, `VirtualizationMode=Recycling`) и не привязывай огромные коллекции без неё.
- Для периодических обновлений используй `DispatcherTimer` (UI-поток) или `PeriodicTimer` с переходом в диспетчер.
- Для диалогов и окон из ViewModel используй сервис, который вызывает `ShowDialog` в UI-потоке.

## Шаг 7. Жизненный цикл приложения

- Настрой `OnStartup`/`OnExit` в `App.xaml.cs`; `StartupUri` используй для простых приложений без DI.
- `ShutdownMode` определяй осознанно (`OnLastWindowClose`, `OnMainWindowClose`, `OnExplicitShutdown`).
- Подписывайся на `Loaded`, `Closing`, `Closed` окна; при необходимости отменяй закрытие через `Closing` (`e.Cancel`).
- Освобождай ViewModel и сервисы (`IDisposable`) при закрытии окна; отменяй фоновые задачи.
- Обрабатывай `DispatcherUnhandledException`, `AppDomain.CurrentDomain.UnhandledException` и `TaskScheduler.UnobservedTaskException` (см. [логирование](logging.md)).

## Шаг 8. DPI, публикация и упаковка

- WPF по умолчанию учитывает DPI; для корректной работы на мониторах с разным масштабом включи PerMonitorV2 в манифесте приложения (`app.manifest`, элемент `dpiAwareness` со значением `PerMonitorV2`).
- Используй аппаратно-независимые единицы и не хардкодь пиксельные размеры; проверяй интерфейс при 100%, 150% и 200%.
- Публикация: `dotnet publish -c Release -r win-x64 --self-contained true`; при необходимости `PublishSingleFile=true`.
- Усечение и Native AOT для WPF не применяй; `PublishReadyToRun=true` можно оценить для ускорения запуска.
- Задавай `ApplicationIcon`, `Version`, `AssemblyInformationalVersion`; подписывай сборки сертификатом кода.
- Установщик (MSIX, WiX Toolset, Inno Setup) и автообновление настраиваются отдельными инструментами, а не `dotnet publish`.
- На не-Windows CI задавай `<EnableWindowsTargeting>true</EnableWindowsTargeting>`.
- При миграции с .NET Framework учитывай недоступные технологии (Remoting, CAS, AppDomain) и заменяй устаревший `WebBrowser` на WebView2; подробности — в [руководстве по миграции WPF](https://learn.microsoft.com/dotnet/desktop/wpf/migration/).

## Чек-лист перед сдачей

- [ ] Проект использует `netX.0-windows`, `UseWPF=true` и корректную настройку `App.xaml`.
- [ ] ViewModel не зависит от UI-типов; привязки и команды проверены, ошибки привязок не выводятся в окно вывода.
- [ ] `ObservableCollection<T>` изменяется в UI-потоке или синхронизируется явно.
- [ ] Для больших списков включена виртуализация; фильтрация и сортировка идут через `ICollectionView`.
- [ ] Ресурсы и шаблоны вынесены в `ResourceDictionary`; нет дублирования стилей.
- [ ] Ресурсы освобождаются при закрытии окон; обработчики исключений установлены.
- [ ] Интерфейс проверен при разном DPI; публикация проверена на целевой архитектуре; нет trimming/AOT для WPF.
