# Файлы и права доступа

Руководство по NTFS и разрешениям Windows: модель ACL, `icacls`, `Get-Acl`/`Set-Acl`, владение и привилегии, общие ресурсы SMB, альтернативные потоки данных, символические ссылки и junction, длинные пути, атрибуты, `robocopy` и поиск держателей блокировок. Документация: [icacls](https://learn.microsoft.com/windows-server/administration/windows-commands/icacls), [File Security and Access Rights](https://learn.microsoft.com/windows/win32/fileio/file-security-and-access-rights), [Naming Files, Paths, and Namespaces](https://learn.microsoft.com/windows/win32/fileio/naming-a-file), [Maximum Path Length Limitation](https://learn.microsoft.com/windows/win32/fileio/maximum-file-path-limitation).

## Шаг 1. Пойми файловую систему и модель прав

- **NTFS** поддерживает ACL (разрешения), альтернативные потоки данных (ADS), журналирование транзакций метаданных, сжатие, шифрование EFS, квоты, точки повторной обработки (reparse points), жёсткие ссылки, разреженные файлы, журнал USN и чувствительность к регистру для отдельных каталогов.
- **FAT32/exFAT** не поддерживают ACL, ADS, EFS и журналирование: права задаются только на уровне общей папки SMB. **ReFS** имеет отличия от NTFS (проверяй документацию для конкретных функций).
- **Дескриптор безопасности** содержит владельца, группу, DACL (список управления доступом: разрешения и запреты) и SACL (аудит). Каждая запись ACE содержит SID, маску прав, тип (allow/deny/audit) и флаги наследования.
- **Наследование:** ACE родителя с флагами `(OI)` (объекты), `(CI)` (контейнеры), `(IO)` (только наследование), `(NP)` (не распространять) наследуются дочерними объектами. Унаследованные ACE помечаются `(I)`. Канонический порядок ACE: явные запреты → явные разрешения → унаследованные запреты → унаследованные разрешения. Запрет имеет приоритет над разрешением.
- **Эффективные права** пользователя — объединение разрешений всех его SID (пользователь, группы, `Everyone`, `Authenticated Users`, сеанс входа) за вычетом запретов. Владелец неявно получает `READ_CONTROL` и `WRITE_DAC` (может менять DACL). Члены группы Administrators могут взять владение объектом.
- Права на общий ресурс SMB действуют только при сетевом доступе; при локальном доступе проверяется только NTFS. При сетевом доступе эффективны **одновременно** оба набора: побеждает более строгий (пересечение прав SMB и NTFS).
- Владельцем системных файлов часто является `NT SERVICE\TrustedInstaller`. Не меняй владельца и права системных каталогов без крайней необходимости — это ломает обслуживание Windows (`sfc`, обновления).

## Шаг 2. Смотри и меняй права через `icacls`

```bat
rem Просмотр ACL
icacls "C:\Data"
icacls "C:\Data\file.txt" /Q

rem Выдать разрешение с наследованием на каталог и его содержимое
icacls "C:\Data" /grant "DOMAIN\User:(OI)(CI)M"
icacls "C:\Data" /grant "BUILTIN\Users:(OI)(CI)RX"

rem Заменить ранее выданное явное разрешение (а не добавить к нему)
icacls "C:\Data" /grant:r "DOMAIN\User:(OI)(CI)RX"

rem Запретить конкретное право (используй редко: запрет перекрывает все разрешения)
icacls "C:\Data" /deny "DOMAIN\User:(W)"

rem Удалить запись SID (все, только разрешения или только запреты)
icacls "C:\Data" /remove "DOMAIN\User"
icacls "C:\Data" /remove:g "DOMAIN\User"
icacls "C:\Data" /remove:d "DOMAIN\User"

rem Наследование
icacls "C:\Data" /inheritance:e
icacls "C:\Data" /inheritance:d
icacls "C:\Data" /inheritance:r

rem Владелец, сброс к унаследованным правам
icacls "C:\Data" /setowner "DOMAIN\User" /t /c
icacls "C:\Data" /reset /t /c

rem Сохранить и восстановить DACL
icacls "C:\Data\*" /save "C:\Backup\Data-acl.txt" /t
icacls "C:\Data" /restore "C:\Backup\Data-acl.txt" /c
```

- `/inheritance:d` отключает наследование и **копирует** унаследованные ACE в явные; `/inheritance:r` отключает наследование и **удаляет** унаследованные ACE; `/inheritance:e` включает наследование обратно.
- Простые права: `N` (нет доступа), `F` (полный), `M` (изменение), `RX` (чтение и выполнение), `R` (чтение), `W` (запись), `D` (удаление). Расширенные права задаются в скобках списком: `(DE)`, `(RC)`, `(WDAC)`, `(WO)`, `(S)`, `(RD)`, `(WD)`, `(AD)`, `(REA)`, `(WEA)`, `(X)`, `(DC)`, `(RA)`, `(WA)` и др.
- Флаги наследования: `(OI)`, `(CI)`, `(IO)`, `(NP)`, признак унаследованного ACE — `(I)`.
- `/T` — рекурсивно по подкаталогам, `/C` — продолжать при ошибках, `/L` — действовать на саму ссылку, а не на её цель, `/Q` — без вывода успехов.
- Числовой SID указывай с `*` в начале: `icacls file /grant *S-1-5-32-545:(RX)`.
- `icacls /save` сохраняет DACL (без владельца и SACL) в текстовый файл, `/restore` применяет его к файлам в каталоге (файл должен быть создан с тем же относительным путём). Для переноса с владельцем используй `robocopy /copyall` или `Get-Acl`/`Set-Acl`.
- Избегай явных запретов (`/deny`) без необходимости: они усложняют диагностику и перекрывают все разрешения, включая будущие.

## Шаг 3. PowerShell: `Get-Acl` и `Set-Acl`

```powershell
# Просмотр
$acl = Get-Acl -LiteralPath 'C:\Data'
$acl.Access | Format-Table IdentityReference, FileSystemRights, AccessControlType, IsInherited, InheritanceFlags
$acl.AccessToString

# Отключить наследование и удалить унаследованные правила
$acl.SetAccessRuleProtection($true, $false)

# Добавить разрешение (изменение для контейнеров и объектов)
$rule = New-Object System.Security.AccessControl.FileSystemAccessRule(
    'DOMAIN\User',
    'Modify',
    'ContainerInherit,ObjectInherit',
    'None',
    'Allow')
$acl.AddAccessRule($rule)

# Заменить существующее явное правило для того же SID и типа
# $acl.SetAccessRule($rule)

# Удалить явное правило
# $acl.RemoveAccessRule($rule)

Set-Acl -LiteralPath 'C:\Data' -AclObject $acl

# Проверка после изменения
(Get-Acl -LiteralPath 'C:\Data').Access | Where-Object IsInherited -eq $false
```

- `FileSystemRights`: `Read`, `ReadAndExecute`, `Write`, `Modify`, `FullControl`, `ListDirectory`, `ReadData`, `WriteData`, `AppendData`, `ExecuteFile`, `Delete`, `DeleteSubdirectoriesAndFiles`, `TakeOwnership`, `ChangePermissions`, `Synchronize`.
- `InheritanceFlags`: `None`, `ContainerInherit`, `ObjectInherit`; `PropagationFlags`: `None`, `NoPropagateInherit`, `InheritOnly`; `AccessControlType`: `Allow`, `Deny`.
- `$acl.SetAccessRuleProtection($true, $false)` — отключить наследование и удалить унаследованные ACE; второй аргумент `$true` сохранит унаследованные ACE как явные.
- `$acl.Access` содержит и унаследованные, и явные правила; для фильтрации используй `IsInherited`.
- `Set-Acl` требует права `WRITE_DAC` или владения объектом. Для изменения владельца: `$acl.SetOwner([System.Security.Principal.NTAccount]'BUILTIN\Administrators')`, затем `Set-Acl`.
- Те же командлеты работают с реестром (`HKLM:\...`) и другими провайдерами с ACL; типы правил отличаются (`RegistryAccessRule`, `RegistryRights`).

## Шаг 4. Владение и привилегии

```bat
rem Взять владение каталогом и всем содержимым (от имени группы Administrators)
takeown /f "C:\Data" /r /a /d y

rem Затем выдать себе права на чтение и запись
icacls "C:\Data" /grant "BUILTIN\Administrators:(OI)(CI)F" /t /c
```

- `takeown /f <путь> /r /a /d y`: `/r` — рекурсивно, `/a` — передать владение группе Administrators (иначе текущему пользователю), `/d y` — автоматически подтверждать запросы в неинтерактивном режиме. Требует прав администратора.
- `takeown` меняет только владельца, но не выдаёт разрешения: после него выдай права через `icacls` или `Set-Acl`.
- Взятие владения основано на привилегии `SeTakeOwnershipPrivilege`, которая есть у администраторов, но включается только в повышенном процессе. Проверь `whoami /priv`: привилегии `SeTakeOwnershipPrivilege`, `SeBackupPrivilege`, `SeRestorePrivilege`, `SeDebugPrivilege` опасны — используй их только по назначению.
- Привилегии `SeBackupPrivilege` и `SeRestorePrivilege` позволяют обходить проверку ACL при резервном копировании и восстановлении (например, `robocopy /b` или `/zb`).
- Эффективные права проверяй вкладкой «Эффективный доступ» в «Дополнительных параметрах безопасности» (`icacls` и `Get-Acl` показывают ACL, но не вычисляют итоговые права), а также утилитой AccessChk (Sysinternals).
- Не меняй владельца системных файлов без необходимости. Если это всё же произошло, верни `NT SERVICE\TrustedInstaller` с помощью средств восстановления прав и привилегий администратора/системы; проще — восстановить файлы через `sfc`/обновление.

## Шаг 5. Общие ресурсы SMB

```powershell
# Создание общей папки с разграничением доступа и шифрованием SMB
New-SmbShare -Name 'Data' -Path 'D:\Data' `
    -ReadAccess 'DOMAIN\Users' `
    -ChangeAccess 'DOMAIN\Editors' `
    -FullAccess 'BUILTIN\Administrators' `
    -Description 'Общие данные' `
    -FolderEnumerationMode AccessBased `
    -EncryptData $true

Get-SmbShare
Get-SmbShareAccess -Name 'Data'

Grant-SmbShareAccess -Name 'Data' -AccountName 'DOMAIN\Auditors' -AccessRight Read
Revoke-SmbShareAccess -Name 'Data' -AccountName 'DOMAIN\Auditors' -Force

Set-SmbShare -Name 'Data' -EncryptData $true -Force
Remove-SmbShare -Name 'Data' -Force
```

- Права общего ресурса: `Read`, `Change`, `Full` (`-ReadAccess`, `-ChangeAccess`, `-FullAccess`, `-NoAccess`). Это отдельный уровень прав, не заменяющий NTFS. При доступе по сети проверяются оба.
- `-FolderEnumerationMode AccessBased` включает перечисление с учётом прав (пользователь не видит недоступные файлы), `-EncryptData $true` включает шифрование SMB для этого ресурса (SMB3).
- Административные ресурсы `C$`, `ADMIN$`, `IPC$` создаются системой скрытыми (суффикс `$`); не отключай их без понимания последствий для удалённого администрирования и резервного копирования.
- Настройки сервера и клиента SMB:

```powershell
Get-SmbServerConfiguration | Select-Object EnableSMB1Protocol, EnableSMB2Protocol, EncryptData, RequireSecuritySignature, EnableSecuritySignature, RejectUnencryptedAccess
Get-SmbClientConfiguration | Select-Object RequireSecuritySignature, EnableSecuritySignature
```

  SMB1 следует держать отключённым (`Set-SmbServerConfiguration -EnableSMB1Protocol $false -Confirm:$false`), если он не нужен устаревшим устройствам. Не отключай протоколы и подпись без проверки совместимости.
- Подключение к общей папке: `net use Z: \\server\share /persistent:no` (при запросе пароля используй `*`, не передавай пароль в командной строке), `New-PSDrive -Name Z -PSProvider FileSystem -Root \\server\share -Credential (Get-Credential)`, `New-SmbMapping`. Не сохраняй учётные данные в открытом виде; используй Credential Manager (см. [безопасность](security.md)).
- Просмотр открытых файлов и сеансов на сервере: `Get-SmbOpenFile`, `Get-SmbSession`, при необходимости `Close-SmbOpenFile -FileId <id> -Force` или `Close-SmbSession -SessionId <id> -Force` (закрытие прерывает работу пользователя — делай осознанно).

## Шаг 6. Альтернативные потоки данных (ADS)

```powershell
cmd /c dir /r C:\Downloads\file.zip
Get-Item -LiteralPath 'C:\Downloads\file.zip' -Stream *
Get-Content -LiteralPath 'C:\Downloads\file.zip' -Stream 'Zone.Identifier'
Remove-Item -LiteralPath 'C:\Downloads\file.zip' -Stream 'Zone.Identifier'
Unblock-File -LiteralPath 'C:\Downloads\file.zip'
```

- NTFS-файл может содержать несколько потоков: основной `:$DATA` и дополнительные (например, `Zone.Identifier`). Проводник и `dir` без `/r` их не показывают; `dir /r`, `Get-Item -Stream *`, `streams.exe` (Sysinternals) их видят.
- **`Zone.Identifier`** — метка происхождения файла (Mark of the Web), которую ставят браузеры и другие загрузчики. Содержит секцию `[ZoneTransfer]` с `ZoneId`: `0` — локальный компьютер, `1` — локальная интрасеть, `2` — доверенные сайты, `3` — интернет, `4` — ограниченные сайты; также могут быть `HostUrl` и `ReferrerUrl`. Метка влияет на `RemoteSigned`, SmartScreen, защищённый просмотр Office и другие проверки. `Unblock-File` удаляет метку.
- Потоки используются некоторыми приложениями для метаданных, но также для сокрытия данных. При аудите ищи неожиданные потоки (`Get-ChildItem -Recurse -Stream *` с фильтром по имени, `streams.exe -s`).
- `robocopy` копирует альтернативные потоки; флаг `X` в `/copy:<флаги>` исключает их копирование. `Copy-Item` и Проводник могут вести себя по-разному — проверяй результат.
- Некоторые программы и антивирусы могут блокировать запись в ADS; не удаляй `Zone.Identifier` у файлов, если не уверен в их происхождении.

## Шаг 7. Символические ссылки, junction и жёсткие ссылки

```bat
rem Символическая ссылка на файл и на каталог
mklink C:\Link\file.txt C:\Data\file.txt
mklink /D C:\Link\Data C:\Data

rem Junction (только каталоги, локальные тома)
mklink /J C:\Link\DataJunction C:\Data

rem Жёсткая ссылка на файл (в пределах одного тома)
mklink /H C:\Data\file-hard.txt C:\Data\file.txt
```

```powershell
New-Item -ItemType SymbolicLink -Path 'C:\Link\Data' -Target 'C:\Data'
New-Item -ItemType Junction -Path 'C:\Link\DataJunction' -Target 'C:\Data'
New-Item -ItemType HardLink -Path 'C:\Data\file-hard.txt' -Target 'C:\Data\file.txt'
Get-Item -LiteralPath 'C:\Link\Data' | Select-Object FullName, LinkType, Target
fsutil reparsepoint query 'C:\Link\DataJunction'
cmd /c dir /AL C:\Link
```

Свойства `LinkType` и `Target` у объектов файловой системы доступны в PowerShell 6+; в Windows PowerShell 5.1 используй `fsutil reparsepoint query` или `dir /AL`.

- Символическая ссылка может указывать на файл или каталог, локальный или сетевой путь; создание требует привилегии `SeCreateSymbolicLinkPrivilege` (права администратора или включённого режима разработчика в параметрах Windows).
- Junction (`/J`) — точка повторной обработки только для каталогов в пределах локальных томов, без административных привилегий (достаточно прав на запись в каталог). Жёсткая ссылка (`/H`) — второе имя для файла на том же томе, тоже без административных прав.
- Ссылки опасны при массовых операциях: рекурсивное копирование или удаление может пойти по ссылке и затронуть цель. `robocopy /sl` и `/sj` копируют саму ссылку, а не её цель; `icacls /L` меняет ACL ссылки, а не цели; `Remove-Item` на junction удаляет ссылку, а не содержимое цели, но сторонние утилиты могут вести себя иначе.
- При аудите ищи подозрительные ссылки в каталогах, доступных на запись непривилегированным пользователям (атаки через подмену путей и symlink-атаки на привилегированные процессы).
- `fsutil reparsepoint delete <путь>` удаляет точку повторной обработки.

## Шаг 8. Длинные пути

- Предел `MAX_PATH` — 260 символов, включая завершающий нуль. Длина компонента пути — обычно 255 символов. Ограничение действует для многих Win32-функций и приложений, даже если NTFS допускает больше.
- **Префикс `\\?\`** снимает ограничение (до примерно 32 767 символов) для Unicode-версий функций, но отключает нормализацию: путь должен быть абсолютным, нельзя использовать `/`, `.` и `..`. Для UNC-путей используется `\\?\UNC\server\share\...`:

```bat
dir "\\?\C:\VeryLongPath\...\file.txt"
copy "\\?\C:\VeryLongPath\file.txt" "\\?\D:\Backup\file.txt"
```

- **Длинные пути без префикса** (Windows 10 1607+): нужно одновременно включить `LongPathsEnabled` (`REG_DWORD = 1` в `HKLM\SYSTEM\CurrentControlSet\Control\FileSystem`) и добавить в манифест приложения элемент `<longPathAware>true</longPathAware>`. Значение кэшируется процессом при первом обращении к файловым функциям; для уже запущенных процессов может потребоваться перезапуск. Групповая политика: «Конфигурация компьютера → Административные шаблоны → Система → Файловая система → Включить длинные пути Win32».
- В .NET (Core) длинные пути поддерживаются при включённом `LongPathsEnabled`, но проверяй поведение конкретной версии, сторонних библиотек и упаковщиков. Префикс `\\?\` работает независимо от настройки.
- `robocopy` и современные версии PowerShell/7-Zip/Git (при `core.longpaths=true`) обычно справляются с длинными путями; старые программы и `cmd`-утилиты — нет. Проверяй инструменты на тестовом длинном пути.
- `GetFinalPathNameByHandleW` возвращает канонический путь (часто с префиксом `\\?\`); для отображения пользователю снимай префикс при необходимости.

## Шаг 9. Атрибуты, `robocopy` и коды возврата

```bat
attrib "C:\Data\file.txt"
attrib +h +s "C:\Data\hidden.dat"
attrib -r -a "C:\Data\file.txt"
attrib /s /d +a "C:\Data\*"
dir /a C:\Data
```

- Атрибуты: `R` (только чтение), `A` (архивный), `S` (системный), `H` (скрытый), `I` (не индексируется). В PowerShell: `(Get-Item -LiteralPath file).Attributes`, `(Get-Item -LiteralPath file).Attributes = 'Hidden,ReadOnly'`. Атрибуты — не замена ACL: скрытый файл доступен по имени.
- `robocopy` подробно описан в [PowerShell и командной строке](powershell-cli.md): ключи `/e`, `/mir`, `/copy`, `/r`, `/w`, `/mt`, `/log`, `/xd`, `/xf`, `/sl`, `/sj`. Помни: по умолчанию `/r:1000000 /w:30`, всегда задавай `/r` и `/w`.
- Коды возврата `robocopy`: битовая маска `0` (нечего копировать), `1` (скопировано), `2` (лишние файлы), `4` (несовпадения), `8` (ошибки копирования), `16` (серьёзная ошибка); коды складываются. Успех — код меньше 8; `>= 8` — ошибка. В PowerShell проверяй `$LASTEXITCODE -ge 8`.
- Для копирования с сохранением прав и владельца нужны `/copyall` или `/copy:DATSOU` и соответствующие привилегии (`SeBackupPrivilege`/`SeRestorePrivilege`); `/mir` и `/purge` удаляют лишнее в приёмнике — сначала проверь пути.
- `Get-Volume`, `Get-Partition`, `Get-Disk`, `Get-PhysicalDisk` показывают диски и тома; `fsutil fsinfo volumeinfo C:` — сведения о файловой системе, `fsutil volume diskfree C:` — свободное место. `diskpart` и `format` разрушительны — применяй только с явным подтверждением и резервной копией.

## Шаг 10. Блокировки файлов

```powershell
# Кто держит файл (Sysinternals handle.exe, нужны права администратора)
handle.exe -a "C:\Data\file.txt"
handle.exe -p 1234

# Открытые файлы через SMB
Get-SmbOpenFile | Where-Object Path -like 'D:\Data\*'
Get-SmbSession

# Ресурсы монитора ресурсов
resmon.exe
```

- При ошибке «Файл используется другим процессом» (`ERROR_SHARING_VIOLATION`, 32; `ERROR_LOCK_VIOLATION`, 33) найди держателя:
  - `handle.exe` (Sysinternals) — поиск дескрипторов по имени файла или PID; для чужих процессов нужны права администратора;
  - Process Explorer → `Ctrl+F` (Find Handle or DLL) — графический поиск;
  - Resource Monitor (`resmon.exe`) → вкладка «ЦП» → «Связанные дескрипторы» → поиск;
  - `Get-SmbOpenFile` и `Get-SmbSession` — для файлов, открытых по сети;
  - `openfiles /query` — работает, если включено глобальное отслеживание (`openfiles /local on`, требуется перезагрузка); по умолчанию видит не все локальные открытия;
  - Restart Manager API (`RmStartSession`, `RmRegisterResources`, `RmGetList`, `RmEndSession`) — штатный способ установщиков узнать, какие процессы держат файлы.
- Не завершай процесс вслепую: сохрани данные пользователя, проверь, что процесс не системный, и предпочти штатное закрытие приложения. Для служб и задач см. [службы и планировщик заданий](services-tasks.md).
- Проверка, открыт ли файл на запись, из скрипта: попробуй открыть его с `[IO.File]::Open($path, 'Open', 'ReadWrite', 'None')` в `try/finally` и корректно закрой; не используй этот приём для длительного удержания.

## Чек-лист

- [ ] Определены файловая система, владелец и наследование прав; изменение затрагивает минимальный набор объектов.
- [ ] Права проверены до и после (`icacls`, `Get-Acl`, вкладка «Эффективный доступ»), запреты не добавлены без необходимости.
- [ ] Для изменения прав использован `icacls` или `Set-Acl`, для смены владельца — `takeown`/`icacls /setowner` с пониманием привилегий.
- [ ] Системные файлы и владелец `TrustedInstaller` не затронуты без крайней необходимости.
- [ ] Для общих ресурсов проверены и права SMB, и NTFS; шифрование и подпись SMB настроены по требованиям.
- [ ] Проверены альтернативные потоки (особенно `Zone.Identifier`), ссылки и junction в затрагиваемых каталогах.
- [ ] Учтены длинные пути (`\\?\`, `LongPathsEnabled`, манифест) и ограничения выбранных утилит.
- [ ] Сделана резервная копия ACL (`icacls /save` или `Get-Acl`) и проверен откат.
