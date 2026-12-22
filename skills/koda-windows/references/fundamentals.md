# Основы Windows

Руководство даёт системную картину Windows: версии и редакции, архитектура, объекты и дескрипторы, процессы и потоки, службы и драйверы, реестр как база конфигурации, переменные окружения и пути. Детали по темам — в [реестре](registry.md), [службах и заданиях](services-tasks.md), [WinAPI](winapi.md) и [файлах и правах](files-acl.md).

## Шаг 1. Определи версию, редакцию и архитектуру

Не полагайся на память: конкретный набор API, командлетов и политик зависит от сборки, редакции и архитектуры.

```powershell
ver
[System.Environment]::OSVersion.Version
[Environment]::Is64BitOperatingSystem
[Environment]::Is64BitProcess
$env:PROCESSOR_ARCHITECTURE
$env:PROCESSOR_ARCHITEW6432
$PSVersionTable
Get-CimInstance Win32_OperatingSystem | Select-Object Caption, Version, BuildNumber, OSArchitecture, LastBootUpTime
Get-CimInstance Win32_ComputerSystem | Select-Object Manufacturer, Model, Domain, PartOfDomain, TotalPhysicalMemory
Get-CimInstance Win32_Processor | Select-Object Name, Architecture, NumberOfCores, NumberOfLogicalProcessors
Get-ItemProperty 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion' |
    Select-Object ProductName, DisplayVersion, CurrentBuild, UBR, EditionID, InstallationType
```

Полезные признаки:

- `PROCESSOR_ARCHITECTURE` — архитектура процесса (`AMD64`, `ARM64`, `x86`); `PROCESSOR_ARCHITEW6432` задана только у 32-битного процесса на 64-битной системе и содержит нативную архитектуру (`AMD64` или `ARM64`).
- `Win32_Processor.Architecture`: `0` — x86, `5` — ARM, `9` — x64, `12` — ARM64.
- `CurrentBuild` и `UBR` (Update Build Revision) вместе дают точную сборку Windows; `DisplayVersion` — версию выпуска (например, `24H2`), а не редакцию.
- `EditionID` (`Core`, `Professional`, `Enterprise`, `Education`, `ServerStandard`, `ServerDatacenter`) уточняет редакцию, если `ProductName` неоднозначен.
- В .NET используй `System.Runtime.InteropServices.RuntimeInformation.OSArchitecture` и `ProcessArchitecture`; в PowerShell 5.1 проверяй `[Environment]::Is64BitOperatingSystem` и `[Environment]::Is64BitProcess`.

