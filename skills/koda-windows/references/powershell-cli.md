# PowerShell и командная строка

Руководство по практической работе в PowerShell (Windows PowerShell 5.1 и PowerShell 7) и `cmd`: версии и различия, политика выполнения, конвейеры и объекты, работа с файлами и сетью, `robocopy`, профили, обработка ошибок, журналирование и подпись скриптов. Документация: [PowerShell](https://learn.microsoft.com/powershell/), [about_Execution_Policies](https://learn.microsoft.com/powershell/module/microsoft.powershell.core/about/about_execution_policies), [robocopy](https://learn.microsoft.com/windows-server/administration/windows-commands/robocopy).

## Шаг 1. Определи версию PowerShell

```powershell
$PSVersionTable
$PSVersionTable.PSVersion
$PSVersionTable.PSEdition
Get-ExecutionPolicy -List
$PSHOME
```

- `PSEdition` = `Desktop` — Windows PowerShell 5.1 (`powershell.exe`, .NET Framework 4.x, только Windows, встроен в систему).
- `PSEdition` = `Core` — PowerShell 7+ (`pwsh.exe`, .NET, кроссплатформенный, ставится отдельно и работает параллельно с 5.1).
- `#Requires -Version 7.0` в начале скрипта зафиксирует минимальную версию; для 5.1 — `#Requires -Version 5.1`. Проверка ОС: `$IsWindows` (только PowerShell 6+), в 5.1 — `$env:OS -eq 'Windows_NT'` или `[Environment]::OSVersion.Platform`.

### Различия 5.1 и 7, которые чаще всего ломают скрипты

| Область | Windows PowerShell 5.1 | PowerShell 7 |
|---------|------------------------|--------------|
| Исполняемый файл | `powershell.exe` | `pwsh.exe` |
| Кодировка по умолчанию `Out-File`/`>` | UTF-16 LE | UTF-8 без BOM |
| Кодировка `Get-Content` без BOM | ANSI (системная кодовая страница) | UTF-8 |
| `ConvertFrom-Json -AsHashtable` | Нет | Есть |
| `Set-Content -Encoding utf8NoBOM` | Нет | Есть |
| Операторы `&&`, `\|\|`, `? :`, `??`, `??=` | Нет | Есть |
| `ForEach-Object -Parallel` | Нет | Есть |
| `-SkipCertificateCheck`, `-NoProxy`, `-SkipHttpErrorCheck` у веб-командлетов | Нет | Есть |
| `Set-Service -StartupType AutomaticDelayedStart` | Нет (используй `sc.exe config ... start= delayed-auto`) | Есть |
| `Get-Counter`, `Get-WinEvent`, `Get-CimInstance` | Есть | Есть |
| Алиасы `curl` и `wget` | `curl` = `Invoke-WebRequest` | Удалены |

Всегда указывай `-Encoding` явно, если скрипт должен работать в обеих версиях. Для записи UTF-8 без BOM в 5.1 используй `[IO.File]::WriteAllText($path, $text, [Text.UTF8Encoding]::new($false))`. Для чтения UTF-8 в 5.1 — `Get-Content -Encoding UTF8` (учитывай BOM) или `[IO.File]::ReadAllText($path, [Text.Encoding]::UTF8)`.

## Политика выполнения (ExecutionPolicy)

- `ExecutionPolicy` — это **защита от случайного запуска**, а не граница безопасности. Её обходят через `-ExecutionPolicy Bypass`, запуск из `-Command`, `Invoke-Expression`, чтение файла и передачу в `iex`. Не полагайся на неё как на средство защиты; настоящие ограничения — AppLocker/WDAC, ограниченный режим языка, права учётных записей и аудит (см. [безопасность](security.md)).
- Области действия (`Get-ExecutionPolicy -List`): `MachinePolicy`, `UserPolicy` (групповые политики, имеют высший приоритет), `Process` (текущий процесс), `CurrentUser`, `LocalMachine`.
- Значения: `Restricted` (по умолчанию на клиентских Windows), `AllSigned`, `RemoteSigned`, `Unrestricted`, `Bypass`, `Undefined`. На серверных выпусках по умолчанию обычно `RemoteSigned`, но проверяй фактическое значение.
- `RemoteSigned` разрешает локальные неподписанные скрипты и требует подписи для файлов с меткой «из интернета» (`Zone.Identifier`). Снять метку можно через `Unblock-File` (см. [файлы и права](files-acl.md)).
- Параметр командной строки `-ExecutionPolicy` меняет политику только для текущего процесса и не может переопределить групповую политику (`MachinePolicy`/`UserPolicy`).
- Постоянная настройка: `Set-ExecutionPolicy -Scope CurrentUser -ExecutionPolicy RemoteSigned`. Для системной настройки нужны права администратора. После изменения проверь `Get-ExecutionPolicy -List`.
- Скрипты и модули подписывай (см. ниже) и проверяй `Get-AuthenticodeSignature`. Подпись подтверждает издателя и целостность, но не безопасность содержимого.

## Запуск скриптов и команды

```powershell
# Запуск файла без профиля, в неинтерактивном режиме
pwsh -NoProfile -NonInteractive -File .\script.ps1 -Path 'C:\Data' -Force
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\script.ps1

# Команда и кодированная команда (Base64 от UTF-16 LE)
pwsh -NoProfile -Command "Get-Process | Sort-Object CPU -Descending | Select-Object -First 5"
powershell.exe -NoProfile -EncodedCommand RwBlAHQALQBEAGEAdABlAA==

# Расшифровать EncodedCommand для анализа
[Text.Encoding]::Unicode.GetString([Convert]::FromBase64String('RwBlAHQALQBEAGEAdABlAA=='))
```

- В автоматизации (задачи, службы, CI) используй `-NoProfile -NonInteractive` и явный `-File`; это исключает влияние профиля пользователя и зависание на запросах ввода.
- `-EncodedCommand` применяют для передачи команд с кавычками и Unicode, но в аудите это подозрительный признак — декодируй такие строки.
- `-Sta`/`-Mta` задают тип апартамента потока (нужно для COM/UI); в Windows PowerShell 5.1 консоль по умолчанию STA, в PowerShell 7 — MTA.
- Проверка прав администратора:

```powershell
$principal = [Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()
$isAdmin = $principal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
```

- `#Requires -RunAsAdministrator` в начале скрипта прервёт запуск без повышенных прав. Перезапуск с повышением: `Start-Process pwsh -Verb RunAs -ArgumentList '-NoProfile','-File','C:\Scripts\setup.ps1'`.

## Конвейеры и объекты

PowerShell передаёт по конвейеру объекты, а не текст:

```powershell
Get-ChildItem -Path C:\Logs -File -Filter *.log |
    Where-Object Length -gt 1MB |
    Sort-Object Length -Descending |
    Select-Object -First 10 Name, @{Name = 'MB'; Expression = { [math]::Round($_.Length / 1MB, 2) } }

Get-Process | Group-Object ProcessName | Sort-Object Count -Descending | Select-Object -First 5 Name, Count
Get-Service | Where-Object Status -eq 'Running' | Measure-Object
Get-ChildItem C:\Data -Recurse -File | Measure-Object -Property Length -Sum -Average -Maximum
```

- `$_` (он же `$PSItem`) — текущий объект конвейера. `Where-Object` в упрощённой форме: `Where-Object Length -gt 1MB`, `Where-Object Name -like '*.log'`, `Where-Object Status -ne 'Stopped'`.
- `Select-Object -Property`, `-ExpandProperty` (разворачивает свойство в значения), `-First`, `-Last`, `-Skip`, `-Unique`, вычисляемые свойства `@{Name=...; Expression={...}}`.
- `ForEach-Object` обрабатывает поток; для коллекции в памяти `foreach ($x in $items)` обычно быстрее. `Sort-Object -Property -Descending -Unique`, `Group-Object -Property`, `Measure-Object -Sum -Average -Minimum -Maximum -Count`, `Tee-Object`.
- Вывод: `Format-Table -AutoSize`, `Format-List`, `Out-String -Width 4096`, `ConvertTo-Json -Depth 5`, `ConvertFrom-Json`, `Export-Csv -NoTypeInformation -Encoding UTF8`, `Import-Csv`, `Out-GridView` (только Windows). Не используй `Format-*` в середине конвейера — это ломает объекты.
- Сравнения: `-eq`/`-ne` нечувствительны к регистру (`-ceq`/`-cne` — чувствительны), `-like`/`-match` (регулярные выражения), `-contains`/`-in`, `-replace` (регулярное выражение). `$null` ставь слева: `if ($null -eq $value)`.
- Развёртывание массивов: `@()`; хэш-таблицы: `@{}`; упорядоченные: `[ordered]@{}`; `[pscustomobject]@{ Name = 'x'; Value = 1 }`.

## Файлы и текст

```powershell
# Каталоги и файлы
Get-ChildItem -LiteralPath 'C:\Data' -Force
Get-ChildItem -Path 'C:\Data' -Recurse -File -Filter '*.log' -ErrorAction SilentlyContinue
Get-ChildItem -Path 'C:\Data' -Recurse -Depth 2 -Directory
Test-Path -LiteralPath 'C:\Data\file.txt' -PathType Leaf
New-Item -ItemType Directory -Path 'C:\Data\Backup' -Force | Out-Null
Copy-Item -LiteralPath 'C:\Data\file.txt' -Destination 'C:\Data\Backup\file.txt' -Force
Remove-Item -LiteralPath 'C:\Data\old' -Recurse -Force

# Чтение и запись текста
Get-Content -LiteralPath 'C:\Logs\app.log' -Tail 100 -Wait
Get-Content -LiteralPath 'C:\Logs\app.log' -Raw -Encoding UTF8
Get-Content -LiteralPath 'C:\Logs\app.log' -TotalCount 20
Set-Content -LiteralPath 'C:\Logs\out.txt' -Value 'строка' -Encoding UTF8
Add-Content -LiteralPath 'C:\Logs\out.txt' -Value 'ещё строка' -Encoding UTF8

# Альтернативный поток данных (например, Zone.Identifier)
Get-Item -LiteralPath 'C:\Downloads\file.zip' -Stream *
Get-Content -LiteralPath 'C:\Downloads\file.zip' -Stream 'Zone.Identifier'
Unblock-File -LiteralPath 'C:\Downloads\file.zip'
```

- `-LiteralPath` не интерпретирует `[` и `]` как шаблоны — используй его, когда путь приходит извне.
- `Get-ChildItem -Include`/`-Exclude` работают только с `-Recurse` или шаблоном в `-Path`; `-Filter` быстрее, но имеет ограничения провайдера.
- `Get-Content -Raw` возвращает весь файл одной строкой; `-ReadCount 0` быстрее читает большие файлы массивом; `-AsByteStream` (PowerShell 6+) или `-Encoding Byte` (5.1) читает байты; `-Stream` читает альтернативный поток данных.
- `Measure-Object -Line -Word -Character` считает строки/слова/символы в тексте; `-Property Length -Sum` — размер файлов.
- Всегда задавай `-Encoding`: без него 5.1 и 7 читают и пишут файлы по-разному (см. таблицу выше).
- Для рекурсивного копирования с правами, длинными путями и повторами используй `robocopy` (см. ниже), а не `Copy-Item -Recurse`.

## Сеть из PowerShell

```powershell
# Веб-запросы: в Windows PowerShell 5.1 обязательно -UseBasicParsing
$response = Invoke-WebRequest -Uri 'https://example.com/api/status' -UseBasicParsing -TimeoutSec 30
$response.StatusCode
$response.Content

# JSON API
$data = Invoke-RestMethod -Uri 'https://api.example.com/v1/items' -UseBasicParsing -TimeoutSec 30

# Скачивание файла
Invoke-WebRequest -Uri 'https://example.com/file.zip' -OutFile 'C:\Temp\file.zip' -UseBasicParsing

# Загрузка через BITS (модуль BitsTransfer; в PowerShell 7 проверь Get-Command Start-BitsTransfer)
$job = Start-BitsTransfer -Source 'https://example.com/big.iso' -Destination 'C:\Temp\big.iso' `
    -DisplayName 'Big ISO' -TransferType Download -Asynchronous
Get-BitsTransfer -Name 'Big ISO'
Complete-BitsTransfer -BitsJob $job
```

- **Важно для 5.1:** после обновлений Windows от 9 декабря 2025 года (CVE-2025-54100) `Invoke-WebRequest` без `-UseBasicParsing` показывает предупреждение о риске выполнения скриптов из веб-страницы и может **зависнуть в неинтерактивном скрипте**. Всегда добавляй `-UseBasicParsing` или задай в начале скрипта `$PSDefaultParameterValues['Invoke-WebRequest:UseBasicParsing'] = $true`. В PowerShell 7 разбор через Internet Explorer не используется, но параметр допустим.
- В 5.1 перед HTTPS-запросами к современным серверам может понадобиться TLS 1.2: `[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12` (в PowerShell 7 используются настройки TLS ОС). Не отключай проверку сертификата (`-SkipCertificateCheck` в PowerShell 6+) в продакшене; для внутренних сертификатов добавь сертификат в доверенные.
- `Invoke-WebRequest`/`Invoke-RestMethod` выбрасывают исключение при ответах 4xx/5xx. В 5.1 код ответа достаётся из `$_.Exception.Response.StatusCode.value__`; в PowerShell 7 используй `-SkipHttpErrorCheck` или `-StatusCodeVariable`, а исключение имеет тип `Microsoft.PowerShell.Commands.HttpResponseException`.
- Прокси: `Invoke-WebRequest` учитывает системные настройки прокси Windows; в PowerShell 7.0+ также поддерживаются переменные окружения прокси. Явно задавай `-Proxy`/`-NoProxy` (PS 6+), если нужно переопределить. `curl.exe` системные настройки WinINET не читает — используй `--proxy` и переменные `http_proxy`/`https_proxy`.
- `Start-BitsTransfer` использует службу BITS: поддерживает докачку, приоритеты, работу в фоне и повторные попытки. `-Asynchronous` возвращает задание, которое нужно завершить `Complete-BitsTransfer`. Модуль `BitsTransfer` родом из Windows PowerShell; в PowerShell 7 проверь `Get-Command Start-BitsTransfer`, а если его нет — запусти через `powershell.exe` или используй BITS COM API.
- Не передавай пароли и токены в URL или командной строке: они попадают в журналы, историю и список процессов. Используй `-Headers @{ Authorization = "Bearer $token" }` с токеном из защищённого хранилища и `-Credential` с `PSCredential`.
- Для проверки портов и TCP-соединений используй `Test-NetConnection`, `Get-NetTCPConnection` (см. [сеть и диагностика](network-diagnostics.md)).

## `curl.exe` и `cmd`

- `curl.exe` входит в Windows 10 1803+ и Windows Server 2019+. В Windows PowerShell 5.1 команда `curl` — это алиас `Invoke-WebRequest`, поэтому всегда вызывай `curl.exe` явно:

```bat
curl.exe -sS -L --connect-timeout 10 -o C:\Temp\file.zip https://example.com/file.zip
curl.exe -v -I https://example.com
curl.exe -sS -w "%{http_code}\n" -o NUL https://example.com/health
```

- Полезные `cmd`-команды: `dir /a`, `dir /s /b`, `cd /d`, `pushd`/`popd`, `where`, `findstr /s /i /n "текст" *.log`, `type`, `more`, `set`, `setx`, `if exist`, `if errorlevel 1`, `for /f "delims=" %i in ('команда') do ...`, `call`, `start ""`, `exit /b %ERRORLEVEL%`.
- В `cmd` переменные раскрываются при разборе строки; внутри блока `(...)` для актуальных значений включай `setlocal EnableDelayedExpansion` и используй `!VAR!`. Путь к скрипту — `%~dp0`, имя — `%~n0`, расширение — `%~x0`, все аргументы — `%*`.
- Кодировка консоли: `chcp 65001` переключает на UTF-8 (может влиять на вывод старых программ); учитывай, что `cmd` по умолчанию использует OEM-кодовую страницу (например, 866 для русского языка).
- `setx` сохраняет переменную для новых процессов, но обрезает значения длиннее 1024 символов и не подходит для изменения `PATH` — используй `[Environment]::SetEnvironmentVariable` (см. [основы](fundamentals.md)).
- В PowerShell для передачи аргументов внешней команде без разбора используй стоп-токен `--%`: `robocopy --% C:\Source D:\Backup /mir /r:2 /w:5` или вызывай через `Start-Process -ArgumentList`. Проверяй `$LASTEXITCODE`.

## `robocopy`

```bat
robocopy "C:\Source" "D:\Backup\Source" /e /copy:DAT /dcopy:DAT /r:2 /w:5 /mt:8 ^
    /xd "C:\Source\cache" node_modules /xf *.tmp /log:"C:\Logs\robocopy.log" /np /tee
```

- Основные ключи: `/e` (включая пустые каталоги), `/s`, `/mir` (зеркало: `/e` + `/purge`, **удаляет в приёмнике лишние файлы**), `/purge`, `/copy:DAT` (данные, атрибуты, метки времени по умолчанию), `/copyall`/`/sec` (копировать права, владельца, аудит — нужны соответствующие права), `/dcopy:DAT`, `/r:<n>` и `/w:<сек>` (повторы и пауза), `/mt:<n>` (многопоточность, 1–128), `/z`/`/zb` (докачка/резервный режим), `/b` (режим резервного копирования), `/j` (небуферизованный ввод-вывод для больших файлов), `/xd`/`/xf` (исключить каталоги/файлы), `/xo` (не копировать более старые), `/xx` (исключить лишние в приёмнике), `/sl`/`/sj` (копировать ссылки, а не цели), `/log:<файл>`/`/log+:<файл>`, `/tee`, `/np`, `/nfl`, `/ndl`.
- **Ловушка:** по умолчанию robocopy делает до 1 000 000 повторов с паузой 30 секунд. Всегда задавай `/r` и `/w`.
- Коды возврата — битовая маска: `0` — копировать нечего, ошибок нет; `1` — файлы скопированы; `2` — обнаружены лишние файлы/каталоги; `4` — несовпадения; `8` — ошибки копирования; `16` — серьёзная ошибка. Коды складываются по битам (`3`, `5`, `7` и т. д.). Успехом считается код **меньше 8** (`>= 8` — ошибка):

```powershell
robocopy C:\Source D:\Backup /e /r:2 /w:5 /np | Out-Null
if ($LASTEXITCODE -ge 8) { throw "robocopy завершился с кодом $LASTEXITCODE" }
```

- `robocopy` корректно работает с длинными путями и потоками данных (флаг `X` в `/copy` исключает альтернативные потоки), но `/mir` и `/purge` необратимо удаляют файлы в приёмнике — проверяй пути перед запуском.
- Для копирования прав и владельца запускай от администратора с `/copyall` или `/copy:DATSOU`; для копирования ACL только используй `/sec`.

## `icacls`, `takeown`, `net` и CIM вместо `wmic`

- `icacls`, `takeown`, `Get-Acl`/`Set-Acl`, общие ресурсы и потоки данных подробно разобраны в [файлах и правах доступа](files-acl.md).
- `net` полезна для учётных записей и групп (`net user`, `net localgroup`), общих ресурсов (`net share`), подключений (`net use`) и служб (`net start`, `net stop`). Учётные записи подробнее — в [безопасности](security.md).
- `wmic` объявлен устаревшим: в Windows 11 24H2/25H2 его удалили из состава системы. Вместо `wmic` используй `Get-CimInstance`, `Invoke-CimMethod`, `Get-CimAssociatedInstance`:

```powershell
# Было: wmic process get ProcessId,Name,CommandLine
Get-CimInstance Win32_Process | Select-Object ProcessId, Name, CommandLine, ExecutablePath, ParentProcessId

# Было: wmic service get Name,State,StartMode
Get-CimInstance Win32_Service | Select-Object Name, State, StartMode, StartName, PathName

# Было: wmic qfe get HotFixID,InstalledOn
Get-CimInstance Win32_QuickFixEngineering | Sort-Object InstalledOn -Descending
```

- Избегай `Get-CimInstance Win32_Product`: обращение к классу запускает проверку согласованности установленных MSI-пакетов и может вызвать переустановку/перезапуск. Список программ смотри в ключах `Uninstall` реестра или через `Get-Package`.

## Профили

- `$PROFILE` — путь к профилю текущего пользователя и текущей оболочки (`Documents\PowerShell\Microsoft.PowerShell_profile.ps1` в PowerShell 7, `Documents\WindowsPowerShell\Microsoft.PowerShell_profile.ps1` в 5.1). `$PROFILE | Format-List * -Force` покажет все варианты: `CurrentUserCurrentHost`, `CurrentUserAllHosts`, `AllUsersCurrentHost`, `AllUsersAllHosts`.
- Профиль выполняется при каждом интерактивном запуске; в автоматизации используй `-NoProfile`.
- Профиль — популярное место закрепления (persistence) и подмены функций: при аудите проверяй содержимое всех профилей, права на них и отсутствие лишних определений `Invoke-WebRequest`, `Get-ChildItem` и т. п. Не храни секреты в профиле.
- Создание профиля: `if (-not (Test-Path $PROFILE)) { New-Item -ItemType File -Path $PROFILE -Force }`, редактирование — `notepad $PROFILE`.

## Скрипты `.ps1`: структура, ошибки, журналирование

```powershell
#Requires -Version 5.1
[CmdletBinding(SupportsShouldProcess = $true)]
param(
    [Parameter(Mandatory = $true)]
    [string]$Path,

    [switch]$Force
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

function Get-LargeFile {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)]
        [string]$Root
    )

    Get-ChildItem -LiteralPath $Root -Recurse -File -ErrorAction Stop |
        Where-Object Length -gt 1MB |
        Select-Object FullName, Length, LastWriteTime
}

