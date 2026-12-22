# Разработка на WinForms

Руководство описывает настольные приложения Windows Forms на .NET: настройку проекта, UI-поток, привязку данных, жизненный цикл форм, DPI и публикацию.

## Шаг 1. Инвентаризация проекта

Проверь:

- `TargetFramework` вида `netX.0-windows` и `<UseWindowsForms>true</UseWindowsForms>`;
- `<OutputType>WinExe</OutputType>`;
- свойства `ApplicationHighDpiMode`, `ApplicationDefaultFont`, `ApplicationVisualStyles`;
- точку входа и наличие `ApplicationConfiguration.Initialize()`;
- `.Designer.cs` и `*.resx` — не редактируй сгенерированные файлы вручную без необходимости;
- используемый DI/контейнер и способ создания форм;
- настройки публикации и подписи.

Пример свойств проекта:

```xml
<Project Sdk="Microsoft.NET.Sdk">
  <PropertyGroup>
    <OutputType>WinExe</OutputType>
    <TargetFramework>net10.0-windows</TargetFramework>
    <UseWindowsForms>true</UseWindowsForms>
    <Nullable>enable</Nullable>
    <ImplicitUsings>enable</ImplicitUsings>
    <ApplicationHighDpiMode>PerMonitorV2</ApplicationHighDpiMode>
    <ApplicationVisualStyles>true</ApplicationVisualStyles>
    <ApplicationUseCompatibleTextRendering>false</ApplicationUseCompatibleTextRendering>
  </PropertyGroup>
</Project>
```

TFM бери из проекта: пример выше показывает форму записи, а не обязательную версию.

## Шаг 2. Точка входа и начальная настройка

- Используй сгенерированную настройку `ApplicationConfiguration.Initialize()` вместо ручного вызова `EnableVisualStyles`, `SetCompatibleTextRenderingDefault` и `SetHighDpiMode`.
- Точка входа должна иметь атрибут `[STAThread]`:

```csharp
internal static class Program
{
    [STAThread]
    private static void Main()
    {
        ApplicationConfiguration.Initialize();
        Application.Run(new MainForm());
    }
}
```

- Настройки из проекта (`ApplicationHighDpiMode` и другие) применяются именно через `ApplicationConfiguration.Initialize()`; если заменить его старым кодом, дизайнер форм перестанет их учитывать.
- Подключай обработчики необработанных исключений до `Application.Run` (см. [логирование](logging.md)).
- Тяжёлую инициализацию выполняй после показа формы (`Shown`/`Load`) или в фоне, а не в конструкторе `Program.Main`.

## Шаг 3. UI-поток и многопоточность

- WinForms работает в однопоточной модели: элементы управления можно изменять только из UI-потока.
- Не обращайся к контролам из фоновых потоков — получишь `InvalidOperationException` или повреждение состояния.
- Проверяй необходимость перехода через `InvokeRequired` и используй `Invoke` (синхронно) или `BeginInvoke` (асинхронно):

```csharp
private void ReportProgress(int percent)
{
    if (InvokeRequired)
    {
        BeginInvoke(new Action<int>(ReportProgress), percent);
        return;
    }

    progressBar.Value = percent;
}
```

- В обработчиках событий предпочитай `async`/`await`: после `await` продолжение вернётся в UI-поток благодаря `SynchronizationContext`.
- Для фоновых вычислений используй `Task.Run`; для прогресса — `IProgress<T>`/`Progress<T>`.
- Не вызывай `.Result` и `.Wait()` в UI-потоке.
- Долгие операции должны поддерживать отмену через `CancellationTokenSource`; отменяй и освобождай источник при закрытии формы.
- Для периодических обновлений UI используй `System.Windows.Forms.Timer`; для фоновой периодики — `PeriodicTimer` с отменой.

```csharp
private async void buildButton_Click(object sender, EventArgs e)
{
    buildButton.Enabled = false;
    try
    {
        var report = await _reportService.BuildAsync(_cts.Token);
        statusLabel.Text = $"Готово: {report.Rows} строк";
    }
    catch (OperationCanceledException)
    {
        statusLabel.Text = "Отменено";
    }
    catch (Exception ex)
    {
        _logger.LogError(ex, "Ошибка формирования отчёта");
        MessageBox.Show(this, "Не удалось сформировать отчёт.", "Ошибка",
            MessageBoxButtons.OK, MessageBoxIcon.Error);
    }
    finally
    {
        buildButton.Enabled = true;
    }
}
```

