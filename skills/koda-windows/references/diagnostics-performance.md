# Диагностика и производительность

Руководство по поиску причин медленной загрузки, зависаний, высокой нагрузки, сбоев приложений и BSOD, а также по обслуживанию Windows: обновления, `DISM`, `sfc`, `chkdsk`, восстановление системы и резервные копии. Документация: [Windows Performance](https://learn.microsoft.com/windows-hardware/test/weg/), [DISM](https://learn.microsoft.com/windows-server/administration/windows-commands/dism), [sfc](https://learn.microsoft.com/windows-server/administration/windows-commands/sfc), [chkdsk](https://learn.microsoft.com/windows-server/administration/windows-commands/chkdsk), [Get-WindowsUpdateLog](https://learn.microsoft.com/powershell/module/windowsupdate/get-windowsupdatelog).

## Шаг 1. Собери общую картину

```powershell
# Версия и время работы
Get-CimInstance Win32_OperatingSystem | Select-Object Caption, Version, BuildNumber, LastBootUpTime, FreePhysicalMemory, TotalVisibleMemorySize
Get-CimInstance Win32_Processor | Select-Object Name, LoadPercentage, NumberOfLogicalProcessors
Get-CimInstance Win32_LogicalDisk -Filter "DriveType=3" | Select-Object DeviceID, @{n='FreeGB';e={[math]::Round($_.FreeSpace/1GB,2)}}, @{n='SizeGB';e={[math]::Round($_.Size/1GB,2)}}
Get-PhysicalDisk | Select-Object FriendlyName, MediaType, HealthStatus, OperationalStatus, Size

# События загрузки и аварийных выключений
Get-WinEvent -FilterHashtable @{ LogName = 'System'; Id = 41, 1001, 6005, 6006, 6008, 6013 } -MaxEvents 50 |
    Select-Object TimeCreated, Id, ProviderName, Message
```

- Сверяй время последней загрузки (`LastBootUpTime`) с ожидаемым временем работы; события 41 (Kernel-Power), 1001 (BugCheck), 6008 (неожиданное завершение) указывают на аварийные перезагрузки.
- Проверь свободное место на системном диске (менее 10–15% или несколько гигабайт — частая причина проблем с обновлениями, дампами и свопом), состояние диска (`HealthStatus`), объём памяти и нагрузку.
- `Get-PhysicalDisk` показывает тип носителя (SSD/HDD), состояние здоровья и размер; `Get-StorageReliabilityCounter` — счётчики надёжности (ошибки чтения/записи, температура, износ) для поддерживаемых дисков; `Get-CimInstance Win32_DiskDrive` — модель, интерфейс и статус накопителя.
- Зафиксируй исходную картину до изменений: версия Windows, список процессов и счётчиков, события за нужный период. Это поможет доказать эффект правок.

## Шаг 2. Медленный старт и автозагрузка

```powershell
# Элементы автозагрузки из реестра и общих папок
Get-CimInstance Win32_StartupCommand | Select-Object Name, Command, Location, User

# Ключи Run/RunOnce (64- и 32-битные представления)
$runKeys = @(
    'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Run',
    'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\RunOnce',
    'HKLM:\SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\Run',
    'HKLM:\SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\RunOnce',
    'HKCU:\SOFTWARE\Microsoft\Windows\CurrentVersion\Run',
    'HKCU:\SOFTWARE\Microsoft\Windows\CurrentVersion\RunOnce'
)
foreach ($key in $runKeys) {
    if (Test-Path $key) {
        (Get-ItemProperty $key).PSObject.Properties |
            Where-Object Name -notmatch '^PS' |
            Select-Object @{n='Key';e={$key}}, Name, Value
    }
}

# Папки автозагрузки
[Environment]::GetFolderPath('Startup')
[Environment]::GetFolderPath('CommonStartup')
Get-ChildItem -LiteralPath ([Environment]::GetFolderPath('Startup')), ([Environment]::GetFolderPath('CommonStartup')) -Force -ErrorAction SilentlyContinue

# Службы с автоматическим запуском
Get-CimInstance Win32_Service -Filter "StartMode='Auto'" |
    Select-Object Name, DisplayName, State, StartName, PathName

# Задачи с триггерами входа/загрузки
Get-ScheduledTask | Where-Object {
    $_.Triggers | Where-Object { $_.CimClass.CimClassName -in 'MSFT_TaskBootTrigger', 'MSFT_TaskLogonTrigger' }
} | Select-Object TaskPath, TaskName, State

# Журнал диагностики производительности загрузки
Get-WinEvent -LogName 'Microsoft-Windows-Diagnostics-Performance/Operational' -MaxEvents 50 |
    Select-Object TimeCreated, Id, LevelDisplayName, Message
```

- **Автозагрузка** включает: ключи `Run`/`RunOnce` (HKLM, HKCU и 32-битное представление), папки автозагрузки пользователя и общие, задачи планировщика (при входе/загрузке), службы `Auto`/`Delayed-Auto`, драйверы, а также менее очевидные места (расширения оболочки, WMI-подписки, `AppInit_DLLs`, `Image File Execution Options`). Для полного обзора используй Autoruns (Sysinternals) и проверяй разделы по [безопасности](security.md).
- `Win32_StartupCommand` не показывает всё: он объединяет классические ключи и папки автозагрузки, но не задачи и службы. Сверяй с `Get-ScheduledTask` и `Get-CimInstance Win32_Service`.
- Журнал `Microsoft-Windows-Diagnostics-Performance/Operational` показывает деградацию загрузки: события 100 (общая загрузка), 101 (приложение), 102 (драйвер), 103 (служба), 109 (устройство). Если журнал отключён, включи: `wevtutil sl Microsoft-Windows-Diagnostics-Performance/Operational /e:true`. Читай описание и свойства события (`$event.Properties`, `$event.ToXml()`), чтобы увидеть конкретное имя и время.
- Дополнительно: `msinfo32` (сведения о системе), `Event Viewer` → «Журналы Windows» → «Система», события 6005/6006/6008/41/1001; `Task Manager` → «Автозагрузка» (там же состояние «Включено/Отключено»); параметры Windows → «Приложения» → «Автозагрузка».
- Действия: отключай автозагрузку точечно, а не массово; для служб переводи в `Manual` только после проверки зависимостей; для задач отключай (`Disable-ScheduledTask`) вместо удаления; фиксируй изменения и проверяй время загрузки до/после (события 100).
- Для глубокого анализа загрузки используй Process Monitor с включённым `Options → Enable Boot Logging` (после перезагрузки собери журнал, затем отключи boot logging), Windows Performance Recorder (`wpr`) и Windows Performance Analyzer (`wpa`) из Windows ADK.

## Шаг 3. Разберись с процессами: Process Explorer и Process Monitor

- **Process Explorer** (`procexp.exe`/`procexp64.exe`, Sysinternals) — замена диспетчера задач: дерево процессов, ЦП, приватная память, рабочий набор, дескрипторы, потоки, загруженные DLL, вкладки `.NET`/GPU, проверка подписей (Options → Verify Image Signatures), VirusTotal, поиск дескриптора (Ctrl+F), свойства процесса (Command Line, Environment, Security, Strings). Запускай от администратора для полного доступа; используй «Replace Task Manager» только на тестовой машине.
- **Process Monitor** (`procmon.exe`, Sysinternals) — трассировка файловой системы, реестра, процессов/потоков, сети и профилирования в реальном времени. Объём событий огромен: сначала задай фильтр (`Filter → Filter...`: `Process Name is app.exe`, `Path contains ...`, `Operation is CreateFile`, `Result is ACCESS DENIED`), отключи лишние категории, используй `Tools → File Summary`/`Process Tree`, backing file (`File → Backing Files`), затем останови захват.
- Типичные сценарии: приложение не находит файл или ключ реестра (фильтр по `NAME NOT FOUND`/`PATH NOT FOUND`), отказ доступа (`ACCESS DENIED`), зависание на сетевом ресурсе (долгие операции), поиск держателя файла, анализ установки/запуска.
- Командная строка: `procmon /AcceptEula /Quiet /Minimized` (запуск без мастера), `procmon /Terminate` (остановить запущенный экземпляр), `procmon /BackingFile C:\Temp\procmon.pml`; `procexp /AcceptEula`. Проверь актуальные ключи через `/?`.
- Для зависшего процесса сними дампы потоков (Process Explorer → Properties → Threads или дамп памяти, см. ниже) и посмотри стеки; для управляемого кода используй `dotnet-dump`/`dotnet-stack` (навык `koda-dotnet`).

## Шаг 4. Сними дампы памяти

```bat
rem ProcDump (Sysinternals): полный дамп при необработанном исключении, до 3 штук, с ожиданием запуска
procdump.exe -accepteula -ma -e 1 -n 3 -w app.exe C:\Dumps

rem Дамп уже запущенного процесса по PID
procdump.exe -accepteula -ma 1234 C:\Dumps\app-1234.dmp

rem Дамп по завершении процесса
procdump.exe -accepteula -ma -t app.exe C:\Dumps
```

- `procdump -ma` — полный дамп памяти (`MiniDumpWithFullMemory`); `-e` — дамп при необработанном исключении, `-e 1` — также при исключениях первого шанса; `-n <число>` — количество дампов; `-w` — ждать запуска процесса; `-t` — дамп при завершении; `-accepteula` — принять лицензию без запроса. Требуются права администратора для чужих процессов; защищённые процессы (PPL) дампить нельзя.
- Диспетчер задач → вкладка «Подробности» → правый клик по процессу → «Создать файл дампа». Файл появляется в `%TEMP%` или в указанном каталоге; это дамп пользовательского режима.
- Автоматические дампы при сбоях: `%LOCALAPPDATA%\CrashDumps`; настройка WER LocalDumps в реестре `HKLM\SOFTWARE\Microsoft\Windows\Windows Error Reporting\LocalDumps` (`DumpFolder`, `DumpCount`, `DumpType`: `0` — мини-дамп, `1` — полный, `2` — пользовательский). Учти объём дампов и права на каталог.
- Создание дампа из кода: `MiniDumpWriteDump` из `DbgHelp.dll` (пример — в [assets/pinvoke-examples.cs](../assets/pinvoke-examples.cs)). Тип `MiniDumpWithFullMemory` = `2`, `MiniDumpNormal` = `0`. Для процесса нужны права `PROCESS_QUERY_INFORMATION | PROCESS_VM_READ` (и `SeDebugPrivilege` для чужих процессов).
- Для .NET-приложений используй `dotnet-dump collect -p <pid>` (управляемый дамп), `dotnet-gcdump`, `dotnet-counters`, `dotnet-trace`; анализ — `dotnet-dump analyze`, `dotnet-stack` (см. навык `koda-dotnet`).
- Анализ нативных дампов: WinDbg (`WinDbg Preview` из Microsoft Store или Debugging Tools for Windows из SDK), команды `.symfix`, `.reload`, `!analyze -v`, `lm t n`, `kv`, `!process`, `!thread`, `!handle`. Настрой путь к символам `srv*C:\Symbols*https://msdl.microsoft.com/download/symbols`. `kd -z dump.dmp` — консольный вариант.
- Перед передачей дампов третьим лицам проверь, что в памяти нет секретов и персональных данных.

## Шаг 5. Разбери ошибки приложений, коды ошибок и BSOD

### Ошибки приложений и коды

```powershell
# Сбои приложений и WER
Get-WinEvent -FilterHashtable @{ LogName = 'Application'; ProviderName = 'Application Error', 'Windows Error Reporting' } -MaxEvents 50 |
    Select-Object TimeCreated, Id, ProviderName, Message
Get-WinEvent -FilterHashtable @{ LogName = 'Application'; Level = 2 } -MaxEvents 50

# Расшифровка кода ошибки
net helpmsg 5
[ComponentModel.Win32Exception]::new(5).Message
[Runtime.InteropServices.Marshal]::GetExceptionForHR(0x80070005).Message
```

- События `Application Error` (1000) и `Windows Error Reporting` (1001) содержат имя модуля, код исключения и смещение; событие `1026` (.NET Runtime) — текст исключения управляемого приложения. Смотри также журналы самого приложения (`Application`, собственные файлы журналов).
- Коды Win32 расшифровываются через `net helpmsg <код>`, `Win32Exception`, `FormatMessageW`; HRESULT — через `Marshal.GetExceptionForHR`, `certutil -error`? (для ошибок сертификатов), документацию и [System Error Codes](https://learn.microsoft.com/windows/win32/debug/system-error-codes). `NTSTATUS` — через `ntstatus.h` и документацию.
- Для PowerShell-скриптов: `Get-Error` (PowerShell 7), `$Error[0]`, `$_.Exception.InnerException`, `$_.ScriptStackTrace`; для внешних программ — `$LASTEXITCODE` и `$?`.

### BSOD (синий экран)

```powershell
# Где и какие дампы настроены
Get-CimInstance Win32_OSRecoveryConfiguration |
    Select-Object DebugInfoType, DebugFilePath, MiniDumpDirectory, AutoReboot, OverwriteExistingDebugFile

# События BSOD
Get-WinEvent -FilterHashtable @{ LogName = 'System'; Id = 41, 1001, 6008 } -MaxEvents 20 |
    Select-Object TimeCreated, Id, ProviderName, Message

# Файлы дампов
Get-ChildItem -LiteralPath "$env:SystemRoot\Minidump" -ErrorAction SilentlyContinue
Get-Item -LiteralPath "$env:SystemRoot\MEMORY.DMP" -ErrorAction SilentlyContinue
```

- `DebugInfoType` в `Win32_OSRecoveryConfiguration`: `0` — нет дампа, `1` — полный, `2` — дамп ядра, `3` — малый (mini), `7` — автоматический. Настройка — «Свойства системы → Дополнительно → Загрузка и восстановление».
- Малые дампы лежат в `%SystemRoot%\Minidump\*.dmp`, полный/ядерный — в `%SystemRoot%\MEMORY.DMP` (или по `DebugFilePath`). Событие 1001 (BugCheck) содержит код `0x000000XX` и параметры; событие 41 (Kernel-Power) фиксирует факт неожиданного выключения без кода.
- Типичные коды BugCheck (не являются диагнозом — смотри дамп и контекст): `0x0000000A` IRQL_NOT_LESS_OR_EQUAL, `0x0000001E` KMODE_EXCEPTION_NOT_HANDLED, `0x0000003B` SYSTEM_SERVICE_EXCEPTION, `0x00000050` PAGE_FAULT_IN_NONPAGED_AREA, `0x0000007B` INACCESSIBLE_BOOT_DEVICE, `0x0000007E` SYSTEM_THREAD_EXCEPTION_NOT_HANDLED, `0x0000009F` DRIVER_POWER_STATE_FAILURE, `0x000000D1` DRIVER_IRQL_NOT_LESS_OR_EQUAL, `0x000000EF` CRITICAL_PROCESS_DIED, `0x000000F4` CRITICAL_OBJECT_TERMINATION, `0x00000124` WHEA_UNCORRECTABLE_ERROR, `0x00000133` DPC_WATCHDOG_VIOLATION, `0xC000021A` STATUS_SYSTEM_PROCESS_TERMINATED.
- Анализ: BlueScreenView (NirSoft) показывает код и подозрительные драйверы; WinDbg — `!analyze -v`, `lm t n`, `kv` (нужны символы Microsoft); `WhoCrashed` — альтернатива. Обновляй драйверы, прошивки и BIOS/UEFI, отключай разгон и XMP, проверяй память (`mdsched.exe` — средство диагностики памяти Windows), диск (`chkdsk /r`), файловую систему (`sfc`, `DISM`), температуры и питание.
- `Driver Verifier` (`verifier.exe`) помогает выявить проблемный драйвер, но может вызвать циклическую перезагрузку. Включай только для конкретных драйверов, имея план восстановления (WinRE/точка восстановления); `verifier /querysettings`, `verifier /reset`.
- Загрузка в безопасном режиме или WinRE: `shutdown /r /o /t 0` → «Диагностика» → «Дополнительные параметры»; `reagentc /info` показывает статус WinRE, `reagentc /boottore` — перезагрузку в WinRE. `bcdedit` и `bootrec` (в WinRE) используй с осторожностью и резервной копией BCD (`bcdedit /export`).

## Шаг 6. Обновления Windows, `DISM`, `sfc`, `chkdsk`

```powershell
# Установленные исправления
Get-HotFix | Sort-Object InstalledOn -Descending | Select-Object -First 20
Get-CimInstance Win32_QuickFixEngineering | Sort-Object InstalledOn -Descending | Select-Object HotFixID, Description, InstalledOn

# Пакеты и компоненты (нужны права администратора)
Get-WindowsPackage -Online | Where-Object PackageState -eq 'Installed' | Select-Object PackageName, ReleaseType
Get-WindowsOptionalFeature -Online | Where-Object State -eq 'Enabled'
Get-WindowsCapability -Online | Where-Object State -eq 'Installed'

# Журнал Windows Update
Get-WinEvent -FilterHashtable @{ LogName = 'Microsoft-Windows-WindowsUpdateClient/Operational' } -MaxEvents 50 |
    Select-Object TimeCreated, Id, LevelDisplayName, Message
Get-WindowsUpdateLog -LogPath C:\Temp\WindowsUpdate.log
```

```bat
rem Проверка и восстановление компонентного хранилища (от администратора)
DISM /Online /Cleanup-Image /CheckHealth
DISM /Online /Cleanup-Image /ScanHealth
DISM /Online /Cleanup-Image /RestoreHealth
DISM /Online /Cleanup-Image /RestoreHealth /Source:WIM:D:\sources\install.wim:1 /LimitAccess

rem Проверка и восстановление системных файлов
sfc /verifyonly
sfc /scannow
sfc /scanfile=C:\Windows\System32\kernel32.dll

rem Очистка компонентного хранилища (делай осознанно)
DISM /Online /Cleanup-Image /AnalyzeComponentStore
DISM /Online /Cleanup-Image /StartComponentCleanup

rem Диск
chkdsk C:
chkdsk C: /scan
chkdsk C: /spotfix
chkdsk C: /f
chkdsk C: /r
fsutil dirty query C:
```

- `Get-WindowsUpdateLog` объединяет ETL-файлы из `C:\Windows\Logs\WindowsUpdate` в читаемый `WindowsUpdate.log` (по умолчанию на рабочем столе). Параметры: `-ETLPath` (каталог или файлы), `-LogPath` (куда записать итоговый журнал), `-ProcessingType CSV|XML`, `-ForceFlush` (сбрасывает трассировки, останавливая службы обновления; нужны права администратора), `-IncludeAllLogs` (декодирует также журналы USO и UX в папку на рабочем столе). Для Windows 10 1709+ сервер символов не требуется.
- `DISM /Online /Cleanup-Image /CheckHealth` быстро проверяет, помечено ли компонентное хранилище (WinSxS) как повреждённое; `ScanHealth` выполняет более полную проверку; `RestoreHealth` восстанавливает из Windows Update или из указанного источника (`/Source:WIM:<путь>:<индекс>` или `/Source:<путь>\sources\sxs` с `/LimitAccess` для работы без сети). Журналы: `%SystemRoot%\Logs\CBS\CBS.log` и `%SystemRoot%\Logs\DISM\dism.log`.
- Рекомендуемый порядок при повреждении системы: `DISM /Online /Cleanup-Image /RestoreHealth`, затем `sfc /scannow` (sfc берёт файлы из компонентного хранилища). Обе команды требуют прав администратора; `RestoreHealth` может занять время и обращаться к Windows Update.
- `sfc /scannow` проверяет защищённые системные файлы и заменяет повреждённые копиями из компонентного хранилища. `sfc /verifyonly` только проверяет; `/scanfile` — один файл. Результаты пишутся в `CBS.log` (искать `[SR]`). Из WinRE без загрузки Windows: `sfc /offbootdir=C:\ /offwindir=C:\Windows`.
- `chkdsk C:` — только чтение; `/scan` — онлайн-проверка (Windows 8/Server 2012+), `/spotfix` — онлайн-исправление точечных проблем, `/f` — исправление (системный том блокируется или проверка назначается на перезагрузку), `/r` — поиск и восстановление повреждённых секторов (длительно, требует блокировки тома), `/x` — принудительно размонтировать том. `fsutil dirty query C:` показывает флаг «грязного» тома.
- `StartComponentCleanup` удаляет устаревшие компоненты и **лишает возможности удалить установленные обновления** — запускай только когда это осознанное решение. `AnalyzeComponentStore` показывает, сколько можно освободить.
- Windows Update: службы `wuauserv`, `bits`, `cryptsvc`, `TrustedInstaller`, `UsoSvc`; не сбрасывай каталог `SoftwareDistribution` и не удаляй задачи обновления без необходимости. Сначала смотри `Get-WindowsUpdateLog` и журнал `Microsoft-Windows-WindowsUpdateClient/Operational`, проверь свободное место, прокси (WinHTTP), дату/время и политики WSUS/Intune. `Get-WindowsUpdate` — не встроенный командлет (это сторонний модуль PSWindowsUpdate), не рассчитывай на него в чистой системе.
- `Get-HotFix` и `Win32_QuickFixEngineering` показывают установленные исправления, но не гарантируют полноту (некоторые обновления не попадают в список). Для точной версии сверяй сборку (`CurrentBuild`, `UBR`) с [MSRC Security Update Guide](https://msrc.microsoft.com/update-guide) и [Windows release health](https://learn.microsoft.com/windows/release-health/).
- Обновления драйверов и прошивок бери у производителя оборудования или через Windows Update; не используй сторонние «пакеты драйверов» из непроверенных источников.

## Шаг 7. Восстановление системы и резервные копии

```powershell
# Точки восстановления
Enable-ComputerRestore -Drive 'C:\'
Checkpoint-Computer -Description 'Перед обновлением Vendor App' -RestorePointType MODIFY_SETTINGS
Get-ComputerRestorePoint

# Откат (перезагрузит систему!)
Restore-Computer -RestorePoint 42 -Confirm:$false

# Теневые копии тома
Get-CimInstance Win32_ShadowCopy | Select-Object InstallDate, DeviceObject, VolumeName
vssadmin list shadows

# Среда восстановления
reagentc /info
```

- Перед рискованными изменениями создавай точку восстановления (`Checkpoint-Computer`) и фиксируй состояние реестра/конфигураций. `Restore-Computer` и `rstrui.exe` откатывают системные файлы, драйверы и реестр, но **не заменяют резервную копию пользовательских данных**.
- Теневые копии тома (VSS) используются для «Предыдущих версий файлов», резервного копирования и некоторых установщиков. `vssadmin` требует прав администратора; в новых системах предпочтительны PowerShell/CIM (`Get-CimInstance Win32_ShadowCopy`) и штатные средства резервного копирования. Не удаляй теневые копии без понимания последствий.
- WinRE (`reagentc /info`): `reagentc /enable` включает среду восстановления, `reagentc /boottore` перезагружает в неё; вход также через `shutdown /r /o /t 0` или зажатый Shift при перезагрузке. В WinRE доступны `sfc`/`DISM` без сети, `chkdsk`, `bootrec`, восстановление из точки восстановления, сброс системы.
- Резервные копии: следуй правилу 3-2-1 (три копии, два носителя, одна вне площадки), проверяй восстановление, держи хотя бы одну копию вне сети/неизменяемой (защита от программ-вымогателей). Для Windows используй File History, OneDrive Known Folder Move, `wbadmin` (Windows Server Backup, на клиенте не установлен по умолчанию), сторонние средства или снимки ВМ. Регулярно проверяй тестовое восстановление.
- Перед обновлениями и миграциями делай резервную копию данных, экспорт реестра/конфигураций, список установленных программ и драйверов, план отката.

## Шаг 8. Производительность: счётчики, `typeperf`, `perfmon`

```powershell
# Ключевые счётчики (имена могут быть локализованы; ищи через -ListSet *)
Get-Counter -ListSet * | Where-Object CounterSetName -match 'Processor|Memory|PhysicalDisk|Network'
Get-Counter '\Processor(_Total)\% Processor Time', '\Memory\Available MBytes' -SampleInterval 2 -MaxSamples 5
Get-Counter '\PhysicalDisk(_Total)\% Disk Time', '\PhysicalDisk(_Total)\Avg. Disk Queue Length' -SampleInterval 2 -MaxSamples 5
Get-Counter '\System\Processor Queue Length' -SampleInterval 2 -MaxSamples 5
Get-Counter '\Process(*)\% Processor Time' -SampleInterval 2 -MaxSamples 3

# То же через CIM (имена свойств на английском)
Get-CimInstance Win32_PerfFormattedData_PerfProc_Process |
    Where-Object Name -notmatch '_Total|Idle' |
    Sort-Object PercentProcessorTime -Descending |
    Select-Object -First 10 Name, IDProcess, PercentProcessorTime, WorkingSetPrivate, HandleCount, IOReadBytesPersec, IOWriteBytesPersec
Get-CimInstance Win32_PerfFormattedData_PerfOS_Memory | Select-Object AvailableMBytes, PagesPerSec, PoolNonpagedBytes, PoolPagedBytes
```

```bat
typeperf "\Processor(_Total)\% Processor Time" -si 1 -sc 60 -f csv -o C:\Temp\cpu.csv
perfmon
resmon
```

- `Get-Counter` опрашивает счётчики производительности; `-ListSet *` показывает доступные наборы, `-SampleInterval`/`-MaxSamples` — частоту и число замеров, `-Continuous` — непрерывный опрос до `Ctrl+C`. На русской Windows имена счётчиков локализованы: используй `-ListSet` или CIM-классы `Win32_PerfFormattedData_*`.
- `typeperf` пишет выбранные счётчики в CSV/TSV/бинарный файл для анализа; `perfmon.exe` — графический монитор с наборами сборщиков данных (Data Collector Sets), `resmon.exe` — монитор ресурсов (ЦП, память, диск, сеть, процессы, связанные дескрипторы).
- Что смотреть при проблемах:
  - **ЦП:** `\Processor(_Total)\% Processor Time`, `\System\Processor Queue Length` (очередь > числа логических процессоров — нехватка ЦП), `\Process(*)\% Processor Time` — кто нагружает.
  - **Память:** `\Memory\Available MBytes` (мало свободной — давление на память), `Pages/sec`, `Pool Nonpaged Bytes` (утечка в ядре/драйвере), `Private Bytes`/`Working Set` процессов (утечка приложения).
  - **Диск:** `\% Disk Time`, `Avg. Disk Queue Length`, `Avg. Disk sec/Read|Write` (задержки выше ~20 мс на HDD и ~5–10 мс на SSD — повод разбираться), свободное место.
  - **Сеть:** `\Network Interface(*)\Bytes Total/sec`, ошибки и потери; `Get-NetAdapterStatistics`.
  - **Дескрипторы и потоки:** `Get-Process | Select Name, Id, Handles, Threads`; рост `Handles` у процесса — утечка дескрипторов; `Get-Counter '\Process(*)\Handle Count'`.
- Утилиты углублённой диагностики: RAMMap (физическая память), VMMap (виртуальная память процесса), `poolmon` (пулы ядра, из WDK), `logman` (управление сборщиками данных ETW), `wpr`/`wpa` (запись и анализ ETW-трасс), `xperf`. Process Explorer и Process Monitor — см. шаг 3.
- Измеряй изменения до и после: `Measure-Command { ... }` для скриптов, фиксируй замеры счётчиков и события журналов. Не делай выводов по одному мгновенному замеру.

## Чек-лист

- [ ] Собраны версия Windows, время работы, свободное место, состояние диска и памяти, события загрузки и сбоев.
- [ ] Проверены все места автозагрузки (реестр, папки, задачи, службы, драйверы) и журнал Diagnostics-Performance.
- [ ] Для зависаний и отказов доступа сняты трассы Process Monitor и, при необходимости, дампы памяти.
- [ ] Ошибки приложений подтверждены событиями `Application`/WER и расшифрованными кодами.
- [ ] Для BSOD проанализированы дампы и события 1001/41, проверены драйверы, память и диск.
- [ ] Обновления и целостность системы проверены (`Get-WindowsUpdateLog`, `DISM`, `sfc`, `chkdsk`) без необоснованных сбросов и очисток.
- [ ] Перед изменениями сделаны точка восстановления и резервная копия данных; план отката проверен.
- [ ] Выводы о производительности основаны на замерах счётчиков и логах, а не на предположениях.
