# Службы и планировщик заданий

Руководство по управлению службами Windows (`sc.exe`, PowerShell, CIM) и планировщиком заданий (`schtasks`, модуль `ScheduledTasks`): просмотр, создание, настройка, учётные записи, восстановление после сбоев и отладка. Справочники: [sc.exe](https://learn.microsoft.com/windows-server/administration/windows-commands/sc-config), [schtasks](https://learn.microsoft.com/windows-server/administration/windows-commands/schtasks), [ScheduledTasks](https://learn.microsoft.com/powershell/module/scheduledtasks/).

## Шаг 1. Выбери механизм

| Задача | Механизм |
|--------|----------|
| Постоянно работающий фоновый процесс без сеанса пользователя | Служба (`New-Service`, `sc.exe create`) |
| Запуск по расписанию, при загрузке, входе, событии или простое | Планировщик заданий (`schtasks`, `Register-ScheduledTask`) |
| Разовый фоновый процесс из скрипта | `Start-Process`, `Start-Job`, `Start-ThreadJob` |
| Задача, требующая интерактивного сеанса пользователя | Планировщик с `-LogonType Interactive` или `Start-Process` в сеансе пользователя |

Не запускай долгоживущий сервер как задачу планировщика с бесконечным циклом и не делай интерактивную службу: службы работают в Session 0 без доступа к рабочему столу пользователя.

## Службы

### Просмотр и диагностика

```powershell
# PowerShell
Get-Service | Sort-Object Status, DisplayName
Get-Service -Name 'Spooler' | Format-List Name, DisplayName, Status, StartType, CanStop, ServicesDependedOn, DependentServices
Get-Service -Name 'Spooler' -DependentServices
Get-Service -Name 'Spooler' -RequiredServices

# CIM: тип запуска, учётная запись, путь, PID
Get-CimInstance Win32_Service | Where-Object StartMode -eq 'Auto' |
    Select-Object Name, DisplayName, State, StartMode, StartName, ProcessId, PathName
Get-CimInstance Win32_Service -Filter "Name='Spooler'" |
    Select-Object Name, State, StartMode, StartName, PathName, ProcessId, ExitCode
```

```bat
rem sc.exe (из cmd или PowerShell)
sc.exe query
sc.exe query Spooler
sc.exe qc Spooler
sc.exe queryex Spooler
sc.exe enumdepend Spooler
sc.exe sdshow Spooler
```

- `sc.exe qc` показывает тип, тип запуска, путь к исполняемому файлу (`BINARY_PATH_NAME`), учётную запись (`SERVICE_START_NAME`), зависимости и отображаемое имя.
- `sc.exe queryex` дополнительно выводит `PID`, `WIN32_EXIT_CODE`, `SERVICE_EXIT_CODE`, `CHECKPOINT`, `WAIT_HINT`.
- `sc.exe sdshow` выводит дескриптор безопасности службы в формате SDDL (кто может запускать, останавливать и перенастраивать службу). Для изменения используется `sc.exe sdset` — делай это осознанно и с резервной копией.
- Графический интерфейс — `services.msc`. Он показывает зависимости, восстановление, учётную запись и журнал, но для автоматизации используй команды.
- `Get-Service` возвращает объект `ServiceController` (`Status`, `StartType`, `ServicesDependedOn`, `DependentServices`, `CanStop`, `CanPauseAndContinue`); `Get-CimInstance Win32_Service` — свойства WMI/CIM (`StartMode`, `StartName`, `PathName`, `ProcessId`, `ExitCode`).

### Создание и настройка

У `sc.exe` после `=` обязателен пробел: `start= auto`, `binPath= "..."`, `obj= "..."`.

```bat
rem Создание службы (по умолчанию тип запуска demand)
sc.exe create MyService binPath= "C:\Program Files\Vendor\App\service.exe --service" start= demand DisplayName= "Vendor App Service"
sc.exe description MyService "Обработка заданий Vendor App"
sc.exe config MyService start= delayed-auto
sc.exe config MyService depend= Tcpip/EventLog
sc.exe config MyService obj= "NT AUTHORITY\LocalService"

rem Управление
sc.exe start MyService
sc.exe stop MyService
sc.exe pause MyService
sc.exe continue MyService
sc.exe delete MyService
```

```powershell
# PowerShell
New-Service -Name 'MyService' `
    -BinaryPathName '"C:\Program Files\Vendor\App\service.exe" --service' `
    -DisplayName 'Vendor App Service' `
    -Description 'Обработка заданий Vendor App' `
    -StartupType Automatic `
    -DependsOn 'Tcpip', 'EventLog'

Set-Service -Name 'MyService' -StartupType Manual
Set-Service -Name 'MyService' -Description 'Обновлённое описание'
Start-Service -Name 'MyService'
Stop-Service -Name 'MyService' -Force
Restart-Service -Name 'MyService' -Force
```

Правила и замечания:

- Всегда указывай тип запуска явно (`Automatic`, `Manual`, `Disabled`). Для отложенного автоматического запуска в Windows PowerShell 5.1 используй `sc.exe config <имя> start= delayed-auto`: значение `AutomaticDelayedStart` в `Set-Service` появилось только в PowerShell 7.
- `Stop-Service -Force` останавливает и зависимые службы; без `-Force` остановка службы с запущенными зависимостями завершится ошибкой `ERROR_DEPENDENT_SERVICES_RUNNING` (1051).
- Путь в `binPath` с пробелами заключай в кавычки; лучше указывать полный путь и явный аргумент запуска. Уязвимость «неэкранированный путь службы» (unquoted service path) позволяет подложить исполняемый файл в промежуточный каталог — проверяй пути при аудите (см. [безопасность](security.md)).
- Не правь ключ `HKLM\SYSTEM\CurrentControlSet\Services\<имя>` напрямую для изменения конфигурации: используй SCM. Чтение реестра допустимо для диагностики (`Parameters`, `FailureActions`, `DelayedAutostart`).
- После `sc.exe delete` служба помечается к удалению (`ERROR_SERVICE_MARKED_FOR_DELETE`, 1072), если у неё остались открытые дескрипторы; перезагрузка или закрытие держателей завершит удаление.
- Для временного отключения не удаляй службу: `Set-Service -StartupType Disabled` и `Stop-Service`; удаление — только когда решение осознанно.

### Типы запуска и восстановление после сбоя

- Типы запуска: `Automatic` (запуск при загрузке), `Automatic (Delayed Start)` (`delayed-auto`), `Manual`/`demand` (по требованию), `Disabled`, для драйверов — `Boot` и `System`.
- Восстановление после сбоя настраивается через `sc.exe failure` (действия в миллисекундах, период сброса счётчика `reset=` — в секундах):

```bat
sc.exe failure MyService reset= 86400 actions= restart/60000/restart/60000/restart/60000
sc.exe failureflag MyService 1
sc.exe qfailure MyService
```

- Действия: `restart/<задержка>`, `run/<задержка>` (запуск команды из `command=`), `reboot/<задержка>`, `""` (ничего не делать). `failureflag 1` включает действия также для отказов, не приведших к аварийному завершению процесса. Учти, что циклические перезапуски могут замаскировать проблему — смотри журнал.
- В PowerShell нет командлета для настройки восстановления; используй `sc.exe` или CIM-класс `Win32_Service`? Для чтения смотри `Get-CimInstance Win32_Service` (поля восстановления там не все), надёжнее `sc.exe qfailure` и `sc.exe qc`.
- Параметры восстановления также видны в `services.msc` → «Восстановление».

### Учётные записи служб

| Учётная запись | Когда использовать | Ограничения |
|----------------|--------------------|-------------|
| `NT AUTHORITY\LocalSystem` (`SYSTEM`) | Только когда нужны максимальные локальные права (драйверы, системные агенты) | Полный локальный доступ, сетевые ресурсы — от имени компьютера; повышенный риск при компрометации службы |
| `NT AUTHORITY\LocalService` | Минимальные локальные права, сеть не нужна | В сети анонимно; нет прав на большинство локальных ресурсов |
| `NT AUTHORITY\NetworkService` | Нужен доступ к сетевым ресурсам от имени компьютера | Минимальные локальные права; сетевые права — учётная запись компьютера |
| Виртуальная учётная запись `NT SERVICE\<ИмяСлужбы>` | Локальная служба с изолированным SID | Нет пароля, нет сетевых учётных данных, локальный доступ по SID |
| Групповая управляемая учётная запись (gMSA) `DOMAIN\svc$` | Доменная служба с автоматически управляемым паролем | Требует AD и установки `Install-ADServiceAccount` на узле; проверь `Test-ADServiceAccount` |
| Отдельная доменная учётная запись | Нужны конкретные доменные права | Управляй паролем (LAPS/хранилище), выдай только `Logon as a service` (`SeServiceLogonRight`), запрети интерактивный вход |

- Принцип наименьших привилегий: начни с виртуальной учётной записи или gMSA, затем добавляй права на конкретные каталоги/ресурсы. Не запускай пользовательскую службу от `SYSTEM`, если хватает `LocalService`/`NetworkService`.
- Учётной записи службы нужно право «Вход в качестве службы» (`SeServiceLogonRight`), которое выдаётся в `secpol.msc` → «Локальные политики» → «Назначение прав пользователя» или через `secedit`. Права и группы проверяй через `whoami /priv` под этой учётной записью и через аудит назначений прав.
- Пароль учётной записи службы не передавай в командной строке: он попадёт в журнал процессов и историю. Используй `New-Service -Credential (Get-Credential)` или gMSA/виртуальную учётную запись. Если без `sc.exe config ... password=` не обойтись, выполняй вручную и не сохраняй пароль в скриптах.
- Убедись, что учётная запись службы имеет права на чтение и выполнение своего каталога, запись в свои каталоги данных и журналов и не имеет лишних прав на всю систему. Проверь `Get-Acl` на исполняемом файле и каталогах (см. [файлы и права](files-acl.md)).

### Зависимости и события

- Зависимости задаются через `depend= Tcpip/EventLog` (`sc.exe config`) или `-DependsOn` (`New-Service`). SCM запускает зависимости раньше службы и останавливает зависимые службы при остановке.
- Проверка: `Get-Service -Name <имя> -RequiredServices` (от чего зависит) и `-DependentServices` (кто зависит от неё), `Get-CimInstance Win32_DependentService`, `sc.exe enumdepend <имя>`.
- События SCM пишутся в журнал `System`:

```powershell
Get-WinEvent -FilterHashtable @{LogName = 'System'; ProviderName = 'Service Control Manager'} -MaxEvents 50 |
    Select-Object TimeCreated, Id, LevelDisplayName, Message
```

Типичные события: 7000/7001 (служба не запустилась / зависимость), 7009 (превышено время подключения), 7011 (превышено время ответа), 7023/7024 (завершение с ошибкой), 7031/7034 (аварийное завершение, с восстановлением и без), 7045 (установлена новая служба), 7040 (изменён тип запуска).

### Отладка службы

1. Проверь конфигурацию: `sc.exe qc <имя>`, `sc.exe qfailure <имя>`, `sc.exe sdshow <имя>`, путь и права на исполняемый файл (`Get-Acl`), учётную запись (`StartName`), зависимости.
2. Посмотри статус и PID: `sc.exe queryex <имя>`, `Get-CimInstance Win32_Service -Filter "Name='<имя>'" | Select ProcessId`. Если служба не запускается, проверь `WIN32_EXIT_CODE` и журнал `System`.
3. Проверь события 7000–7045 и журнал приложения (`Application`) — многие службы пишут свои ошибки туда.
4. Запусти исполняемый файл службы из консоли с тем же аргументом (многие службы поддерживают режим консоли или показывают ошибку до подключения к SCM). Если приложение написано на .NET, для управляемого кода добавь логирование в `OnStart`/`OnStop` или запусти как консольное приложение.
5. Для зависаний сними дамп процесса (`procdump -ma <pid>`, см. [диагностику и производительность](diagnostics-performance.md)) и посмотри стеки потоков в WinDbg.
6. Если служба не стартует из-за прав, проверь `SeServiceLogonRight`, `SeChangeNotifyPrivilege`, доступ к сетевым ресурсам и профилю, а также блокировку файлов антивирусом. Убедись, что служба сообщает статус в SCM (`SetServiceStatus`), иначе SCM посчитает её зависшей.

## Планировщик заданий

### `schtasks.exe`

```bat
rem Просмотр
schtasks /query /tn "\Vendor\NightlyBackup" /v /fo LIST
schtasks /query /fo TABLE /tn "\Vendor\*"

rem Создание: ежедневно в 03:00 от SYSTEM с максимальными правами
schtasks /create /tn "\Vendor\NightlyBackup" /tr "\"C:\Program Files\Vendor\backup.exe\" --quiet" ^
    /sc DAILY /st 03:00 /ru "NT AUTHORITY\SYSTEM" /rl HIGHEST /f

rem Другие расписания
schtasks /create /tn "\Vendor\OnStart" /tr "C:\Vendor\start.cmd" /sc ONSTART /ru "NT AUTHORITY\SYSTEM" /delay 0001:00 /f
schtasks /create /tn "\Vendor\OnLogon" /tr "C:\Vendor\agent.exe" /sc ONLOGON /ru "DOMAIN\User" /it /f
schtasks /create /tn "\Vendor\Every5Min" /tr "C:\Vendor\check.exe" /sc MINUTE /mo 5 /ru "NT AUTHORITY\SYSTEM" /f
schtasks /create /tn "\Vendor\OnEvent" /tr "C:\Vendor\react.exe" /sc ONEVENT /ec System /mo "*[System[(Level=2)]]" /ru "NT AUTHORITY\SYSTEM" /f

rem Управление
schtasks /run /tn "\Vendor\NightlyBackup"
schtasks /end /tn "\Vendor\NightlyBackup"
schtasks /change /tn "\Vendor\NightlyBackup" /tr "C:\Vendor\backup.exe --quiet"
schtasks /delete /tn "\Vendor\NightlyBackup" /f

rem Экспорт и импорт XML
schtasks /query /tn "\Vendor\NightlyBackup" /xml > C:\Backup\NightlyBackup.xml
schtasks /create /tn "\Vendor\NightlyBackup2" /xml C:\Backup\NightlyBackup.xml
```

- `/ru` задаёт учётную запись (`SYSTEM`, `"NT AUTHORITY\SYSTEM"`, доменный пользователь), `/rl HIGHEST` — максимальный уровень выполнения (повышенные права), `/rp` — пароль (не передавай в командной строке, используй интерактивный ввод или PowerShell с `Get-Credential`).
- `/it` означает «выполнять только когда пользователь вошёл в систему»; без него задача с сохранённым паролем может выполняться без сеанса пользователя.
- `/sc` — расписание: `ONCE`, `MINUTE`, `HOURLY`, `DAILY`, `WEEKLY`, `MONTHLY`, `ONSTART`, `ONLOGON`, `ONEVENT`; для `ONEVENT` укажи `/ec` (журнал) и `/mo` (XPath-запрос).
- `/delay` (для `ONSTART`/`ONLOGON`/`ONCE`) задаёт задержку в формате `hhhh:mm`; `/z` удаляет задачу после последнего запуска; `/f` перезаписывает существующую задачу.
- Определения задач хранятся в `C:\Windows\System32\Tasks\<путь>` и в `HKLM\SOFTWARE\Microsoft\Windows NT\CurrentVersion\Schedule\TaskCache`. Не редактируй их напрямую: используй `schtasks` или `Register-ScheduledTask`.

### Модуль `ScheduledTasks`

```powershell
$action = New-ScheduledTaskAction -Execute 'C:\Program Files\Vendor\backup.exe' `
    -Argument '--quiet' -WorkingDirectory 'C:\Program Files\Vendor'

$trigger = New-ScheduledTaskTrigger -Daily -At '03:00'

$principal = New-ScheduledTaskPrincipal -UserId 'NT AUTHORITY\SYSTEM' `
    -LogonType ServiceAccount -RunLevel Highest

$settings = New-ScheduledTaskSettingsSet `
    -AllowStartIfOnBatteries `
    -DontStopIfGoingOnBatteries `
    -StartWhenAvailable `
    -MultipleInstances IgnoreNew `
    -ExecutionTimeLimit (New-TimeSpan -Hours 1) `
    -RestartCount 3 `
    -RestartInterval (New-TimeSpan -Minutes 1)

$task = New-ScheduledTask -Action $action -Trigger $trigger -Principal $principal `
    -Settings $settings -Description 'Ночная резервная копия Vendor App'

Register-ScheduledTask -TaskName 'NightlyBackup' -TaskPath '\Vendor\' -InputObject $task -Force

# Проверка и управление
Get-ScheduledTask -TaskPath '\Vendor\' | Select-Object TaskName, State
Get-ScheduledTask -TaskName 'NightlyBackup' -TaskPath '\Vendor\' | Select-Object -ExpandProperty Triggers
Get-ScheduledTaskInfo -TaskName 'NightlyBackup' -TaskPath '\Vendor\' |
    Select-Object LastRunTime, LastTaskResult, NextRunTime, NumberOfMissedRuns
Start-ScheduledTask -TaskName 'NightlyBackup' -TaskPath '\Vendor\'
Enable-ScheduledTask -TaskName 'NightlyBackup' -TaskPath '\Vendor\'
Disable-ScheduledTask -TaskName 'NightlyBackup' -TaskPath '\Vendor\'
Unregister-ScheduledTask -TaskName 'NightlyBackup' -TaskPath '\Vendor\' -Confirm:$false
```

- **Действие** (`New-ScheduledTaskAction`): `-Execute`, `-Argument`, `-WorkingDirectory`. Задавай полный путь и рабочую директорию явно; несколько действий можно объединить в массиве `-Action`.
- **Триггер** (`New-ScheduledTaskTrigger`): `-Once -At`, `-Daily -At` (`-DaysInterval`), `-Weekly -At -DaysOfWeek` (`-WeeksInterval`), `-AtStartup`, `-AtLogOn` (`-User`), `-OnIdle`. Для события используй `schtasks /sc ONEVENT`, XML-экспорт или CIM-класс `MSFT_TaskEventTrigger` — у командлета нет простого параметра для события. Повторение для календарного триггера задаётся свойствами `RepetitionInterval`/`RepetitionDuration` (или XML).
- **Принципал** (`New-ScheduledTaskPrincipal`): `-UserId`, `-LogonType` (`Password`, `S4U`, `Interactive`, `ServiceAccount`, `Group`, `InteractiveOrPassword`, `None`), `-RunLevel` (`Limited`, `Highest`). Для `SYSTEM`/`LocalService`/`NetworkService` используй `-LogonType ServiceAccount`. `S4U` не хранит пароль, но не даёт сетевых учётных данных для удалённых ресурсов. `Interactive` выполняется только в сеансе пользователя.
- **Параметры** (`New-ScheduledTaskSettingsSet`): условия питания (`-AllowStartIfOnBatteries`, `-DontStopIfGoingOnBatteries`), `-StartWhenAvailable` (запустить после пропущенного расписания), `-MultipleInstances` (`IgnoreNew`, `Queue`, `Parallel`, `StopExisting`), `-ExecutionTimeLimit`, `-RestartCount`/`-RestartInterval`, `-RunOnlyIfNetworkAvailable`, `-RunOnlyIfIdle`, `-WakeToRun`, `-Hidden`, `-Priority`.
- **Регистрация** (`Register-ScheduledTask`): `-TaskName`, `-TaskPath` (с ведущим `\`), `-InputObject` или `-Action`/`-Trigger`/`-Principal`/`-Settings` напрямую, `-User`/`-Password` (для `Password`-принципала), `-Force`. Проверка прав: запись в `\Vendor\` обычно требует прав администратора.
- Условия и дополнительные настройки, недоступные в командлете (например, «запускать только при простое», «сеть»), задаются в XML: `Export-ScheduledTask -TaskName ... -TaskPath ...`, правка и `Register-ScheduledTask -Xml (Get-Content task.xml -Raw) -TaskName ... -Force`.
- `LastTaskResult` в `Get-ScheduledTaskInfo`: `0` — успех, `0x41301` — задача выполняется, `0x41303` — ещё не запускалась, `0x41306` — остановлена пользователем, `0x8004131F` — экземпляр уже запущен; остальные значения обычно являются HRESULT/Win32-кодом ошибки.

### Запуск от SYSTEM и минимальные привилегии

- `NT AUTHORITY\SYSTEM` (`-LogonType ServiceAccount -RunLevel Highest` или `schtasks /ru "NT AUTHORITY\SYSTEM"`) даёт полные локальные права и сетевую идентичность компьютера. Используй SYSTEM только когда иначе нельзя (например, задача обслуживания системы).
- Для прикладных задач предпочтительны:
  - выделенная учётная запись с минимальными правами (`Password`-принципал с паролем в Credential Manager/секретном хранилище, не в аргументах);
  - `S4U` для локальных задач без доступа к сети;
  - `Interactive` для задач в сеансе пользователя.
- Каталоги, из которых запускаются задача и её скрипты, должны быть защищены от записи обычными пользователями: иначе те же права SYSTEM позволят подменить исполняемый файл. Проверь `Get-Acl` и отсутствие наследуемых прав `Users: Modify` на `C:\Program Files\Vendor` и подкаталогах.
- Не передавай секреты в аргументах задачи: они видны в `schtasks /query /v`, XML-определении и журнале процессов. Используй DPAPI/Credential Manager/SecretManagement или управляемую идентичность.
- Ограничивай время выполнения (`-ExecutionTimeLimit`), число экземпляров (`-MultipleInstances IgnoreNew`), поведение при пропуске (`-StartWhenAvailable`), добавь логирование и уведомление о сбое. Для PowerShell-скриптов подписывай файлы и указывай `-NoProfile -NonInteractive` в аргументах `powershell.exe`/`pwsh.exe`.

### Отладка задач

1. Проверь состояние и результат: `Get-ScheduledTask -TaskName ... -TaskPath ... | Format-List *`, `Get-ScheduledTaskInfo ... | Format-List *`, `schtasks /query /tn "\Vendor\Task" /v /fo LIST`.
2. Убедись, что задача и триггер включены (`State`, `Triggers.Enabled`), принципал и уровень выполнения соответствуют требованиям, условия питания и сети не блокируют запуск, а «выполнять только при входе пользователя» не мешает фоновому запуску.
3. Включи и посмотри журнал планировщика:

```powershell
wevtutil sl Microsoft-Windows-TaskScheduler/Operational /e:true
Get-WinEvent -LogName 'Microsoft-Windows-TaskScheduler/Operational' -MaxEvents 100 |
    Select-Object TimeCreated, Id, LevelDisplayName, Message
```

4. В интерфейсе `taskschd.msc` открой задачу и вкладку «Журнал»; экспортируй XML (`Export-ScheduledTask`) и проверь пути, аргументы, рабочую директорию и quoting.
5. Проверь вручную тот же исполняемый файл под той же учётной записью и с теми же аргументами/рабочей директорией; для PowerShell-скриптов проверь политику выполнения, `-NoProfile`, права на чтение скрипта и модулей, наличие `$PSScriptRoot` и абсолютные пути.
6. Проверь права на исполняемый файл и каталоги (`Get-Acl`), журнал `Application` и журналы приложения, а также события безопасности (например, 4688 — создание процесса, 4625 — неудачный вход) и события Defender, если запуск блокируется.

## Фоновые запуски из PowerShell

```powershell
# Запуск процесса без ожидания, с перенаправлением потоков
$p = Start-Process -FilePath 'C:\Program Files\Vendor\app.exe' `
    -ArgumentList '--quiet' -WorkingDirectory 'C:\Program Files\Vendor' `
    -WindowStyle Hidden -PassThru `
    -RedirectStandardOutput 'C:\Logs\app.out.log' -RedirectStandardError 'C:\Logs\app.err.log'
$p.WaitForExit(30000)
$p.ExitCode

# Повышение прав (UAC)
Start-Process -FilePath 'powershell.exe' -Verb RunAs `
    -ArgumentList '-NoProfile', '-File', 'C:\Scripts\setup.ps1'

# Фоновое задание PowerShell
$job = Start-Job -ScriptBlock { Get-Process | Sort-Object CPU -Descending | Select-Object -First 5 }
Wait-Job $job | Out-Null
Receive-Job $job -Keep
Remove-Job $job
```

- `Start-Process -PassThru` возвращает объект `Process` с `Id`, `ExitCode` (после `WaitForExit`), `HasExited`. `-Wait` ждёт завершения, но не ограничивает время ожидания — используй `WaitForExit(мс)`.
- `-Verb RunAs` показывает запрос UAC и запускает процесс с повышенными правами; в неинтерактивном сценарии это не сработает. Для запуска от другого пользователя есть `-Credential` (нужна служба Secondary Logon).
- `Start-Job` создаёт отдельный процесс PowerShell и сериализует результат; `Start-ThreadJob` (модуль `ThreadJob`, доступен в PowerShell 7 и устанавливается в 5.1) работает в потоках текущего процесса и быстрее для задач с общими данными. `Get-Job`, `Wait-Job`, `Stop-Job`, `Receive-Job`, `Remove-Job` управляют заданиями.
- Для долгоживущего фонового процесса вне сеанса пользователя используй службу, а не `Start-Job`: задание живёт столько же, сколько процесс PowerShell.

## Чек-лист

- [ ] Выбран правильный механизм: служба для постоянного процесса, задача для расписания/триггера, процесс или задание для разового запуска.
- [ ] Служба создана и настроена через SCM (`sc.exe`/`New-Service`), путь и аргументы экранированы, тип запуска и восстановление заданы явно.
- [ ] Учётная запись службы или задачи выбрана по принципу наименьших привилегий, пароль не хранится в командной строке и скриптах.
- [ ] Для задачи заданы действие, триггер, принципал, параметры питания/повторов/времени выполнения и рабочая директория.
- [ ] Каталоги и скрипты защищены от записи непривилегированными пользователями.
- [ ] Проверены журналы (`System`, `Application`, `Microsoft-Windows-TaskScheduler/Operational`), результат запуска и откат изменений.