Сроки поддержки, актуальные сборки и известные уязвимости сверяй по официальным источникам: [Windows release health](https://learn.microsoft.com/windows/release-health/), [жизненный цикл продуктов Windows](https://learn.microsoft.com/lifecycle/products/?terms=Windows), [MSRC Security Update Guide](https://msrc.microsoft.com/update-guide), [NVD](https://nvd.nist.gov/) и [CISA KEV](https://www.cisa.gov/known-exploited-vulnerabilities-catalog). В навыке даты и перечни CVE не зафиксированы.

### Редакции

| Редакция | Что учесть при администрировании |
|----------|----------------------------------|
| Home | Нет `gpedit.msc`, входа в домен, приёма RDP-подключений, Hyper-V, AppLocker и WDAC. BitLocker доступен в режиме Device Encryption. Часть средств безопасности недоступна — проверяй командой `Get-Command` и по документации. |
| Pro | Есть `gpedit.msc`, BitLocker, Hyper-V, приём RDP-подключений, вход в домен, Remote Desktop. Часть функций (WDAC, Credential Guard, AppLocker) может требовать Enterprise или Education. |
| Enterprise / Education | Расширенные средства безопасности: AppLocker, WDAC/App Control, Credential Guard, VBS. Выпуски LTSC/LTSB получают только исправления безопасности и не имеют магазина приложений. |
| Server | Standard и Datacenter; варианты установки Core (без графической оболочки) и Desktop Experience. Роли ставятся через `Get-WindowsFeature`/`Install-WindowsFeature` в Windows PowerShell 5.1; компоненты и возможности — через `Get-WindowsOptionalFeature`, `Get-WindowsCapability`. |

Не считай наличие файла или командлета доказательством доступности функции: редакция и политики могут её отключать.

### Архитектуры

- **x64 (AMD64)** — основная архитектура настольных и серверных Windows. 32-битные приложения работают через WoW64: видят `C:\Windows\SysWOW64` вместо `System32` и 32-битное представление реестра (`WOW6432Node`).
- **ARM64** — Windows 11 на ARM; поддерживает эмуляцию x86 и x64. 32-битные ARM-приложения на ARM64-системе видят отдельное представление реестра (`WowAA32Node`).
- **x86 (32-битная)** — устаревшая архитектура, встречается на старых системах. Не рассчитывай на неё в новом коде.
- Различия архитектур в API: `IsWow64Process2` возвращает архитектуру процесса и нативную архитектуру; в .NET — `RuntimeInformation`; в PE-заголовках — `IMAGE_FILE_MACHINE_AMD64` (`0x8664`), `IMAGE_FILE_MACHINE_ARM64` (`0xAA64`), `IMAGE_FILE_MACHINE_I386` (`0x14C`).
- При сборке приложений задавай целевую платформу явно (`win-x64`, `win-arm64`, `win-x86`), а для нативных зависимостей проверяй разрядность DLL: 32-битный процесс не загрузит 64-битную DLL и наоборот.

## Архитектура Windows

### Режимы процессора и компоненты

- **Режим ядра (ring 0):** `ntoskrnl.exe` (диспетчер памяти, ввода-вывода, объектов, безопасности, кэша), HAL (`hal.dll`), драйверы устройств и файловых систем (`.sys`), `win32k.sys` (оконный менеджер и GDI), сетевой стек (NDIS, WFP), фильтры файловой системы. Ошибка в режиме ядра приводит к BSOD.
- **Пользовательский режим (ring 3):** процессы и подсистемы. Основные процессы: `smss.exe` (Session Manager), `csrss.exe` (подсистема Win32), `wininit.exe` (инициализация Session 0), `services.exe` (диспетчер служб, SCM), `lsass.exe` (политики безопасности, аутентификация), `svchost.exe` (хостинг разделяемых служб), `winlogon.exe` (вход пользователя), `explorer.exe` (оболочка интерактивной сессии), `dwm.exe` (композитор окон).
- **Загрузка:** UEFI/BIOS → загрузчик → `winload.efi` (UEFI) или `winload.exe` (BIOS) → ядро и драйверы → `smss.exe` → `wininit.exe` и `winlogon.exe`. Secure Boot, измеряемая загрузка и TPM образуют цепочку доверия, на которую опираются BitLocker и Credential Guard.
- **Подсистемы:** Win32, WoW64 (для 32-битных приложений), Windows Subsystem for Linux (WSL2 работает в отдельной виртуальной машине).

### Сессии и рабочие столы

- Начиная с Windows Vista службы изолированы в **Session 0** и не могут напрямую показывать интерфейс пользователю. Интерактивные службы не рекомендуются и по умолчанию не поддерживаются для пользовательских сценариев.
- Каждая интерактивная сессия (1, 2, …) имеет собственные объекты пространства имён (`\Sessions\<n>\BaseNamedObjects`), рабочую станцию и рабочие столы. Объект, созданный с префиксом `Global\`, виден всем сессиям, с `Local\` — только текущей.
- Команды для проверки: `qwinsta` (или `query session`), `quser`, `Get-Process | Select-Object Name, Id, SessionId`, `tasklist /fi "SESSION eq 1"`, `ProcessIdToSessionId` в WinAPI, `WTSEnumerateSessionsW` для перечисления сессий.

### Объекты и дескрипторы

- Ядро управляет объектами: файлы, каталоги, ключи реестра, события, мьютексы, семафоры, процессы, потоки, секции (разделяемая память), токены, задания, таймеры, каналы, порты ALPC, порты завершения ввода-вывода. У каждого объекта есть заголовок с именем, типом, счётчиком ссылок и дескриптором безопасности.
- Пространство имён объектов просматривается утилитой WinObj (Sysinternals): `\BaseNamedObjects`, `\Sessions\<n>\BaseNamedObjects`, `\Device`, `\??` (символические ссылки на устройства), `\GLOBAL??`, `\KnownDlls`.
- **Дескриптор (`HANDLE`)** — индекс в таблице дескрипторов процесса с правами доступа (`GENERIC_READ`, `PROCESS_QUERY_LIMITED_INFORMATION`, `SYNCHRONIZE` и т. д.). Дескрипторы наследуются дочерними процессами при `bInheritHandles = TRUE`; лишнее наследование — риск утечки прав, поэтому используй `STARTUPINFOEX` и `PROC_THREAD_ATTRIBUTE_HANDLE_LIST`.
- Псевдодескрипторы `GetCurrentProcess()` (`-1`) и `GetCurrentThread()` (`-2`) закрывать нельзя. Для файловых API невалидное значение — `INVALID_HANDLE_VALUE` (`-1`), для многих других — `NULL`.
- Закрывай дескрипторы: `CloseHandle`, `RegCloseKey`, `CloseServiceHandle`, `FindClose`, `FreeLibrary`; в .NET используй `SafeHandle` (`SafeFileHandle`, `SafeWaitHandle`, `SafeRegistryHandle`). Утечки ищи через `Get-Process | Select-Object Name, Id, Handles`, Process Explorer и `handle.exe` (Sysinternals).
- Именованные объекты (`CreateMutexW`, `CreateEventW`, `CreateFileMappingW`) — основа межпроцессного взаимодействия и защиты от второго экземпляра приложения (`ERROR_ALREADY_EXISTS`). Учитывай область имён `Local\`/`Global\` и дескриптор безопасности: для `Global\` может требоваться `SeCreateGlobalPrivilege`.
- Права на объекты описываются дескриптором безопасности: владелец, DACL (разрешения и запреты), SACL (аудит). Если при создании передан `NULL` вместо `SECURITY_ATTRIBUTES`, применяется DACL по умолчанию из токена процесса.

### Процессы и потоки

- Процесс содержит виртуальное адресное пространство, образ PE (`MZ`, `PE\0\0`, секции, таблицы импорта и релокаций), PEB, таблицу дескрипторов, основной токен, потоки, класс приоритета и (необязательно) задание.
- `CreateProcessW` создаёт процесс и его основной поток. Учитывай: `lpApplicationName` и `lpCommandLine` — разные параметры; буфер командной строки должен быть изменяемым; флаги `CREATE_SUSPENDED`, `CREATE_NO_WINDOW`, `CREATE_NEW_CONSOLE`, `CREATE_UNICODE_ENVIRONMENT`, `DETACHED_PROCESS`.
- Поток содержит стек (по умолчанию резервируется 1 МБ), TEB, контекст, приоритет и маску сходства. В C/C++ предпочитай `_beginthreadex`, `std::thread` или пул потоков (`CreateThreadpoolWork`, `TrySubmitThreadpoolCallback`), а не `CreateThread` с CRT. `CreateRemoteThread` и `QueueUserAPC` в чужой процесс — приём внедрения кода, который следует искать при аудите.
- Завершение: `TerminateProcess` и `TerminateThread` — аварийные, без корректной очистки. Штатно — сигнал приложению (`WM_CLOSE`, `GenerateConsoleCtrlEvent`, `CloseMainWindow`), ожидание `WaitForSingleObject`/`WaitForMultipleObjects`, проверка кода возврата `GetExitCodeProcess` (`STILL_ACTIVE` = 259).
- Задания (`CreateJobObjectW`, `AssignProcessToJobObject`, `SetInformationJobObject`) ограничивают память, процессорное время и число процессов; флаг `JOB_OBJECT_LIMIT_KILL_ON_JOB_CLOSE` завершает дочерние процессы при закрытии задания.
- При создании процесса от имени другого пользователя помни о привилегиях: `CreateProcessAsUserW` требует `SeAssignPrimaryTokenPrivilege` и `SeIncreaseQuotaPrivilege`, `CreateProcessWithTokenW` — `SeImpersonatePrivilege`, `CreateProcessWithLogonW` использует службу Secondary Logon.
- UAC делит токен администратора на два: ограниченный (Medium IL) для обычной работы и связанный повышенный (High IL) для `RunAs`. Проверка членства в Administrators через `WindowsPrincipal.IsInRole` или `CheckTokenMembership` корректно учитывает разделённый токен, в отличие от сравнения имени пользователя.

## Службы и драйверы

- Диспетчер служб (`services.exe`, SCM) управляет службами и драйверами; база служб хранится в `HKLM\SYSTEM\CurrentControlSet\Services\<имя>`, но менять её следует через SCM (`sc.exe`, `Get-Service`, `New-Service`), а не правкой реестра напрямую.
- Типы служб: собственная процесс (`SERVICE_WIN32_OWN_PROCESS`), разделяемая процесс (`SERVICE_WIN32_SHARE_PROCESS`), драйвер ядра (`SERVICE_KERNEL_DRIVER`), драйвер файловой системы (`SERVICE_FILE_SYSTEM_DRIVER`), интерактивная (`SERVICE_INTERACTIVE_PROCESS`, устарела), пользовательская (`SERVICE_USER_SERVICE`).
- Типы запуска: загрузочный (`boot`), системный (`system`), автоматический (`auto`), отложенный автоматический (`delayed-auto`), по требованию (`demand`), отключён (`disabled`).
- Жизненный цикл службы: `StartServiceCtrlDispatcherW` → `ServiceMain` → `RegisterServiceCtrlHandlerExW` → `SetServiceStatus` (`START_PENDING`, `RUNNING`, `STOP_PENDING`, `STOPPED`, `PAUSED`). Служба обязана сообщать статус в SCM, иначе SCM считает её зависшей.
- Разделяемые службы работают в `svchost.exe -k <группа>`, точка входа задаётся в `Parameters\ServiceDll`. Найти службу по процессу: `tasklist /svc`, `Get-CimInstance Win32_Service | Where-Object ProcessId -eq <pid>`.
- Драйверы: `driverquery /v`, `fltmc filters` и `fltmc instances` (фильтры файловой системы), `Get-CimInstance Win32_SystemDriver`, `sc.exe query type= driver`. Подписанные драйверы обязательны при Secure Boot; `bcdedit /set testsigning on` снижает защиту и недопустим в продакшене.
- События SCM пишутся в журнал `System` с источником `Service Control Manager` (например, 7000/7001 — сбой запуска, 7031/7034 — аварийное завершение, 7045 — установка службы, 7040 — смена типа запуска). Команды и примеры — в [службах и планировщике заданий](services-tasks.md).

## Реестр как база конфигурации

Реестр — иерархическая база параметров Windows и приложений: кусты `HKLM`, `HKCU`, `HKCR`, `HKU`, `HKCC`, значения с типами (`REG_SZ`, `REG_DWORD`, `REG_BINARY` и др.), 32- и 64-битные представления. В нём живут настройки служб, сопоставления COM, ассоциации файлов, политики, автозагрузка и параметры пользователей. Подробности, команды и правила безопасного изменения — в [руководстве по реестру](registry.md).

Правила: не храни в реестре секреты в открытом виде, не пиши напрямую в `HKCR` (используй `HKLM\SOFTWARE\Classes` или `HKCU\SOFTWARE\Classes`), не обращайся к `WOW6432Node` как к физическому пути — выбирай представление через API или флаг `/reg:32`/`/reg:64`. Конфигурацию приложения (пороги, пути, списки) чаще разумнее хранить в файлах в `%APPDATA%`, `%LOCALAPPDATA%` или `%PROGRAMDATA%`, а не в реестре.

## Переменные окружения и пути

### Системные и пользовательские переменные

- Системные переменные хранятся в `HKLM\SYSTEM\CurrentControlSet\Control\Session Manager\Environment`, пользовательские — в `HKCU\Environment`.
- В PowerShell: `$env:ИМЯ`, `[Environment]::GetEnvironmentVariable('ИМЯ', 'Machine'|'User')`, `[Environment]::SetEnvironmentVariable('ИМЯ', 'значение', 'Machine'|'User')`, `Get-ChildItem Env:`.
- В `cmd`: `set` (текущий процесс), `setx` (постоянно, для новых процессов), `setx /M` (системно, нужны права администратора). `setx` обрезает значения длиннее 1024 символов и не меняет окружение уже запущенных процессов — для `PATH` используй `[Environment]::SetEnvironmentVariable`.
- Изменения системных переменных подхватываются новыми процессами; для служб и оболочки может потребоваться перезапуск или повторный вход.

| Переменная | Назначение |
|------------|------------|
| `%USERPROFILE%` | Профиль пользователя (`C:\Users\<имя>`) |
| `%APPDATA%` | `...\AppData\Roaming` — синхронизируемые конфигурации пользователя |
| `%LOCALAPPDATA%` | `...\AppData\Local` — локальные данные и кэш, не синхронизируются |
| `%PROGRAMDATA%` | `C:\ProgramData` — общие данные приложений для всех пользователей (не для секретов) |
| `%PROGRAMFILES%` | `C:\Program Files` (64-битная программа на x64) |
| `%PROGRAMFILES(X86)%` | `C:\Program Files (x86)` на x64 |
| `%SYSTEMROOT%`, `%WINDIR%` | `C:\Windows` |
| `%SYSTEMDRIVE%` | Системный диск (`C:`) |
| `%TEMP%`, `%TMP%` | Временный каталог пользователя |
| `%PUBLIC%` | `C:\Users\Public` |
| `%COMPUTERNAME%`, `%USERNAME%`, `%USERDOMAIN%` | Имя компьютера, пользователя и домена |
| `%PATH%`, `%PATHEXT%`, `%COMSPEC%` | Поиск исполняемых файлов, расширения, оболочка `cmd` |
| `%PSModulePath%` | Пути поиска модулей PowerShell |

### Пути

- Не хардкодь `C:\Users\<имя>` и `C:\Program Files`: используй переменные окружения и известные папки (`Environment.GetFolderPath`, `Environment.SpecialFolder`, `SHGetKnownFolderPath`). Папки документов и рабочего стола могут быть перенаправлены в OneDrive.
- UNC-пути имеют вид `\\server\share\...`; устройства — `\\.\PhysicalDrive0`, `\\.\C:`.
- Win32-функции обычно принимают `/` как разделитель и нормализуют путь, кроме путей с префиксом `\\?\`. В `cmd` символ `/` означает ключ команды.
- NTFS по умолчанию нечувствительна к регистру; для отдельных каталогов можно включить чувствительность (`fsutil file queryCaseSensitiveInfo`).
- Зарезервированные имена (`CON`, `PRN`, `AUX`, `NUL`, `COM1`–`COM9`, `LPT1`–`LPT9`) нельзя использовать как обычные имена файлов; завершающие точки и пробелы отбрасываются.
- Предел `MAX_PATH` — 260 символов; длина компонента пути — обычно 255 символов. Длинные пути, префикс `\\?\` и настройка `LongPathsEnabled` разобраны в [файлах и правах доступа](files-acl.md).

## Полезные команды

```powershell
# Версия, редакция, архитектура
ver
Get-CimInstance Win32_OperatingSystem | Select-Object Caption, Version, BuildNumber, OSArchitecture
Get-CimInstance Win32_ComputerSystem | Select-Object Name, Domain, PartOfDomain
[Environment]::Is64BitOperatingSystem
[Environment]::Is64BitProcess

# Сессии и процессы
qwinsta
Get-Process | Group-Object SessionId | Select-Object Name, Count

# Текущая учётная запись и права
whoami /user
whoami /groups
whoami /priv

# Службы и драйверы
Get-CimInstance Win32_Service | Where-Object StartMode -eq 'Auto' | Select-Object Name, State, StartName
driverquery /v
fltmc filters

# Переменные окружения
Get-ChildItem Env: | Sort-Object Name
[Environment]::GetEnvironmentVariable('Path', 'Machine')
```
