---
name: koda-windows
description: "Используй при работе с Windows и администрировании: WinAPI и системные вызовы, реестр, службы и планировщик заданий, PowerShell и командная строка, файлы и права доступа, сеть и диагностика, производительность, обновления и безопасность."
license: MIT
metadata:
  author: koda
  version: "1.0.0"
  tags: [windows, winapi, powershell, администрирование, безопасность]
---

# Windows и администрирование

Сначала определи версию, редакцию и окружение Windows: от них зависят доступные API, команды и политики.

```powershell
ver
[System.Environment]::OSVersion.Version
$PSVersionTable
$env:PROCESSOR_ARCHITECTURE
whoami /groups
Get-CimInstance Win32_OperatingSystem | Select-Object Caption, Version, BuildNumber, OSArchitecture
Get-ItemProperty 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion' | Select-Object ProductName, DisplayVersion, CurrentBuild, UBR, EditionID
```

Проверь редакцию (`Home`, `Pro`, `Enterprise`, `Education`, `Server`), архитектуру (x64, ARM64), сборку и ревизию (`CurrentBuild`, `UBR`), версию PowerShell (`5.1` или `7`), права и целостность процесса (`whoami /priv`, `whoami /groups`). Готовый снимок окружения — в [скрипте проверки](assets/environment-check.ps1).

Актуальные версии, сроки поддержки и уязвимости не зафиксированы в навыке: сверяй их по [Windows release health](https://learn.microsoft.com/windows/release-health/), [Win32 API](https://learn.microsoft.com/windows/win32/api/), [PowerShell](https://learn.microsoft.com/powershell/), [MSRC Security Update Guide](https://msrc.microsoft.com/update-guide), [NVD](https://nvd.nist.gov/) и [CISA KEV](https://www.cisa.gov/known-exploited-vulnerabilities-catalog). Загружай только материалы по задаче.

## Основы и WinAPI

- [Основы Windows](references/fundamentals.md): ядро и пользовательский режим, сессии, объекты и дескрипторы, процессы и потоки, службы и драйверы, редакции и архитектуры, переменные окружения и пути.
- [WinAPI](references/winapi.md): группы функций, Unicode-версии, коды ошибок, структуры и выравнивание, P/Invoke, COM, частые ловушки. Примеры — в [файле P/Invoke](assets/pinvoke-examples.cs).

## Реестр, службы и задания

- [Реестр](references/registry.md): кусты, 32/64-битные представления, `reg`, PowerShell, права и `.reg`-файлы, резервные копии.
- [Службы и планировщик заданий](references/services-tasks.md): `sc.exe`, `Get-Service`, `New-Service`, `schtasks`, `Register-ScheduledTask`, учётные записи, восстановление, отладка.

## Командная строка и файлы

- [PowerShell и командная строка](references/powershell-cli.md): 5.1 и 7, `ExecutionPolicy`, конвейеры и объекты, `cmd`, `robocopy`, подпись, обработка ошибок, журналирование.
- [Файлы и права доступа](references/files-acl.md): NTFS и `icacls`, `Get-Acl`/`Set-Acl`, владельцы, общие ресурсы, потоки данных, ссылки, длинные пути, блокировки.

## Сеть, диагностика и производительность

- [Сеть и диагностика](references/network-diagnostics.md): `ipconfig`, DNS, `Test-NetConnection`, `netstat` и `Get-NetTCPConnection`, брандмауэр, прокси, `pktmon`, журналы, процессы и счётчики.
- [Диагностика и производительность](references/diagnostics-performance.md): автозапуск, Process Explorer и Process Monitor, дампы, BSOD, обновления, `DISM`/`sfc`/`chkdsk`, восстановление.

## Безопасность

- [Безопасность](references/security.md): учётные записи, UAC, AMSI и ограничение PowerShell, AppLocker и WDAC, Defender, BitLocker, Credential Guard, секреты, подпись, аудит, гигиена и сверка уязвимостей.

WinForms и WPF здесь не расписываются: для приложений на C# и .NET используй навык `koda-dotnet`.

## Проверка результата

Перед изменением реестра, служб, заданий и прав делай резервную копию и проверяй обратимость. В отчёте отделяй проверенные факты от предположений, перечисляй выполненные команды, затронутые ключи, службы, задания и файлы, а также проверки, которые выполнить не удалось.