try {
    $files = Get-LargeFile -Root $Path
    if ($Force) {
        $files | Remove-Item -Force
    }
    else {
        $files | Format-Table -AutoSize
    }
}
catch {
    Write-Error "Ошибка: $($_.Exception.Message)"
    Write-Verbose $_.ScriptStackTrace
    exit 1
}
```

- Задавай `param()` с типами, `[Parameter(Mandatory)]`, `[ValidateSet]`, `[ValidateNotNullOrEmpty]`, `[switch]`; поддерживай `-WhatIf`/`-Confirm` через `[CmdletBinding(SupportsShouldProcess)]` и `$PSCmdlet.ShouldProcess`.
- `Set-StrictMode -Version Latest` ловит обращения к несуществующим переменным и свойствам; `$ErrorActionPreference = 'Stop'` превращает необрабатывающие ошибки командлетов в прерывающие.
- `Try/Catch/Finally`: в `Catch` доступны `$_`/`$PSItem`, `$_.Exception.Message`, `$_.Exception.InnerException`, `$_.ScriptStackTrace`; в PowerShell 7 есть `Get-Error`. Лови конкретные типы исключений раньше общих: `catch [System.IO.IOException]`, `catch [System.UnauthorizedAccessException]`, `catch [System.Net.WebException]` (5.1) или `[Microsoft.PowerShell.Commands.HttpResponseException]` (PowerShell 7).
- **Нативные команды не выбрасывают исключения.** Проверяй `$LASTEXITCODE` (код возврата последней внешней программы) и `$?` (успех последней команды). В PowerShell 7.3+ можно включить `$PSNativeCommandUseErrorActionPreference = $true`, чтобы ненулевой код возврата внешней команды учитывался в `$ErrorActionPreference`/`-ErrorAction`.
- `-ErrorAction Stop` переводит необрабатывающую ошибку командлета в прерывающую; `-ErrorVariable errs` сохраняет ошибки в переменную; `$Error[0]` — последняя ошибка.
- Возвращай осмысленный код выхода (`exit 0`/`exit 1`), не используй `exit` внутри функций без необходимости; `throw` создаёт прерывающую ошибку.
- Для PowerShell 5.1 учитывай кодировку файла: UTF-8 без BOM читается как ANSI, кириллица в комментариях и строках искажается. Сохраняй `.ps1` в UTF-8 с BOM (или UTF-16 LE) для 5.1 либо используй только ASCII в служебных строках.
- Статический анализ: `Install-Module PSScriptAnalyzer -Scope CurrentUser`, затем `Invoke-ScriptAnalyzer -Path . -Recurse` и `Invoke-Formatter -ScriptDefinition (Get-Content script.ps1 -Raw)`; правила PSScriptAnalyzer ищи в документации модуля.

### Транскрипты и журналирование

```powershell
Start-Transcript -Path 'C:\Logs\script-transcript.log' -Append -Force
try {
    Write-Verbose 'Начало обработки' -Verbose
    # ...
}
finally {
    Stop-Transcript
}
```

- `Start-Transcript`/`Stop-Transcript` записывают вывод консоли, но не заменяют структурированное логирование: вывод внешних программ и часть потоков может не попасть в транскрипт. Для надёжности перенаправляй вывод (`Tee-Object`, `*>`), пиши собственные сообщения через `Write-Information`/`Write-Verbose`/`Out-File -Append` или используй `Start-Process -RedirectStandardOutput`/`-RedirectStandardError`.
- Уровни: `Write-Output` (в конвейер), `Write-Information`, `Write-Verbose -Verbose`, `Write-Warning`, `Write-Error`, `Write-Progress`, `Write-Host` (только для интерактивного вывода, не для данных). Не используй `Write-Host` для передачи результата в конвейер.
- Для аудита администраторы включают через групповую политику журналирование блоков сценариев (Script Block Logging, событие 4104 в `Microsoft-Windows-PowerShell/Operational`), журналирование модулей (4103) и транскрипцию. Проверяй эти журналы при расследовании инцидентов.

## Подпись скриптов и бинарников

```powershell
# Сертификат подписи кода из хранилища пользователя (с закрытым ключом)
$cert = Get-ChildItem -Path Cert:\CurrentUser\My -CodeSigningCert |
    Where-Object Thumbprint -eq '0123456789ABCDEF0123456789ABCDEF01234567'

