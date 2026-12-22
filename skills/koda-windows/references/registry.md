# Реестр Windows

Руководство по структуре реестра, 32- и 64-битным представлениям, работе через `reg.exe` и PowerShell, правам на ключи, `.reg`-файлам и резервному копированию. Официальный справочник по командам — [reg](https://learn.microsoft.com/windows-server/administration/windows-commands/reg), по API — [Registry Functions](https://learn.microsoft.com/windows/win32/sysinfo/registry-functions), по перенаправлению — [Registry Redirector](https://learn.microsoft.com/windows/win32/winprog64/registry-redirector).

## Шаг 1. Реши, подходит ли реестр

Реестр — база конфигурации Windows и приложений, а не универсальное хранилище настроек.

- **Уместно:** параметры интеграции с ОС (сопоставления COM, ассоциации файлов, записи об удалении программ, политики, автозагрузка), параметры служб и драйверов (через SCM, а не прямой правкой), настройки пользователя, которые читают WinAPI и системные компоненты.
- **Неуместно:** конфигурация приложения (пороги, списки, пути, формат вывода) — храни её в файлах в `%APPDATA%`, `%LOCALAPPDATA%` или `%PROGRAMDATA%`; общие данные между пользователями и машинами — в базе данных или отдельной службе; секреты и пароли — в Credential Manager, DPAPI, SecretManagement или хранилище секретов (см. [безопасность](security.md)); большие объёмы и журналы — в файлах.
- Не храни в реестре пароли в открытом виде: ключи `HKCU` обычно читает сам пользователь, а `HKLM` — администраторы и SYSTEM.
- Для конфигурации служб используй `sc.exe`/PowerShell, для ассоциаций файлов — `HKLM\SOFTWARE\Classes` и `SHChangeNotify`, для COM — регистрацию через `regsvr32`/установщик, а не ручную правку `HKCR`.

## Шаг 2. Разберись в структуре

Корневые кусты (корни):

| Корень | Содержимое |
|--------|------------|
| `HKEY_LOCAL_MACHINE` (`HKLM`) | Параметры компьютера: `SOFTWARE`, `SYSTEM` (включая `CurrentControlSet`), `SAM`, `SECURITY`, `HARDWARE` (волатильный), `BCD00000000` |
| `HKEY_CURRENT_USER` (`HKCU`) | Параметры текущего пользователя; соответствует `HKU\<SID пользователя>` |
| `HKEY_USERS` (`HKU`) | Профили загруженных пользователей (по SID), а также `.DEFAULT` |
| `HKEY_CLASSES_ROOT` (`HKCR`) | Объединённое представление `HKLM\SOFTWARE\Classes` и `HKCU\SOFTWARE\Classes` (пользовательские записи имеют приоритет) |
| `HKEY_CURRENT_CONFIG` (`HKCC`) | Волатильное представление текущего аппаратного профиля (`HKLM\SYSTEM\CurrentControlSet\Hardware Profiles\Current`) |

Особенности:

- `HKLM\SYSTEM\CurrentControlSet` — символическая ссылка на один из `ControlSet00N`, номер выбирается по `HKLM\SYSTEM\Select\Current`. В скриптах используй `CurrentControlSet`, а не конкретный `ControlSet001`.
- Кусты хранятся в файлах: `C:\Windows\System32\config\SOFTWARE`, `SYSTEM`, `SAM`, `SECURITY`, `DEFAULT`; профили пользователей — `C:\Users\<имя>\NTUSER.DAT` и `...\AppData\Local\Microsoft\Windows\UsrClass.dat`.
- `SAM` (локальные учётные записи) и `SECURITY` (секреты LSA) защищены: доступ к ним есть только у SYSTEM, а резервное копирование требует соответствующих привилегий.
- Ключи и имена значений нечувствительны к регистру. Значение с пустым именем — значение по умолчанию (в интерфейсе `regedit` отображается как `(Default)`).
- Типы значений: `REG_SZ` (строка), `REG_EXPAND_SZ` (строка с `%переменными%`), `REG_MULTI_SZ` (список строк), `REG_DWORD` (32 бита), `REG_QWORD` (64 бита), `REG_BINARY`, `REG_NONE`, реже `REG_LINK`. Всегда проверяй тип при чтении: неверный тип — источник ошибок и переполнений.
- Не рассчитывай на `C:\Windows\System32\config\RegBack`: начиная с Windows 10 1803 автоматическое резервное копирование кустов в этот каталог отключено по умолчанию.

## Шаг 3. Учитывай 32- и 64-битные представления

На 64-битной Windows 32-битные приложения видят отдельное логическое представление части реестра:

- Перенаправленные ключи (в первую очередь `HKLM\SOFTWARE`) для 32-битных процессов отображаются в физическое расположение `HKLM\SOFTWARE\WOW6432Node`. Часть ключей является общей для обеих разрядностей и не перенаправляется (перечень — [Registry Keys Affected by WOW64](https://learn.microsoft.com/windows/win32/winprog64/shared-registry-keys)).
- На ARM64 для 32-битных ARM-приложений существует отдельное представление `WowAA32Node`.
- Физические пути `WOW6432Node` и `WowAA32Node` зарезервированы системой: **не обращайся к ним напрямую**, выбирай представление через API или флаг.
- WOW64 также подменяет в некоторых строковых значениях `%ProgramFiles%` на `%ProgramFiles(x86)%`, а `system32` на `syswow64`; на это влияет флаг `KEY_WOW64_64KEY`.
- Способы выбрать представление:
  - WinAPI: `RegOpenKeyExW` с `KEY_WOW64_64KEY` или `KEY_WOW64_32KEY`.
  - `reg.exe`: `/reg:64` или `/reg:32`.
  - .NET: `RegistryKey.OpenBaseKey(RegistryHive.LocalMachine, RegistryView.Registry64)` (или `Registry32`, `Default`).
  - PowerShell: 64-битный `powershell.exe`/`pwsh.exe` видит 64-битное представление, 32-битный — 32-битное. У командлетов провайдера реестра нет параметра представления — для явного выбора используй `reg.exe /reg:32|/reg:64` или `Microsoft.Win32.RegistryKey` с `RegistryView`.
- Приложение, устанавливаемое в 32-битном варианте, должно писать свои параметры в 32-битное представление (или явно выбирать его), иначе 64-битная и 32-битная версии не увидят настройки друг друга.

## Шаг 4. Используй `reg.exe`

Команды `reg` работают из `cmd` и PowerShell; в PowerShell вызывай `reg.exe` (или `reg`) с теми же аргументами. Справка: `reg query /?`, `reg add /?`.

```bat
rem Чтение значения (ключа, списка значений, с рекурсией)
reg query "HKLM\SOFTWARE\Vendor\App" /v Version
reg query "HKLM\SOFTWARE\Vendor\App" /s
reg query "HKLM\SOFTWARE\Vendor\App" /ve
reg query "HKLM\SOFTWARE\Vendor\App" /reg:32 /v InstallDir
reg query "HKLM\SOFTWARE\Vendor\App" /f "строка" /s /d

rem Создание ключа и значения (для строковых данных кавычки обязательны)
reg add "HKLM\SOFTWARE\Vendor\App" /v Version /t REG_SZ /d "1.2.3" /f
reg add "HKLM\SOFTWARE\Vendor\App" /v Enabled /t REG_DWORD /d 1 /f
reg add "HKCU\Software\Vendor\App" /v Path /t REG_EXPAND_SZ /d "%LOCALAPPDATA%\Vendor" /f
reg add "HKLM\SOFTWARE\Vendor\App" /reg:64 /v Flag /t REG_DWORD /d 1 /f

rem Удаление значения или ключа
reg delete "HKLM\SOFTWARE\Vendor\App" /v OldValue /f
reg delete "HKLM\SOFTWARE\Vendor\App\Obsolete" /f
reg delete "HKLM\SOFTWARE\Vendor\App" /va /f

rem Экспорт, импорт, резервная копия и восстановление
reg export "HKLM\SOFTWARE\Vendor\App" "C:\Backup\app.reg" /y
reg import "C:\Backup\app.reg"
reg save "HKLM\SOFTWARE\Vendor\App" "C:\Backup\app.hiv" /y
reg restore "HKLM\SOFTWARE\Vendor\App" "C:\Backup\app.hiv"
```

Полезно знать:

- `reg add` без `/f` запросит подтверждение при перезаписи значения. Для автоматизации `/f` нужен, но применяй его осознанно.
- `/t` задаёт тип (`REG_SZ`, `REG_EXPAND_SZ`, `REG_MULTI_SZ`, `REG_DWORD`, `REG_QWORD`, `REG_BINARY`, `REG_NONE`). Для `REG_MULTI_SZ` строки разделяются `\0` в данных.
- `/d` с пустой строкой создаёт пустое значение; для удаления значения используй `/v` с `reg delete`, а не `/d ""`.
- `reg import` добавляет и перезаписывает значения, но **не удаляет** ключи и значения, отсутствующие в файле. Для полного удаления используй `reg delete` или `[-Ключ]` в `.reg`.
- `reg save` сохраняет ключ с подключами и значениями в двоичный куст (включая дескрипторы безопасности), `reg restore` восстанавливает его в существующий ключ. Для защищённых кустов (`SAM`, `SECURITY`) и операций резервного копирования/восстановления требуются права и привилегии резервного копирования.
- `reg load HKLM\TempHive "C:\Backup\app.hiv"` подключает куст для просмотра вне системы или переноса; после работы обязательно `reg unload HKLM\TempHive`.
- `reg query` возвращает код 0 при успехе и 1, если ключ или значение не найдены — проверяй `$LASTEXITCODE`/`ERRORLEVEL`.

## Шаг 5. Работай через PowerShell

```powershell
# Чтение
Get-ItemProperty -Path 'HKLM:\SOFTWARE\Vendor\App' -Name 'Version'
Get-ItemPropertyValue -Path 'HKLM:\SOFTWARE\Vendor\App' -Name 'Version'
(Get-ItemProperty -Path 'HKLM:\SOFTWARE\Vendor\App').Version
Get-ChildItem -Path 'HKLM:\SOFTWARE\Vendor\App' -Recurse

# Запись
New-Item -Path 'HKCU:\Software\Vendor\App' -Force | Out-Null
New-ItemProperty -Path 'HKCU:\Software\Vendor\App' -Name 'Version' -Value '1.2.3' -PropertyType String -Force
Set-ItemProperty -Path 'HKCU:\Software\Vendor\App' -Name 'Enabled' -Value 1 -Type DWord
Remove-ItemProperty -Path 'HKCU:\Software\Vendor\App' -Name 'OldValue'

# Проверка существования
Test-Path -LiteralPath 'HKLM:\SOFTWARE\Vendor\App'

# Значение по умолчанию (пустое имя) через .NET
$key = [Microsoft.Win32.Registry]::LocalMachine.OpenSubKey('SOFTWARE\Vendor\App', $false)
$key.GetValue('')
$key.Close()
```

Замечания:

- `-PropertyType` у `New-ItemProperty` принимает `String`, `ExpandString`, `MultiString`, `DWord`, `QWord`, `Binary`, `None`. У `Set-ItemProperty` для провайдера реестра есть динамический параметр `-Type` (например, `-Type DWord`).
- Путь можно задавать как `HKLM:\...`, `HKCU:\...` или `Registry::HKEY_LOCAL_MACHINE\...`. Провайдер реестра не даёт выбрать 32/64-битное представление — используй `reg.exe` или .NET `RegistryView`.
- `Get-ItemProperty` возвращает объект, в котором кроме значений есть служебные свойства `PSPath`, `PSParentPath`, `PSChildName`, `PSDrive`, `PSProvider`; не перечисляй их как значения реестра.
- Для 64-битного представления из 32-битного процесса:

```powershell
$base = [Microsoft.Win32.RegistryKey]::OpenBaseKey(
    [Microsoft.Win32.RegistryHive]::LocalMachine,
    [Microsoft.Win32.RegistryView]::Registry64)
$key = $base.OpenSubKey('SOFTWARE\Vendor\App', $false)
$value = $key.GetValue('Version', $null, [Microsoft.Win32.RegistryValueOptions]::DoNotExpandEnvironmentNames)
$key.Dispose()
$base.Dispose()
```

- Для изменения прав и владельца ключа используй `Get-Acl`/`Set-Acl` или `RegistrySecurity`/`RegistryAccessRule` с `RegistryRights` (`ReadKey`, `WriteKey`, `CreateSubKey`, `Delete`, `TakeOwnership`, `ChangePermissions`, `QueryValues`, `SetValue`, `EnumerateSubKeys`, `FullControl`).
- Не забывай закрывать ключи (`Close()`/`Dispose()`) — иначе получишь утечку дескрипторов и блокировку куста при `reg unload`.

## Права, владение и аудит ключей

```powershell
$acl = Get-Acl -Path 'HKLM:\SOFTWARE\Vendor\App'
$acl.Access | Format-Table IdentityReference, RegistryRights, AccessControlType, IsInherited

# Выдать чтение группе Users только на чтение
$rule = New-Object System.Security.AccessControl.RegistryAccessRule(
    'BUILTIN\Users', 'ReadKey', 'ContainerInherit', 'None', 'Allow')
$acl.AddAccessRule($rule)
Set-Acl -Path 'HKLM:\SOFTWARE\Vendor\App' -AclObject $acl
```

- Владелец ключа может менять DACL. Чтобы сменить владельца, нужно право `WRITE_OWNER` или привилегия `SeTakeOwnershipPrivilege` (у администраторов она есть, но включается только в повышенном процессе). Проверить привилегии: `whoami /priv`.
- Через `regedit` права и владелец меняются в «Разрешения» → «Дополнительно»; для системных ключей владельцем часто является `NT SERVICE\TrustedInstaller` — не меняй его без крайней необходимости, это ломает обслуживание системы.
- Аудит доступа к ключу настраивается через SACL (`RegistrySecurity.SetAuditRule`, `RegistryAuditRule`) и политику аудита (`auditpol`, `secpol.msc`, см. [безопасность](security.md)); события — в журнале `Security` (например, 4657 — изменение значения, 4663 — доступ к объекту).
- Для массовой правки ACL реестра в старых сценариях встречается `regini.exe`; предпочитай ему `Get-Acl`/`Set-Acl` или установщик с явной моделью прав. Сторонние утилиты (`SetACL`, `subinacl`) используй только при понимании последствий.

## `.reg`-файлы

Формат:

```reg
Windows Registry Editor Version 5.00

[HKEY_LOCAL_MACHINE\SOFTWARE\Vendor\App]
"Version"="1.2.3"
"Enabled"=dword:00000001
"Path"=hex(2):25,00,4c,00,4f,00,43,00,41,00,4c,00,41,00,50,00,50,00,44,00,41,00,54,00,41,00,25,00,00,00
"List"=hex(7):61,00,00,00,62,00,00,00,00,00
"Binary"=hex:de,ad,be,ef
"Qword"=hex(b):01,00,00,00,00,00,00,00

[HKEY_CURRENT_USER\Software\Vendor\App]
"OldValue"=-

[-HKEY_LOCAL_MACHINE\SOFTWARE\Vendor\Obsolete]
```

Правила:

- Заголовок `Windows Registry Editor Version 5.00`; устаревший формат `REGEDIT4` — только ANSI. Файл версии 5.00 сохраняй в UTF-16 LE с BOM (как экспортирует `regedit`); иначе возможны ошибки импорта.
- `@="значение"` задаёт значение по умолчанию; `"Имя"=-` удаляет значение; `[-Ключ]` удаляет ключ со всеми подключами.
- В строках экранируй `\` как `\\` и `"` как `\"`. `dword:` — 8 шестнадцатеричных цифр; `hex:` — байты; `hex(2):` — `REG_EXPAND_SZ` в UTF-16 LE с завершающим нулём; `hex(7):` — `REG_MULTI_SZ` (строки, разделённые нулями, в конце два нуля); `hex(b):` — `REG_QWORD` (8 байт, little-endian).
- Импорт: `reg import file.reg` или `regedit.exe /s file.reg` (тихий режим). Для `HKLM` нужны права администратора. Импорт объединяет данные и не удаляет лишние ключи, если они не помечены `-`.
- `.reg` из недоверенного источника — потенциально опасный файл: он может менять политики безопасности, автозагрузку, ассоциации и параметры служб. Просматривай содержимое перед импортом и проверяй на тестовой машине.
- Для экспорта только текстовых значений удобен `reg export`; для точного переноса с правами — `reg save`/`reg restore`.

## Резервные копии перед изменением

**Правило: сначала резервная копия, потом изменение.** Готовый сценарий — в [assets/registry-backup.ps1](../assets/registry-backup.ps1).

```powershell
$stamp = Get-Date -Format 'yyyyMMdd-HHmmss'
New-Item -ItemType Directory -Path 'C:\Backup\Registry' -Force | Out-Null

# Текстовая копия ключа (без ACL), удобна для просмотра и reg import
reg export 'HKLM\SOFTWARE\Vendor\App' "C:\Backup\Registry\app-$stamp.reg" /y

# Двоичный куст (с правами), восстанавливается через reg restore
reg save 'HKLM\SOFTWARE\Vendor\App' "C:\Backup\Registry\app-$stamp.hiv" /y

# Проверь код возврата
if ($LASTEXITCODE -ne 0) { throw "Не удалось сохранить резервную копию: $LASTEXITCODE" }
```

- Экспортируй ключ **до** правки и проверяй, что файл создан и не пуст. Храни копию вне изменяемой машины, если правка рискованная.
- Для `HKCU` экспорт делай из сеанса того же пользователя (`HKCU` зависит от текущего профиля).
- `reg restore` заменяет содержимое существующего ключа данными из `.hiv`; после восстановления проверь значения и права.
- Для отката изменений ОС дополнительно подойдут точка восстановления (`Checkpoint-Computer`, см. [диагностику и производительность](diagnostics-performance.md)) и резервная копия системы.
- Не используй `regedit` вручную там, где можно написать воспроизводимый скрипт с проверками; для сложных изменений фиксируй исходные значения (`reg query ... > before.txt`) и итог (`reg query ... > after.txt`).

## Чек-лист

- [ ] Определено, действительно ли настройка должна жить в реестре, а не в файле конфигурации.
- [ ] Учтены редакция, разрядность процесса и нужное представление (`/reg:32`, `/reg:64`, `RegistryView`).
- [ ] Сделан экспорт (`reg export`) и/или двоичная копия (`reg save`) затрагиваемых ключей.
- [ ] Проверены типы значений и формат данных; нет секретов в открытом виде.
- [ ] Изменения минимальны, не затрагивают `WOW6432Node` напрямую и не меняют владельца системных ключей без необходимости.
- [ ] Результат проверен чтением (`reg query`, `Get-ItemProperty`) и откат возможен.
