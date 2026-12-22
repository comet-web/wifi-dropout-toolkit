<#
.SYNOPSIS
  Turns off power saving for a USB Wi-Fi adapter. Backs up first and can be undone.
.DESCRIPTION
  Changes the adapter's selective suspend (if the driver offers it), USB selective
  suspend, and USB 3 link power management, for the current power plan when plugged in.
  If Wi-Fi does not reconnect within 4 minutes, it restores the original settings.
  Run as administrator. Wi-Fi drops briefly while the adapter restarts.
.EXAMPLE
  powershell -ExecutionPolicy Bypass -File .\Set-WifiPowerSaving.ps1
.EXAMPLE
  powershell -ExecutionPolicy Bypass -File .\Set-WifiPowerSaving.ps1 -Undo
.EXAMPLE
  powershell -ExecutionPolicy Bypass -File .\Set-WifiPowerSaving.ps1 -WhatIf
#>
[CmdletBinding(SupportsShouldProcess = $true)]
param([string]$Adapter = 'Wi-Fi', [switch]$Undo)

$ErrorActionPreference = 'Stop'
$stateFile = Join-Path $PSScriptRoot 'power-saving-backup.json'
$sub     = '2a737441-1930-4402-8d77-b2bebba308a3'  # USB settings
$usbSS   = '48e6b7a6-50f5-4782-a5d4-53bb8f07e226'  # USB selective suspend
$usb3LPM = 'd4e98f31-5ffe-4ce1-be31-1b38b384c009'  # USB 3 link power management

function Get-AcIndex($scheme, $setting) {
    $m = powercfg /qh $scheme $sub $setting | Select-String 'Current AC Power Setting Index:\s*0x([0-9a-fA-F]+)'
    if (-not $m) { throw "Could not read power setting $setting" }
    [Convert]::ToInt32($m.Matches[0].Groups[1].Value, 16)
}
function Set-AcIndex($scheme, $setting, $value) {
    powercfg /setacvalueindex $scheme $sub $setting $value
    if ($LASTEXITCODE -ne 0) { throw "powercfg failed for $setting (exit $LASTEXITCODE)" }
}
function Get-Suspend {
    $p = Get-NetAdapterAdvancedProperty -Name $Adapter -RegistryKeyword '*SelectiveSuspend' -ErrorAction SilentlyContinue
    if ($p) { [string]$p.RegistryValue[0] }
}
function Set-All($scheme, $suspend, $ss, $lpm) {
    Set-AcIndex $scheme $usbSS $ss
    Set-AcIndex $scheme $usb3LPM $lpm
    powercfg /setactive $scheme
    if ($suspend) { Set-NetAdapterAdvancedProperty -Name $Adapter -RegistryKeyword '*SelectiveSuspend' -RegistryValue $suspend -NoRestart }
    Restart-NetAdapter -Name $Adapter
}
function Wait-Connected($seconds) {
    $end = (Get-Date).AddSeconds($seconds)
    while ((Get-Date) -lt $end) {
        if (netsh wlan show interfaces | Select-String '^\s*State\s*:\s*connected\s*$') { return $true }
        Start-Sleep -Seconds 3
    }
    return $false
}

$scheme = [regex]::Match((powercfg /getactivescheme | Out-String), '[0-9a-fA-F-]{36}').Value
"Current: adapter suspend=$(Get-Suspend) USB suspend=$(Get-AcIndex $scheme $usbSS) USB 3 link power=$(Get-AcIndex $scheme $usb3LPM)"
if ($Undo -and -not (Test-Path $stateFile)) { throw "No backup found at $stateFile" }
if (-not $PSCmdlet.ShouldProcess($Adapter, $(if ($Undo) { 'Restore the original power settings' } else { 'Turn off power saving' }))) { return }

$me = New-Object Security.Principal.WindowsPrincipal([Security.Principal.WindowsIdentity]::GetCurrent())
if (-not $me.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) { throw 'Please run this as administrator.' }

# Keep the first backup, so a second run cannot overwrite the true originals.
if (-not (Test-Path $stateFile)) {
    [pscustomobject]@{
        Scheme = $scheme; Suspend = Get-Suspend
        UsbSuspend = Get-AcIndex $scheme $usbSS; Usb3Link = Get-AcIndex $scheme $usb3LPM
    } | ConvertTo-Json | Set-Content $stateFile -Encoding UTF8
}
$o = Get-Content $stateFile -Raw | ConvertFrom-Json

if ($Undo) {
    Set-All $o.Scheme $o.Suspend $o.UsbSuspend $o.Usb3Link
    "RESULT: UNDONE, connected=$(Wait-Connected 120)"
    return
}
try {
    Set-All $o.Scheme $(if ($o.Suspend) { '0' }) 0 0
    $connected = Wait-Connected 240
} catch {
    Write-Warning "Failed, restoring the original settings: $($_.Exception.Message)"
    $connected = $false
}
if ($connected) { 'RESULT: POWER SAVING OFF, connected=True'; exit 0 }
Set-All $o.Scheme $o.Suspend $o.UsbSuspend $o.Usb3Link
"RESULT: ROLLED BACK, connected=$(Wait-Connected 120)"
exit 2