Set-AuthenticodeSignature -FilePath 'C:\Scripts\deploy.ps1' -Certificate $cert `
    -HashAlgorithm SHA256 -IncludeChain NotRoot `
    -TimestampServer 'http://timestamp.example.com'

Get-AuthenticodeSignature -FilePath 'C:\Scripts\deploy.ps1' |
    Select-Object Status, StatusMessage, SignerCertificate, TimeStamperCertificate
```

- `Set-AuthenticodeSignature`: параметры `-Certificate`, `-FilePath`/`-LiteralPath`, `-HashAlgorithm` (явно указывай `SHA256`; в старых версиях по умолчанию мог быть SHA1), `-IncludeChain` (`Signer`, `NotRoot`, `All`), `-TimestampServer` (метка времени сохраняет силу подписи после истечения сертификата; URL должен начинаться с `http://`; в PowerShell 7.3+ `https://` принимается, но нижележащий API не поддерживает HTTPS: команда вернёт ошибку, а файл будет подписан без метки времени — проверяй результат), `-Force`.
- `Get-AuthenticodeSignature` возвращает `Status` (`Valid`, `NotSigned`, `HashMismatch`, `NotTrusted`, `UnknownError` и др.), `StatusMessage`, `SignerCertificate`, `TimeStamperCertificate`. `Valid` означает действительную подпись доверенного сертификата, но не безопасность кода — проверяй издателя и содержимое.
- Сертификат подписи кода должен иметь назначение Code Signing и закрытый ключ; храни закрытый ключ в защищённом хранилище (HSM, токен, ограниченный доступ к `Cert:\`), не в репозитории и не в открытом PFX. Для тестов можно создать самоподписанный: `New-SelfSignedCertificate -Type CodeSigningCert -Subject 'CN=Vendor Dev' -CertStoreLocation Cert:\CurrentUser\My` и добавить сертификат в `TrustedPublisher` тестовой машины.
- Бинарники подписываются `signtool.exe` из Windows SDK (`signtool sign /fd SHA256 /tr <url> /td SHA256 /sha1 <отпечаток> app.exe`, `signtool verify /pa /v app.exe`). Не передавай пароль PFX в командной строке; используй сертификат из хранилища или HSM/провайдер.
- Каталожные подписи: `New-FileCatalog -Path C:\App -CatalogFilePath C:\App\app.cat`, проверка `Test-FileCatalog -Path C:\App -CatalogFilePath C:\App\app.cat`, подпись `signtool sign /fd SHA256 /tr <url> /td SHA256 /sha1 <отпечаток> app.cat`. Каталог подписывает набор файлов и позволяет проверять целостность.
- Для исполняемой политики `AllSigned`/`RemoteSigned` подпись скрипта обязательна; после скачивания из интернета файл может иметь метку `Zone.Identifier` — `Unblock-File` снимает её (см. [файлы и права](files-acl.md)).

## Удалённое выполнение (кратко)

- `Invoke-Command -ComputerName server01 -ScriptBlock { Get-Service Spooler }` работает через WinRM; на клиентских Windows WinRM по умолчанию может быть не настроен — `Enable-PSRemoting -Force` (требует прав администратора и открывает правила брандмауэра). Проверка: `winrm enumerate winrm/config/listener`.
- `New-PSSession`, `Enter-PSSession`, `Copy-Item -ToSession`/`-FromSession` — интерактивные и файловые сценарии; PowerShell 7 поддерживает SSH-транспорт (`New-PSSession -HostName ... -SSHTransport`).
- Аутентификация: Kerberos/Negotiate в домене; `TrustedHosts` и CredSSP ослабляют защиту — используй только при явной необходимости и не для недоверенных сетей.
- Для массовой автоматизации предпочтительны службы, задачи и управляемые средства (Intune, Group Policy, Ansible, DSC), а не ручной `Invoke-Command` по списку машин.

## Чек-лист

- [ ] Версия PowerShell (`5.1` или `7`) определена; синтаксис и командлеты соответствуют ей.
- [ ] В автоматизации используются `-NoProfile -NonInteractive` и явные пути; кодировки заданы через `-Encoding`.
- [ ] `Invoke-WebRequest` в 5.1 вызывается с `-UseBasicParsing` (или задан `$PSDefaultParameterValues`), сертификаты проверяются.
- [ ] Ошибки обрабатываются через `Try/Catch`, проверяются `$LASTEXITCODE` и `$?`; код выхода осмысленный.
- [ ] Секреты не хранятся в скриптах, аргументах, профилях и истории; используются Credential Manager/DPAPI/SecretManagement.
- [ ] Скрипты и бинарники подписаны доверенным сертификатом с меткой времени; `Get-AuthenticodeSignature` возвращает `Valid`.
- [ ] Выполнение журналируется (транскрипт, собственные журналы, при необходимости Script Block Logging).
- [ ] `robocopy` вызван с `/r`/`/w`, код возврата проверен по правилу `< 8`; разрушительные ключи (`/mir`, `/purge`) подтверждены.