## Шаг 4. Привязка данных

- Используй `BindingSource` и `BindingList<T>` для списков, чтобы изменения отображались в `DataGridView` и других элементах.
- Реализуй `INotifyPropertyChanged` в моделях представления, чтобы изменения свойств обновляли контролы.
- Привязывай контролы через `Control.DataBindings.Add` или дизайнер, а не обновляй текст вручную из каждого обработчика.
- Для больших списков включай виртуализацию (`DataGridView.VirtualMode`, `VirtualizingStackPanel` не относится к WinForms) и не создавай строки для всех данных сразу.
- Не храни бизнес-логику в формах: выноси её в сервисы и модели представления.
- При обновлении списка из фонового потока возвращайся в UI-поток через `Invoke`/`BeginInvoke`.

## Шаг 5. Жизненный цикл форм

- `Load` — подготовка данных перед показом; `Shown` — действия после отображения (например, фокус или анимация).
- `FormClosing` позволяет отменить закрытие (`e.Cancel = true`), например при несохранённых изменениях; `FormClosed` — освобождение ресурсов.
- `Application.ApplicationExit` — завершение работы приложения.
- Не блокируй закрытие длительными операциями; предупреди пользователя и отмените фоновые задачи через `CancellationTokenSource`.
- Освобождай таймеры, подписки, `CancellationTokenSource`, потоки и сервисы в `Dispose(bool)` или при закрытии формы.
- Если форма создаётся через DI, не используй `using` для формы, которой управляет контейнер; освобождай ресурсы в соответствии с временем жизни.

## Шаг 6. DPI и адаптивная вёрстка

- Устанавливай `ApplicationHighDpiMode=PerMonitorV2`, чтобы приложение корректно масштабировалось на мониторах с разным DPI.
- Используй `TableLayoutPanel`, `FlowLayoutPanel`, `Anchor` и `Dock` вместо абсолютных координат и фиксированных размеров.
- Не задавай размеры в пикселях без необходимости; для пересчёта используй `LogicalToDeviceUnits` и `DeviceDpi`.
- Обрабатывай событие `DpiChanged` для форм, если есть кастомная отрисовка.
- Проверяй интерфейс при масштабировании 100%, 150% и 200%, а также при переносе окна между мониторами.
- Задавай `AutoScaleMode` осознанно и не смешивай разные режимы масштабирования в одной форме.
- Проверяй доступность: `AccessibleName`, порядок `TabIndex`, работу с клавиатуры и контрастность.

## Шаг 7. Публикация и упаковка

- Собирай в `Release`: `dotnet publish -c Release -r win-x64 --self-contained true`.
- Выбирай между framework-dependent и self-contained осознанно: self-contained не требует установленного .NET, но больше по размеру.
- Для единого файла используй `PublishSingleFile=true`; усечение и Native AOT для WinForms не применяй (они не поддерживаются).
- Задавай `ApplicationIcon`, `Version`, `AssemblyInformationalVersion`; проверяй метаданные файла после публикации.
- Подписывай исполняемые файлы сертификатом кода, если приложение распространяется вне организации.
- Установщик (MSIX, WiX Toolset, Inno Setup) и автообновление настраиваются отдельными инструментами; не ожидай этих возможностей от `dotnet publish`.
- На не-Windows CI для сборки Windows-целей задавай `<EnableWindowsTargeting>true</EnableWindowsTargeting>`.
- Проверяй запуск опубликованного приложения на чистой машине без SDK.

## Чек-лист перед сдачей

- [ ] Проект использует `netX.0-windows`, `UseWindowsForms=true` и `ApplicationConfiguration.Initialize()`.
- [ ] Все обращения к контролам происходят в UI-потоке; фоновые операции используют `async`/`await`, `Invoke` или `IProgress<T>`.
- [ ] Нет `.Result`/`.Wait()` в UI-потоке; долгие операции поддерживают отмену.
- [ ] Данные привязаны через `BindingSource`/`BindingList<T>`/`INotifyPropertyChanged`, бизнес-логика вынесена из форм.
- [ ] Ресурсы освобождаются при закрытии формы; обработчики исключений установлены.
- [ ] Интерфейс проверен при разном DPI и масштабировании.
- [ ] Публикация проверена на целевой архитектуре; нет trimming/AOT для WinForms.
