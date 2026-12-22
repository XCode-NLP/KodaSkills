#Requires -Version 5.1
<#
.SYNOPSIS
    Снимает сводку об окружении Windows без изменения системы.
.DESCRIPTION
    Выводит версию и редакцию Windows, архитектуру, версию PowerShell,
    права текущего процесса и состояние ключевых средств безопасности.
    Скрипт только читает данные. Совместим с Windows PowerShell 5.1 и PowerShell 7.
.EXAMPLE
    .\environment-check.ps1
#>

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Continue'

function Write-Section {
    param([string]$Title)

    Write-Output ''
    Write-Output "=== $Title ==="
}

Write-Section 'Система'
Get-CimInstance -ClassName Win32_OperatingSystem |
    Select-Object Caption, Version, BuildNumber, OSArchitecture, LastBootUpTime |
    Format-List

Get-ItemProperty -Path 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion' |
    Select-Object ProductName, DisplayVersion, CurrentBuild, UBR, EditionID, InstallationType |
    Format-List

Write-Section 'Архитектура и окружение'
[pscustomobject]@{
    OSVersion                  = [System.Environment]::OSVersion.Version.ToString()
    Is64BitOperatingSystem     = [Environment]::Is64BitOperatingSystem
    Is64BitProcess             = [Environment]::Is64BitProcess
    ProcessorArchitecture      = $env:PROCESSOR_ARCHITECTURE
    ProcessorArchitectureW6432 = $env:PROCESSOR_ARCHITEW6432
    ComputerName               = $env:COMPUTERNAME
    UserName                   = $env:USERNAME
    UserDomain                 = $env:USERDOMAIN
} | Format-List

Write-Section 'PowerShell'
[pscustomobject]@{
    PSVersion = $PSVersionTable.PSVersion.ToString()
    PSEdition = $PSVersionTable.PSEdition
    PSHome    = $PSHOME
} | Format-List

Get-ExecutionPolicy -List | Format-Table -AutoSize

Write-Section 'Права процесса'
$identity = [Security.Principal.WindowsIdentity]::GetCurrent()
$principal = New-Object Security.Principal.WindowsPrincipal($identity)
$integrity = ($identity.Groups |
    Where-Object { $_.Value -like 'S-1-16-*' } |
    Select-Object -ExpandProperty Value) -join ', '

[pscustomobject]@{
    Identity     = $identity.Name
    IsAdmin      = $principal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
    Integrity    = $integrity
    LanguageMode = $ExecutionContext.SessionState.LanguageMode
} | Format-List

Write-Section 'Защита'
if (Get-Command -Name Get-MpComputerStatus -ErrorAction SilentlyContinue) {
    Get-MpComputerStatus |
        Select-Object AntivirusEnabled, RealTimeProtectionEnabled, BehaviorMonitorEnabled,
            IsTamperProtected, AntivirusSignatureVersion, AntivirusSignatureLastUpdated |
        Format-List
}
else {
    Write-Output 'Модуль Defender недоступен.'
}

if (Get-Command -Name Get-NetFirewallProfile -ErrorAction SilentlyContinue) {
    Get-NetFirewallProfile |
        Select-Object Name, Enabled, DefaultInboundAction, DefaultOutboundAction |
        Format-Table -AutoSize
}
else {
    Write-Output 'Модуль NetSecurity недоступен.'
}

if (Get-Command -Name Get-BitLockerVolume -ErrorAction SilentlyContinue) {
    try {
        Get-BitLockerVolume -ErrorAction Stop |
            Select-Object MountPoint, VolumeStatus, ProtectionStatus, EncryptionMethod |
            Format-Table -AutoSize
    }
    catch {
        Write-Output 'Сведения BitLocker недоступны (нет прав или модуля).'
    }
}
else {
    Write-Output 'Модуль BitLocker недоступен.'
}

try {
    Get-CimInstance -ClassName Win32_DeviceGuard -Namespace 'root\Microsoft\Windows\DeviceGuard' -ErrorAction Stop |
        Select-Object VirtualizationBasedSecurityStatus, SecurityServicesRunning, SecurityServicesConfigured |
        Format-List
}
catch {
    Write-Output 'Сведения VBS/Device Guard недоступны.'
}
