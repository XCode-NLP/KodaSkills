#Requires -Version 5.1
<#
.SYNOPSIS
    Создаёт резервную копию ключа реестра в формате .reg и .hiv.
.DESCRIPTION
    Экспортирует указанный ключ через reg.exe export (текст, без ACL)
    и reg.exe save (двоичный куст). Файлы сохраняются в каталог резервных
    копий с меткой времени. Скрипт не изменяет реестр.
.PARAMETER KeyPath
    Путь к ключу реестра, например HKLM\SOFTWARE\Vendor\App.
.PARAMETER BackupDir
    Каталог для резервных копий. По умолчанию C:\Backup\Registry.
.EXAMPLE
    .\registry-backup.ps1 -KeyPath 'HKLM\SOFTWARE\Vendor\App' -BackupDir 'C:\Backup\Registry'
#>
[CmdletBinding()]
param(
    [Parameter(Mandatory = $true)]
    [string]$KeyPath,

    [string]$BackupDir = 'C:\Backup\Registry'
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

if ($KeyPath -notmatch '^(HKLM|HKCU|HKCR|HKU|HKCC)(\\.+)?$') {
    throw 'Укажите путь к ключу реестра, например HKLM\SOFTWARE\Vendor\App.'
}

if (-not (Test-Path -LiteralPath $BackupDir)) {
    New-Item -ItemType Directory -Path $BackupDir -Force | Out-Null
}

$safeName = $KeyPath -replace '[^A-Za-z0-9._-]', '_'
$stamp = Get-Date -Format 'yyyyMMdd-HHmmss'
$regFile = Join-Path -Path $BackupDir -ChildPath "$safeName-$stamp.reg"
$hivFile = Join-Path -Path $BackupDir -ChildPath "$safeName-$stamp.hiv"

Write-Verbose "Экспорт в $regFile"
& reg.exe export $KeyPath $regFile /y | Out-Null
if ($LASTEXITCODE -ne 0) {
    throw "reg export завершился с кодом $LASTEXITCODE."
}

$principal = New-Object Security.Principal.WindowsPrincipal([Security.Principal.WindowsIdentity]::GetCurrent())
$isAdmin = $principal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)

if ($isAdmin) {
    Write-Verbose "Сохранение двоичного куста в $hivFile"
    & reg.exe save $KeyPath $hivFile /y | Out-Null
    if ($LASTEXITCODE -ne 0) {
        Write-Warning "reg save завершился с кодом $LASTEXITCODE; двоичная копия не создана."
    }
}
else {
    Write-Warning 'Для reg save нужны права администратора; создана только текстовая копия .reg.'
}

Get-Item -LiteralPath $regFile | Select-Object FullName, Length, LastWriteTime
if (Test-Path -LiteralPath $hivFile) {
    Get-Item -LiteralPath $hivFile | Select-Object FullName, Length, LastWriteTime
}

Write-Output 'Восстановление: reg import <файл.reg> или reg restore <ключ> <файл.hiv>.'
