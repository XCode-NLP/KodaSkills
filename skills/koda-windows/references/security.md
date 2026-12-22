# Безопасность Windows

Руководство по аудиту и усилению защиты Windows: учётные записи и привилегии, UAC, PowerShell и AMSI, AppLocker и WDAC, Defender, брандмауэр, BitLocker, Credential Guard, хранение секретов, подпись кода, аудит, проверка закрепления и сверка уязвимостей. Официальные источники: [Windows Security](https://learn.microsoft.com/windows/security/), [Microsoft Security Baselines](https://learn.microsoft.com/windows/security/operating-system-security/device-management/windows-security-configuration-framework/windows-security-baselines), [MSRC Security Update Guide](https://msrc.microsoft.com/update-guide), [NVD](https://nvd.nist.gov/), [CISA KEV](https://www.cisa.gov/known-exploited-vulnerabilities-catalog).

**Режим работы по умолчанию — только чтение и отчёт.** Не отключай защиту, не меняй политики, службы, права и реестр без явного запроса «исправь», «отключи», «примени». Любое изменение, снижающее защиту (исключение Defender, отключение проверки подписи, ослабление политики), фиксируй с причиной и сроком.

## Шаг 1. Инвентаризация окружения

```powershell
# Версия, редакция, сборка
Get-CimInstance Win32_OperatingSystem | Select-Object Caption, Version, BuildNumber, OSArchitecture
Get-ItemProperty 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion' |
    Select-Object ProductName, DisplayVersion, CurrentBuild, UBR, EditionID
Get-HotFix | Sort-Object InstalledOn -Descending | Select-Object -First 15

# Кто я и какие права
whoami /user
whoami /groups
whoami /priv
([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole(
    [Security.Principal.WindowsBuiltInRole]::Administrator)

# Состояние ключевых механизмов
Get-MpComputerStatus | Select-Object AntivirusEnabled, RealTimeProtectionEnabled, BehaviorMonitorEnabled, IsTamperProtected, AntivirusSignatureVersion, AntivirusSignatureLastUpdated
Get-NetFirewallProfile | Select-Object Name, Enabled, DefaultInboundAction, DefaultOutboundAction
Get-BitLockerVolume -ErrorAction SilentlyContinue | Select-Object MountPoint, VolumeStatus, ProtectionStatus, EncryptionMethod
Get-CimInstance -ClassName Win32_DeviceGuard -Namespace root\Microsoft\Windows\DeviceGuard |
    Select-Object VirtualizationBasedSecurityStatus, SecurityServicesRunning, SecurityServicesConfigured
```

Зафиксируй редакцию (от неё зависит доступность AppLocker, WDAC, Credential Guard, BitLocker), сборку и `UBR`, установленные обновления, состав локальных администраторов, антивирус (включая сторонний), брандмауэр, шифрование дисков, VBS/Credential Guard/HVCI, политики. Сверяй срок поддержки выпуска по [жизненному циклу Windows](https://learn.microsoft.com/lifecycle/products/?terms=Windows) и [Windows release health](https://learn.microsoft.com/windows/release-health/); не опирайся на память о датах.

## Шаг 2. Учётные записи, группы и привилегии

```powershell
# Локальные пользователи и их состояние
Get-LocalUser | Select-Object Name, Enabled, LastLogon, PasswordLastSet, PasswordRequired, PasswordExpires
net user
net user Администратор

# Группы и состав
Get-LocalGroup | Select-Object Name, Description
Get-LocalGroupMember -Group 'Administrators'
Get-LocalGroupMember -Group 'Пользователи' -ErrorAction SilentlyContinue
net localgroup administrators
net localgroup

# Доменные учётные записи (при наличии модуля ActiveDirectory)
Get-ADUser -Filter * -Properties Enabled, LastLogonDate | Select-Object -First 10 Name, Enabled, LastLogonDate
Get-ADGroupMember -Identity 'Domain Admins'
```

- Встроенные учётные записи: `Administrator` (RID 500) и `Guest` на современных Windows отключены по умолчанию — проверь, что это так, переименуй `Administrator` и используй LAPS для уникального пароля. `DefaultAccount` и `WDAGUtilityAccount` также должны быть отключены.
- Встроенные группы и SID: `Administrators` (`S-1-5-32-544`), `Users` (`S-1-5-32-545`), `Guests` (`S-1-5-32-546`), `Power Users` (`S-1-5-32-547`), `Backup Operators` (`S-1-5-32-551`), `Remote Desktop Users` (`S-1-5-32-555`), `Network Configuration Operators` (`S-1-5-32-556`), `Hyper-V Administrators` (`S-1-5-32-578`). Членство в `Administrators`, `Backup Operators`, `Hyper-V Administrators` и доменных привилегированных группах — критично.
- Привилегии: `whoami /priv` показывает назначенные привилегии и их состояние. Опасны `SeDebugPrivilege`, `SeImpersonatePrivilege`, `SeAssignPrimaryTokenPrivilege`, `SeBackupPrivilege`, `SeRestorePrivilege`, `SeTakeOwnershipPrivilege`, `SeLoadDriverPrivilege`, `SeTcbPrivilege`, `SeCreateTokenPrivilege`, `SeSecurityPrivilege`, `SeIncreaseQuotaPrivilege`. У обычных пользователей их быть не должно; у служб — только необходимые.
- LAPS: Windows LAPS встроен в современные версии Windows и управляет уникальными паролями локальных администраторов (AD DS или Entra ID). Проверь доступные командлеты (`Get-Command -Module LAPS`), для AD — `Get-LapsADPassword`, для Entra ID — получение через портал/API. Убедись, что пароль администратора не является общим или пустым.
- Служебные учётные записи: `LocalSystem` (`S-1-5-18`), `LocalService` (`S-1-5-19`), `NetworkService` (`S-1-5-20`), виртуальные `NT SERVICE\<имя>`, gMSA (`DOMAIN\svc$`). Для прикладных служб предпочитай минимальные права, а не `SYSTEM` (см. [службы и задания](services-tasks.md)).
- Пароли: не используй пустые пароли, `PasswordNeverExpires` без причины, общие учётные записи и пароли, записанные в скриптах/реестре/задачах. Проверь `net accounts` (политика паролей и блокировки) и доменные политики.
- Привилегированные доменные учётные записи: выделенные аккаунты для администрирования, `Protected Users`, запрет делегирования, MFA, ограничение входа на рабочие станции, аудит.

## Шаг 3. UAC и наименьшие привилегии

```powershell
Get-ItemProperty 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Policies\System' |
    Select-Object EnableLUA, ConsentPromptBehaviorAdmin, ConsentPromptBehaviorUser, PromptOnSecureDesktop, EnableInstallerDetection, FilterAdministratorToken, LocalAccountTokenFilterPolicy
```

- UAC (`EnableLUA = 1`) заставляет администратора работать с ограниченным токеном и запрашивать повышение. **UAC не является границей безопасности**: администратор может обойти запрос, но UAC снижает риск случайных изменений и ограничивает поверхность атаки.
- Ключевые значения: `ConsentPromptBehaviorAdmin` (`0` — повышение без запроса, `1` — запрос учётных данных на безопасном рабочем столе, `2` — запрос согласия на безопасном рабочем столе, `3` — запрос учётных данных, `4` — запрос согласия, `5` — согласие для сторонних приложений на безопасном рабочем столе), `PromptOnSecureDesktop = 1`, `FilterAdministratorToken` (для встроенного Administrator), `EnableInstallerDetection`.
- `LocalAccountTokenFilterPolicy = 1` ослабляет фильтрацию токенов удалённых административных подключений (UAC remote restrictions) — включай только при осознанной необходимости, иначе удали значение.
- Манифест приложений: `requestedExecutionLevel` — `asInvoker` (по умолчанию, рекомендуй), `highestAvailable`, `requireAdministrator`. Запрашивай повышение только там, где оно действительно нужно, и не запускай повседневные приложения от администратора.
- Разделение ролей: повседневная работа — обычный пользователь, администрирование — отдельная учётная запись и повышение по необходимости. `Start-Process -Verb RunAs` — штатное повышение; `runas /savecred` сохраняет пароль и небезопасен.
- Проверяй целостность процесса в `whoami /groups` (метка `Mandatory Label`): `S-1-16-4096` — Low, `S-1-16-8192` — Medium, `S-1-16-12288` — High, `S-1-16-16384` — System. Процессы с низкой целостностью не могут писать в объекты с высокой (MIC) и отправлять окна-сообщения процессам с высокой целостностью (UIPI).
- Убирай лишних локальных администраторов, ограничивай права пользователей на запись в каталоги программ и служб, не давай обычным пользователям права `Debug programs`, `Impersonate a client after authentication`, `Back up files and directories`, `Take ownership of files or other objects`.

## Шаг 4. PowerShell: AMSI, ограничение языка и журналирование

```powershell
$ExecutionContext.SessionState.LanguageMode
Get-ExecutionPolicy -List
Get-Command Get-AppLockerPolicy -ErrorAction SilentlyContinue
Get-ItemProperty 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\PowerShell\ScriptBlockLogging' -ErrorAction SilentlyContinue
Get-ItemProperty 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\PowerShell\ModuleLogging' -ErrorAction SilentlyContinue
Get-ItemProperty 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\PowerShell\Transcription' -ErrorAction SilentlyContinue
```

- **AMSI** (Antimalware Scan Interface) передаёт антивирусу и EDR содержимое скриптов и команд в памяти до выполнения. Он интегрирован в PowerShell, `wscript`/`cscript`, Office и другие компоненты; провайдеры AMSI регистрируются в `HKLM\SOFTWARE\Microsoft\AMSI\Providers`. AMSI не является панацеей (существуют обходы), но повышает обнаружение. Не используй и не распространяй код обхода AMSI; в аудите ищи подозрительные попытки изменения памяти `amsi.dll`, нетипичные провайдеры и отключённую защиту.
- **`ExecutionPolicy`** не защита: её обходят `-ExecutionPolicy Bypass`, `-Command`, `Invoke-Expression`, чтение файла и передача в `iex`. Реальные ограничения — AppLocker/WDAC, ограниченный режим языка, права учётных записей, AMSI и аудит (см. [PowerShell и командную строку](powershell-cli.md)).
- **`ConstrainedLanguageMode`** (`$ExecutionContext.SessionState.LanguageMode = 'ConstrainedLanguage'`) ограничивает язык PowerShell: запрещены `Add-Type`, COM-объекты, вызовы произвольных .NET-методов и другие мощные конструкции, оставляя командлеты. Включается политиками AppLocker (правила для скриптов) или WDAC/App Control (UMCI с принудительным применением скриптов); проверяй `Get-AppLockerPolicy -Effective` и журналы App Control.
- **Журналирование:** Script Block Logging (событие 4104 в `Microsoft-Windows-PowerShell/Operational`), Module Logging (4103), Transcription (групповая политика «Транскрипция сеансов PowerShell»), журналы `Windows PowerShell` и `Microsoft-Windows-PowerShell/Operational`. Включай Script Block Logging на управляемых машинах: это ключевой источник при расследовании.
- Подозрительные признаки в логах и истории: `powershell.exe`/`pwsh.exe` с `-EncodedCommand` (декодируй: Base64 → UTF-16 LE), `-ExecutionPolicy Bypass`, `-WindowStyle Hidden`, `-NoProfile` в необычном контексте, `Invoke-Expression`/`iex`, `DownloadString`/`DownloadFile`, `Net.WebClient`, `Start-BitsTransfer`, `certutil -urlcache`, `bitsadmin`, изменения профилей `$PROFILE`, добавление исключений Defender, создание задач и служб. История PSReadLine: `%APPDATA%\Microsoft\Windows\PowerShell\PSReadLine\ConsoleHost_history.txt` (содержит команды и иногда секреты — проверяй права и содержимое).
- Профили PowerShell (`$PROFILE`) могут подменять функции и запускать код при каждом старте оболочки — проверяй все профили (`CurrentUser*`, `AllUsers*`) и права на них; в автоматизации используй `-NoProfile`.

## Шаг 5. AppLocker, WDAC и Smart App Control

- **AppLocker** (редакции Enterprise/Education, а также серверные выпуски — проверяй по документации) ограничивает запуск исполняемых файлов, скриптов, MSI, DLL и упакованных приложений по правилам (издатель, путь, хэш). Проверка: `Get-AppLockerPolicy -Effective -Xml`, `Get-AppLockerPolicy -Local`, `Test-AppLockerPolicy -Path C:\App\app.exe -Policy (Get-AppLockerPolicy -Effective) -User 'DOMAIN\User'`. Журналы: `Microsoft-Windows-AppLocker/EXE and DLL`, `MSI and Script`, `Packaged app-Execution`; события 8002 (разрешено), 8003 (заблокировано), 8004 (аудит). Сначала включай режим аудита, затем принудительный.
- **WDAC / App Control for Business** (ранее Windows Defender Application Control) — более строгий механизм уровня ядра: политики определяют, какие драйверы и приложения могут загружаться и выполняться. Доступен в Enterprise/Education/Server. Политики лежат в `C:\Windows\System32\CodeIntegrity\CiPolicies\Active\*.cip`; события — `Microsoft-Windows-CodeIntegrity/Operational`; командлеты — `New-CIPolicy`, `Merge-CIPolicy`, `ConvertFrom-CIPolicy`, `Set-CIPolicyVersion`, `CiTool -lp`. Политики WDAC могут переводить PowerShell в `ConstrainedLanguageMode`. Ошибки в политике могут заблокировать загрузку или приложения — применяй в режиме аудита, тестируй и предусматривай восстановление через WinRE.
- **Smart App Control** (Windows 11, потребительский режим) использует облачную репутацию для блокировки недоверенных приложений. Состояние смотри в параметрах безопасности Windows (`Get-ItemProperty` по ключам Code Integrity / `VerifiedAndReputablePolicyState` — проверь актуальное имя значения в документации). Включать его на управляемых машинах без тестирования не следует.
- Принцип: сначала аудит (только журналирование), затем блокировка, затем тонкая настройка правил. Не отключай AppLocker/WDAC ради «чтобы работало» без анализа и компенсирующих мер.

## Шаг 6. Microsoft Defender и брандмауэр

```powershell
Get-MpComputerStatus | Format-List
Get-MpPreference | Select-Object DisableRealtimeMonitoring, ExclusionPath, ExclusionProcess, ExclusionExtension,
    PUAProtection, EnableControlledFolderAccess, MAPSReporting, SubmitSamplesConsent,
    AttackSurfaceReductionRules_Ids, AttackSurfaceReductionRules_Actions

Get-MpThreatDetection | Select-Object -First 20 ThreatID, ActionSuccess, InitialDetectionTime, Resources
Get-MpThreat | Select-Object -First 20 ThreatName, SeverityID, IsActive

# Запуск проверки и обновление сигнатур
Start-MpScan -ScanType QuickScan
Update-MpSignature

# События Defender
Get-WinEvent -LogName 'Microsoft-Windows-Windows Defender/Operational' -MaxEvents 50 |
    Select-Object TimeCreated, Id, LevelDisplayName, Message
```

- `Get-MpComputerStatus`: `AntivirusEnabled`, `RealTimeProtectionEnabled`, `BehaviorMonitorEnabled`, `AntivirusSignatureVersion`, `AntivirusSignatureLastUpdated`, `AntivirusSignatureAge`, `QuickScanEndTime`, `FullScanEndTime`, `IsTamperProtected`, `AMProductVersion`. Если защита в реальном времени отключена или сигнатуры устарели — это находка.
- `Get-MpPreference`: исключения (`ExclusionPath`, `ExclusionProcess`, `ExclusionExtension`) — проверяй каждое, злоумышленники добавляют их для сокрытия; `DisableRealtimeMonitoring` должно быть `False`; `EnableControlledFolderAccess` (`0` выкл, `1` вкл, `2` аудит); `PUAProtection`; правила ASR (`AttackSurfaceReductionRules_Ids` и `_Actions`: `1` — блокировать, `2` — аудит, `6` — предупреждать, `0` — отключено). Не добавляй исключения без обоснования и срока.
- `Start-MpScan -ScanType QuickScan|FullScan|CustomScan` (`-ScanPath` для CustomScan), `Update-MpSignature`, `Get-MpThreatDetection`, `Get-MpThreat`, `Remove-MpThreat`, `MpCmdRun.exe -Scan -ScanType 1` (Quick) / `2` (Full) в `%ProgramFiles%\Windows Defender`. `Set-MpPreference` меняет настройки — применяй только по запросу.
- Tamper Protection (`IsTamperProtected`) не даёт отключить защиту через реестр/PowerShell, пока включена; обход через политики или установщик — подозрительный признак. При стороннем антивирусе Defender может работать в пассивном режиме — проверяй `Get-CimInstance -Namespace root\SecurityCenter2 -ClassName AntiVirusProduct` (на клиентских Windows; в Server может отсутствовать).
- События Defender: 1116 (обнаружена угроза), 1117 (принято действие), 5001 (отключена защита в реальном времени), 5007 (изменена конфигурация). Проверяй журнал за период и сопоставляй с изменениями.
- Брандмауэр: `Get-NetFirewallProfile` (все три профиля включены, входящие по умолчанию блокируются), `Get-NetFirewallRule -Enabled True -Direction Inbound -Action Allow` — просмотри разрешающие входящие правила, особенно `Any`/`Any` и правила для сторонних программ. Открытие порта для всех адресов и профилей — находка. Журналы и правила — в [сети и диагностике](network-diagnostics.md); проверь также сторонние брандмауэры.

## Шаг 7. BitLocker и TPM

```powershell
manage-bde -status
manage-bde -status C:
manage-bde -protectors -get C:
Get-Tpm | Select-Object TpmPresent, TpmReady, ManufacturerVersion, ManagedAuthLevel
Get-BitLockerVolume -ErrorAction SilentlyContinue |
    Select-Object MountPoint, VolumeStatus, ProtectionStatus, EncryptionMethod, LockStatus, KeyProtector
```

- `manage-bde -status` показывает состояние шифрования и защиты; `-protectors -get` — защитники (TPM, PIN, ключ восстановления, числовой пароль). Числовой пароль восстановления — секрет: не выводи его в общие журналы и чаты.
- Включение (по запросу): `manage-bde -on C: -encryptionmethod XtsAes256 -RecoveryPassword -UsedSpaceOnly` или `Enable-BitLocker -MountPoint C: -EncryptionMethod XtsAes256 -UsedSpaceOnly -RecoveryPasswordProtector`; `Add-BitLockerKeyProtector -MountPoint C: -RecoveryPasswordProtector`; `Suspend-BitLocker -MountPoint C: -RebootCount 1` — для обновлений прошивки/BIOS; `Resume-BitLocker`; `Disable-BitLocker` — только по явному запросу с пониманием риска.
- Ключи восстановления должны храниться вне шифруемой машины: AD DS (`msFVE-RecoveryInformation`), Entra ID (`BackupToAAD-BitLockerKeyProtector -MountPoint C: -KeyProtectorId ...`), распечатка/защищённое хранилище в организации. Ключ, лежащий только на зашифрованном диске, бесполезен при отказе.
- TPM: `Get-Tpm` (`TpmPresent`, `TpmReady`), `Get-TpmEndorsementKeyInfo`, `tpm.msc`; `Initialize-Tpm` — только для нового/сброшенного TPM с пониманием последствий (потеря существующих ключей). TPM 2.0 и Secure Boot нужны для BitLocker с TPM-защитником, Credential Guard и VBS.
- BitLocker в редакции Home доступен как Device Encryption (требует поддержки оборудования); проверяй фактическое состояние через `manage-bde -status`/`Get-BitLockerVolume`, а не по названию редакции.
- Шифрование съёмных носителей (`BitLocker To Go`) и политики (`RequireDeviceEncryption`, `DenyWriteAccess` для незашифрованных) настраиваются через GPO/Intune; проверяй, что съёмные диски не хранят чувствительные данные в открытом виде.

## Шаг 8. Windows Hello, Credential Guard и VBS

- **Windows Hello** (PIN, биометрия) привязывает вход к устройству и TPM: PIN не передаётся по сети и не хранится как пароль. Настройка — параметры Windows и политики Windows Hello for Business (Intune/GPO/CSP). Проверка состояния устройства: `dsregcmd /status` (Azure AD/Entra join, domain joined, SSO). Windows Hello не отменяет требования к паролям/блокировке экрана и MFA для администрирования.
- **VBS** (Virtualization-Based Security) изолирует ядро и секреты в защищённой среде. Проверка:

```powershell
Get-CimInstance -ClassName Win32_DeviceGuard -Namespace root\Microsoft\Windows\DeviceGuard |
    Select-Object VirtualizationBasedSecurityStatus, SecurityServicesConfigured, SecurityServicesRunning
msinfo32
```

  `VirtualizationBasedSecurityStatus`: `0` — выключена, `1` — настроена, но не запущена, `2` — работает. `SecurityServicesRunning`: `1` — Credential Guard, `2` — HVCI (Memory Integrity), `3` — System Guard Secure Launch, `4` — SMM firmware measurement. В `msinfo32` смотри строки «Виртуализация на основе виртуализации»/«Virtualization-based security».
- **Credential Guard** изолирует секреты LSA (NTLM-хэши, Kerberos TGT) в VBS, защищая от их дампинга. Требует редакции Enterprise/Education/Server (проверяй документацию), UEFI, Secure Boot, TPM 2.0, поддержки виртуализации и включённой VBS; настраивается GPO/Intune (`LsaCfgFlags` в `HKLM\SYSTEM\CurrentControlSet\Control\Lsa`: `0` — выключено, `1` — включено с UEFI-блокировкой, `2` — включено без блокировки; `EnableVirtualizationBasedSecurity` и `HypervisorEnforcedCodeIntegrity` в `HKLM\SYSTEM\CurrentControlSet\Control\DeviceGuard`). Не включай вручную без плана восстановления: ошибки VBS/Credential Guard могут привести к проблемной загрузке. Признак компрометации — попытки отключить VBS, удалить политику или перезагрузить в режим без VBS.
- **HVCI** (Memory Integrity) защищает ядро от выполнения недоверенного кода; проверяй `SecurityServicesRunning` (значение `2`) и включение в «Безопасность Windows» → «Безопасность устройства» → «Изоляция ядра». Несовместимые драйверы — частая причина отключения HVCI; разбирайся с драйверами, а не отключай защиту.

## Шаг 9. Хранение секретов

```powershell
cmdkey /list
vaultcmd /list
[Environment]::GetEnvironmentVariables('User').Keys | Where-Object { $_ -match 'PASS|TOKEN|SECRET|KEY' }
Get-Content -LiteralPath "$env:APPDATA\Microsoft\Windows\PowerShell\PSReadLine\ConsoleHost_history.txt" -ErrorAction SilentlyContinue |
    Select-String -Pattern 'password|passwd|token|secret|ConvertTo-SecureString' -SimpleMatch:$false
```

- **Credential Manager** (`cmdkey /list`, `vaultcmd /list`) хранит учётные данные пользователя, защищённые DPAPI. Добавление: `cmdkey /add:target /user:user /pass:...` передаёт пароль через командную строку (он попадёт в историю и список процессов) — избегай; используй модуль `CredentialManager` из PowerShell Gallery (`New-StoredCredential -Target -UserName -Password -Persist Session|LocalMachine|Enterprise`, `Get-StoredCredential`, `Remove-StoredCredential`) или `Get-Credential` с последующим сохранением через штатный API. Удаление: `cmdkey /delete:target`.
- **DPAPI** (`ProtectedData.Protect`/`Unprotect` в .NET, `CryptProtectData`/`CryptUnprotectData` в WinAPI) шифрует данные привязкой к учётной записи (`CurrentUser`) или машине (`LocalMachine`). `CurrentUser` защищает от других пользователей, но не от кода, выполняемого от имени того же пользователя; `LocalMachine` доступен любому пользователю машины (можно добавить entropy, но она должна храниться отдельно). Мастер-ключи DPAPI лежат в `%APPDATA%\Microsoft\Protect\<SID>`. DPAPI — не хранилище секретов для приложений с общим доступом; для служб используй gMSA, управляемые идентичности или хранилище секретов.
- **`ConvertFrom-SecureString`/`ConvertTo-SecureString`:** без `-Key`/`-SecureKey` используется DPAPI (привязка к пользователю и машине); с ключом — AES-256, и ответственность за хранение ключа на тебе. `ConvertTo-SecureString -AsPlainText -Force` оставляет открытый текст в памяти и истории команд. `SecureString` — не криптографически стойкая защита: .NET не рекомендует использовать её для новых разработок; применяй только для снижения случайного раскрытия. `Export-Clixml` для `PSCredential` шифрует данные DPAPI для текущего пользователя — не переносим между машинами и не считай безопасным от администратора/SYSTEM.
- **SecretManagement** (`Microsoft.PowerShell.SecretManagement` + `Microsoft.PowerShell.SecretStore`): `Register-SecretVault`, `Set-Secret -Name -Secret`, `Get-Secret -Name` (возвращает `SecureString`/байты; `-AsPlainText` раскрывает секрет), `Get-SecretInfo`, `Remove-Secret`. Устанавливается отдельно; SecretStore шифрует хранилище и защищает ключ через DPAPI/пароль. Для продакшена предпочтительны централизованные хранилища (Azure Key Vault, HashiCorp Vault, HSM) и управляемые идентичности.
- Никогда не храни секреты в: исходном коде и репозиториях, скриптах, аргументах командной строки (видны в `Win32_Process.CommandLine`, журналах, истории), переменных окружения (доступны процессам пользователя и дампам), реестре, файлах в открытом виде, задачах планировщика, транскриптах и журналах. Проверяй `ConsoleHost_history.txt` и конфигурационные файлы на утечки; при обнаружении — смени секрет, а не просто удали строку.
- Для служб используй gMSA/виртуальные учётные записи; для приложений — управляемые идентичности; для интерактивных инструментов — Credential Manager. Для секретов с ограниченным сроком жизни — ротация и аудит доступа.

## Шаг 10. Подпись кода и бинарников

- Подписывай собственные скрипты (`.ps1`, `.psm1`, `.psd1`) и бинарники доверенным сертификатом Code Signing с меткой времени. Проверка: `Get-AuthenticodeSignature -FilePath file.ps1 | Select Status, SignerCertificate, TimeStamperCertificate`; статус `Valid` означает действительную подпись доверенного сертификата. `Set-AuthenticodeSignature` и `signtool.exe` — в [PowerShell и командной строке](powershell-cli.md).
- Закрытый ключ сертификата подписи — критичный секрет: храни в HSM/токене, ограничивай доступ к `Cert:\`, не добавляй PFX в репозиторий и не передавай пароль в командной строке. При компрометации сертификат отзывается (CRL/OCSP); подпись с меткой времени остаётся валидной после истечения срока сертификата, но не после отзыва.
- Подпись подтверждает издателя и целостность, но не отсутствие уязвимостей и не безопасность кода: проверяй издателя, имя файла, хэш и поведение. Для аудита используй `sigcheck` (Sysinternals): подписи, хэши, версии, проверка каталогов; подозрительные неподписанные бинарники в системных каталогах — находка.
- Драйверы: подписанные драйверы обязательны при Secure Boot; не включай `bcdedit /set testsigning on` и не отключай проверку подписи драйверов в продакшене. Проверяй подписи драйверов через `sigcheck`/`Get-AuthenticodeSignature` и журнал `Microsoft-Windows-CodeIntegrity/Operational`.
- PowerShell `AllSigned`/`RemoteSigned` опираются на Authenticode; помни, что `Unblock-File` снимает метку `Zone.Identifier` и меняет поведение `RemoteSigned`. Не отключай проверку подписи ради запуска неподписанного скрипта — подпиши его или используй управляемую политику.

## Шаг 11. Аудит и журналирование

```powershell
auditpol /get /category:*
auditpol /set /subcategory:"Process Creation" /success:enable /failure:enable
auditpol /backup /file:C:\Backup\auditpol.csv

secedit /export /cfg C:\Temp\secpol.inf
secedit /validate C:\Temp\secpol.inf

gpresult /h C:\Temp\gpresult.html /f
```

- **`auditpol`** управляет расширенной политикой аудита. Категории и подкатегории: вход/выход (`Logon`, `Logoff`, `Account Lockout`, `Special Logon`), управление учётными записями (`User Account Management`, `Security Group Management`), отслеживание (`Process Creation`, `Process Termination`), доступ к объектам (`File System`, `Registry`, `Handle Manipulation`, `File Share`, `Removable Storage`, `Filtering Platform Connection`), изменение политик (`Audit Policy Change`, `Authentication Policy Change`, `MPSSVC Rule-Level Policy Change`), использование привилегий (`Sensitive Privilege Use`), система (`Security State Change`, `Security System Extension`, `System Integrity`). На русской Windows имена подкатегорий локализованы: возьми точные названия из вывода `auditpol /get /category:*` или указывай GUID подкатегории вместо имени.
- Минимально полезный набор: успех и отказ входа/выхода, управление учётными записями (успех), создание процессов (успех, с командной строкой), установка служб и задач, изменение политик аудита, использование чувствительных привилегий, события Defender и PowerShell. `auditpol /backup` и `/restore` сохраняют и восстанавливают политику.
- **`secedit`** экспортирует и применяет локальную политику безопасности (`/export /cfg`, `/areas SECURITYPOLICY,USER_RIGHTS,GROUP_MEMBERSHIP`; `/configure /db ... /cfg ...` — применение, рискованно). Проверяй назначения прав пользователей (`SeServiceLogonRight`, `SeDebugPrivilege`, `SeImpersonatePrivilege`, `SeBackupPrivilege`, `SeRestorePrivilege`, `SeTakeOwnershipPrivilege`, `SeLoadDriverPrivilege`, `SeTcbPrivilege`) и членство в группах. Графические интерфейсы: `secpol.msc`, `gpedit.msc`; результат применения политик — `gpresult /h report.html /f`.
- **Ключевые события журнала `Security`** (чтение требует прав администратора):

| ID | Событие |
|----|---------|
| 4624 | Успешный вход (тип 2 — интерактивный, 3 — сетевой, 4 — пакетный, 5 — служба, 7 — разблокировка, 8 — открытый текст по сети, 9 — новые учётные данные, 10 — удалённый интерактивный, 11 — кэшированный) |
| 4625 | Неудачный вход |
| 4634 / 4647 | Выход из системы |
| 4648 | Вход с явными учётными данными |
| 4672 | Назначены специальные привилегии |
| 4688 / 4689 | Создание / завершение процесса (командная строка — при включённой политике) |
| 4697 | Установлена служба |
| 4698 / 4702 | Создано / изменено задание планировщика |
| 4719 | Изменена политика аудита |
| 4720 / 4722 / 4724 / 4726 | Создан / включён / сброшен пароль / удалён пользователь |
| 4732 / 4733 | Добавлен / удалён участник локальной группы |
| 4768 / 4769 / 4771 / 4776 | Kerberos и NTLM-аутентификация |
| 5140 / 5145 | Доступ к сетевой папке / подробный доступ к файлам |
| 5156 / 5157 | Разрешено / заблокировано соединение фильтром WFP |
| 1102 | Очищен журнал аудита |
| 4657 / 4663 | Изменено значение реестра / доступ к объекту (при настроенном SACL) |

- Увеличивай размер журналов (`wevtutil sl Security /ms:<байты>`) и настраивай пересылку/сбор в SIEM (Windows Event Forwarding, агент). Локальный журнал можно очистить или повредить при компрометации; централизованное хранение сохраняет доказательства. При инциденте экспортируй журналы (`wevtutil epl <log> file.evtx`) до изменений.
- Включи журналирование PowerShell (Script Block Logging, Module Logging), события Defender, CodeIntegrity, AppLocker/WDAC, TaskScheduler/Operational; при необходимости — Sysmon с продуманной конфигурацией.
- Проверь, что журнал `Security` не очищался (событие 1102), не отключались службы журналирования и не менялась политика аудита неожиданно.

## Шаг 12. Проверка закрепления и необычных настроек

```powershell
# Автозагрузка, задачи, службы
Get-CimInstance Win32_StartupCommand | Select-Object Name, Command, Location, User
Get-ScheduledTask | Where-Object State -ne 'Disabled' |
    Select-Object TaskPath, TaskName, @{n='Execute';e={($_.Actions | ForEach-Object Execute) -join '; '}}, @{n='Arguments';e={($_.Actions | ForEach-Object Arguments) -join '; '}}
Get-CimInstance Win32_Service | Where-Object { $_.StartMode -in 'Auto', 'Manual' } |
    Select-Object Name, State, StartMode, StartName, PathName

# Подписки WMI (частое место закрепления)
Get-CimInstance -Namespace root\subscription -ClassName __EventFilter
Get-CimInstance -Namespace root\subscription -ClassName CommandLineEventConsumer
Get-CimInstance -Namespace root\subscription -ClassName ActiveScriptEventConsumer
Get-CimInstance -Namespace root\subscription -ClassName __FilterToConsumerBinding

# Подозрительные настройки реестра
Get-ItemProperty 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\Winlogon' | Select-Object Shell, Userinit
Get-ItemProperty 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\Windows' -ErrorAction SilentlyContinue | Select-Object AppInit_DLLs, LoadAppInit_DLLs
Get-ChildItem 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\Image File Execution Options' |
    ForEach-Object { Get-ItemProperty $_.PSPath -ErrorAction SilentlyContinue } |
    Where-Object { $_.Debugger } | Select-Object PSPath, Debugger
Get-ItemProperty 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\Installer' -ErrorAction SilentlyContinue | Select-Object AlwaysInstallElevated
Get-ItemProperty 'HKCU:\SOFTWARE\Policies\Microsoft\Windows\Installer' -ErrorAction SilentlyContinue | Select-Object AlwaysInstallElevated
Get-ItemProperty 'HKLM:\SYSTEM\CurrentControlSet\Control\Lsa' | Select-Object RunAsPPL, LmCompatibilityLevel, RestrictAnonymous, RestrictAnonymousSAM
Get-ItemProperty 'HKLM:\SYSTEM\CurrentControlSet\Control\SecurityProviders\WDigest' -ErrorAction SilentlyContinue | Select-Object UseLogonCredential
```

- **Автозагрузка и закрепление:** ключи `Run`/`RunOnce`, папки автозагрузки, задачи, службы, драйверы, WMI-подписки (`__EventFilter`, `CommandLineEventConsumer`, `ActiveScriptEventConsumer`, `__FilterToConsumerBinding`), `Winlogon\Shell`/`Userinit`, `Image File Execution Options\Debugger`, `AppInit_DLLs`, `AppCertDlls`, `BootExecute`, `SafeBoot`, LSA-провайдеры (`Authentication Packages`, `Security Packages`, `Notification Packages`), расширения оболочки, `SilentProcessExit`/`GlobalFlag`. Полный обзор — Autoruns (Sysinternals) с проверкой подписей и скрытием записей Microsoft; всё неподписанное и нетипичное — в отчёт.
- **Службы:** проверь путь и права на каталог (не должен быть доступен на запись обычным пользователям), учётную запись (не `SYSTEM` без необходимости), подпись бинарника, дату установки (событие 7045 в `System`, 4697 в `Security`). Неэкранированные пути служб с пробелами (`C:\Program Files\...` без кавычек) — потенциальная эскалация привилегий. Эвристика для поиска кандидатов (путь не в кавычках и пробел встречается до `.exe`; проверь права на промежуточные каталоги):

```powershell
Get-CimInstance Win32_Service |
    Where-Object { $_.PathName -and $_.PathName -notmatch '^"' -and $_.PathName -match '^[^"]*\s+[^"]*\.exe' } |
    Select-Object Name, StartName, PathName
```

- **Опасные настройки:** `AlwaysInstallElevated = 1` (в HKLM или HKCU) позволяет установить MSI с правами SYSTEM — находка; `LocalAccountTokenFilterPolicy = 1`; `EnableLUA = 0`; `WDigest\UseLogonCredential = 1` (хранение открытых паролей в памяти); `LmCompatibilityLevel` ниже 5 (разрешение LM/NTLMv1); `RestrictAnonymous` = 0; гостевой доступ к SMB (`AllowInsecureGuestAuth = 1`); включённый SMB1; `RunAsPPL = 0`/отсутствует при доступности (защита LSASS); `DisableRealtimeMonitoring = True`; исключения Defender без обоснования; отключённые правила брандмауэра и профили; отключённый аудит; пустые пароли; автоматический вход в систему (`AutoAdminLogon`).
- **Права на каталоги и файлы:** службы, задачи и скрипты не должны запускаться из каталогов, доступных на запись непривилегированным пользователям (`C:\Temp`, `C:\Users\Public`, профили пользователей). Проверяй `Get-Acl` на исполняемых файлах и каталогах (см. [файлы и права](files-acl.md)).
- **Сетевые настройки:** `Get-SmbServerConfiguration` (SMB1 отключён, подпись/шифрование включены по требованиям), `Get-SmbClientConfiguration`, RDP (`fDenyTSConnections`, `UserAuthentication`, `MinEncryptionLevel` в `HKLM\SYSTEM\CurrentControlSet\Control\Terminal Server` и `...\WinStations\RDP-Tcp`), NLA, ограничение доступа по IP, брандмауэр, VPN.
- **Удалённые средства:** WinRM (`winrm enumerate winrm/config/listener`), OpenSSH Server, Telnet, TFTP, нестандартные слушающие порты (`Get-NetTCPConnection -State Listen`). Неизвестный слушающий порт — находка для проверки.

## Шаг 13. Сверка версий и уязвимостей

Не фиксируй в отчёте версии и CVE по памяти. Для каждой находки определи фактическую версию и сверь с первоисточником.

```powershell
# Фактическая версия и сборка
Get-ItemProperty 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion' |
    Select-Object ProductName, DisplayVersion, CurrentBuild, UBR, EditionID
Get-CimInstance Win32_OperatingSystem | Select-Object Caption, Version, BuildNumber, OSArchitecture
Get-CimInstance Win32_QuickFixEngineering | Sort-Object InstalledOn -Descending | Select-Object HotFixID, Description, InstalledOn
systeminfo | Select-String 'OS Name|OS Version|System Build|Hotfix|ОС|Сборка'

# Сторонние программы (реестр Uninstall, без Win32_Product)
$uninstallKeys = @(
    'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\*',
    'HKLM:\SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall\*',
    'HKCU:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\*'
)
Get-ItemProperty $uninstallKeys -ErrorAction SilentlyContinue |
    Where-Object DisplayName |
    Select-Object DisplayName, DisplayVersion, Publisher, InstallDate |
    Sort-Object DisplayName
```

- Сравни сборку и `UBR` с последним накопительным обновлением для своей ветки Windows в [MSRC Security Update Guide](https://msrc.microsoft.com/update-guide): там указаны номера KB, сборки и исправленные CVE. Проверь, установлен ли нужный KB, не действует ли приостановка обновления (safeguard hold) из [Windows release health](https://learn.microsoft.com/windows/release-health/), и не истёк ли срок поддержки выпуска.
- Для каждой уязвимости фиксируй идентификатор (CVE), затронутые версии/сборки, условия эксплуатации, уровень опасности и наличие публичного кода эксплуатации. Приоритет отдавай [CISA KEV](https://www.cisa.gov/known-exploited-vulnerabilities-catalog) (известные эксплуатируемые), затем критическим и высоким CVE из MSRC/NVD с учётом достижимости на конкретной машине.
- Сторонние программы (браузеры, Office, Java, архиваторы, VPN, средства удалённого доступа, библиотеки) сверяй по бюллетеням производителей и NVD; версии — по реестру Uninstall, `Get-Package`, `winget list` (если установлен App Installer) и файлам. Не используй `Win32_Product` (запускает проверку MSI).
- Драйверы и прошивки: версии из `Get-CimInstance Win32_PnPSignedDriver`/`Get-PnpDevice`, сайт производителя, бюллетени вендора; прошивки UEFI/BIOS/TPM/SSD — по рекомендациям производителя.
- Если Windows 10 или иной выпуск вышел из основной поддержки, это отдельная находка: без ESU обновления безопасности не выходят. Не утверждай, что «все уязвимости закрыты», если проверены только версии Windows и не проверены сторонние продукты, драйверы и конфигурация.
- После обновления проверяй не только установку KB, но и фактическую перезагрузку (для обновлений ядра) и `UBR`; `Get-WindowsUpdateLog` и журнал `Microsoft-Windows-WindowsUpdateClient/Operational` помогают разобрать сбои установки.

## Шаг 14. Гигиена, реакция и формат отчёта

Базовые правила гигиены:

- Своевременно устанавливай обновления (Windows, Office, браузеры, драйверы, прошивки), тестируй на пилоте, контролируй перезагрузки и приостановки обновлений.
- Минимальные привилегии: обычный пользователь для работы, отдельный администратор, LAPS, gMSA/виртуальные учётные записи, отзыв лишних прав и локальных администраторов, `Protected Users` для привилегированных доменных аккаунтов.
- Защита в глубину: Defender (защита в реальном времени, облачная защита, ASR, Controlled Folder Access, PUA), брандмауэр, AppLocker/WDAC/Smart App Control, VBS/Credential Guard/HVCI, BitLocker, Secure Boot, TPM.
- Отключай устаревшее и ненужное: SMB1, гостевой доступ, NTLMv1/LM, TLS 1.0/1.1, неиспользуемые компоненты и службы, автоустановку с носителей (AutoRun), лишние программы; проверяй, что отключение не ломает совместимость.
- Резервные копии по 3-2-1, одна копия вне сети/неизменяемая, регулярная проверка восстановления; защита резервных копий от программ-вымогателей (Controlled Folder Access, отдельные учётные записи, ограничение доступа).
- Централизованный сбор и мониторинг журналов (Windows Event Forwarding/SIEM), аудит изменений, оповещения о критических событиях, план реагирования на инциденты.
- При инциденте: изолируй машину от сети (но не выключай, если нужны доказательства), сохрани журналы и дамп памяти, отключи скомпрометированные учётные записи, смени пароли и ключи, проверь точки закрепления (шаг 12), при необходимости переустанови систему с чистой резервной копии.

Формат итогового отчёта аудита:

1. **Область и ограничения:** какие машины/данные проверены, где нет доступа или недостаточно прав (отсутствие находок без проверки не означает безопасность).
2. **Инвентарь:** редакция, сборка и `UBR`, установленные KB, срок поддержки, роли, антивирус/брандмауэр, BitLocker, VBS/Credential Guard, локальные администраторы, ключевые политики.
3. **Таблица находок** (от критических к низким): серьёзность, CVE/идентификатор (если применимо), компонент и доказательство (команда, файл, ключ реестра, событие), сценарий эксплуатации и условия, конкретное исправление или компенсирующая мера, способ проверки после исправления.
4. **План действий:** сначала критические обновления и устранение активных закреплений, затем ослабление прав и политик, затем гигиена и мониторинг.
5. **Проверки, которые не удалось выполнить**, и что для них нужно.

## Критерий завершения

Аудит завершён, когда:

- зафиксированы фактическая редакция, сборка, `UBR` и статус поддержки Windows, проверены установленные обновления по официальным источникам;
- проверены учётные записи, группы, привилегии, UAC, параметры Defender и брандмауэра, BitLocker, VBS/Credential Guard, политики PowerShell и принудительного контроля приложений;
- проверены автозагрузка, службы, задачи, WMI-подписки и подозрительные настройки реестра;
- проверены секреты (исключения, история, скрипты, профили) и подписи критичных бинарников;
- каждая находка подтверждена командой/файлом/событием, а непроверенные области явно перечислены;
- изменения не вносились без явного запроса, а для предложенных исправлений указаны обратимость и способ проверки.
