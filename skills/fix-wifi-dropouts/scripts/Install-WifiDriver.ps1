<#
.SYNOPSIS
  Installs a Wi-Fi driver you downloaded, after checking it. Can be undone.
.DESCRIPTION
  Refuses to install unless the driver lists your adapter's chip ID and its catalog
  file has a valid signature. If the adapter does not start, it removes the driver.
  Get drivers from the Microsoft Update Catalog or the maker, never a "driver updater".
  Run as administrator. Wi-Fi drops briefly.
.EXAMPLE
  powershell -ExecutionPolicy Bypass -File .\Install-WifiDriver.ps1 -InfPath C:\driver\example.inf -WhatIf
.EXAMPLE
  powershell -ExecutionPolicy Bypass -File .\Install-WifiDriver.ps1 -InfPath C:\driver\example.inf
.EXAMPLE
  powershell -ExecutionPolicy Bypass -File .\Install-WifiDriver.ps1 -Undo
#>
[CmdletBinding(SupportsShouldProcess = $true)]
param([string]$InfPath, [string]$Adapter = 'Wi-Fi', [switch]$Undo)

$ErrorActionPreference = 'Stop'
$stateFile = Join-Path $PSScriptRoot 'driver-backup.json'

function Assert-Admin {
    $me = New-Object Security.Principal.WindowsPrincipal([Security.Principal.WindowsIdentity]::GetCurrent())
    if (-not $me.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) { throw 'Please run this as administrator.' }
}
# Reading a property counts as an "operation" to -WhatIf, so switch that off here.
function Get-DriverVersion($id) { [string](Get-PnpDeviceProperty -InstanceId $id -KeyName DEVPKEY_Device_DriverVersion -WhatIf:$false).Data }
function Wait-Healthy($id, $seconds) {
    $end = (Get-Date).AddSeconds($seconds)
    while ((Get-Date) -lt $end) {
        try {
            if ((Get-PnpDevice -InstanceId $id).Status -eq 'OK' -and (netsh wlan show interfaces | Select-String '^\s*State\s*:')) { return $true }
        } catch { }
        Start-Sleep -Seconds 2
    }
    return $false
}
function Remove-AddedDriver($published, $id) {
    if ($published -notmatch '^oem\d+\.inf$') { throw "Refusing to remove unexpected driver name '$published'" }
    pnputil /delete-driver $published /uninstall /force
    pnputil /scan-devices | Out-Null
    "Adapter working: $(Wait-Healthy $id 45), driver version: $(Get-DriverVersion $id)"
}

if ($Undo) {
    if (-not (Test-Path $stateFile)) { throw "No record of an installed driver at $stateFile" }
    $s = Get-Content $stateFile -Raw | ConvertFrom-Json
    if (-not $PSCmdlet.ShouldProcess($s.Published, 'Remove this driver and go back to the previous one')) { return }
    Assert-Admin
    Remove-AddedDriver $s.Published $s.InstanceId
    'RESULT: UNDONE'
    return
}

if (-not $InfPath) { throw 'Give the driver with -InfPath, or use -Undo.' }
$inf  = (Resolve-Path $InfPath).Path
$text = Get-Content $inf -Raw
$id   = (Get-NetAdapter -Name $Adapter).PnPDeviceID
$chip = [regex]::Match($id, '(VID_\w{4}&PID_\w{4}|VEN_\w{4}&DEV_\w{4})').Value
if (-not $chip) { throw "Could not read a chip ID for $Adapter" }
if ($text -notmatch [regex]::Escape($chip)) { throw "This driver does not list your adapter ($chip). Not installing." }

$cats = @([regex]::Matches($text, '(?im)^\s*CatalogFile[^=]*=\s*"?([^\s;"]+)') | ForEach-Object { $_.Groups[1].Value } | Select-Object -Unique)
if (-not $cats) { throw 'This driver names no catalog file, so it cannot be verified. Not installing.' }
foreach ($c in $cats) {
    $path = Join-Path (Split-Path $inf) $c
    if (-not (Test-Path $path)) { throw "Catalog file $c is missing. Not installing." }
    $sig = Get-AuthenticodeSignature $path
    if ($sig.Status -ne 'Valid') { throw "The signature on $c is $($sig.Status). Not installing." }
    "Signature OK: $c, signed by $($sig.SignerCertificate.GetNameInfo('SimpleName', $false))"
}
$new = [version][regex]::Match($text, '(?im)^\s*DriverVer\s*=\s*[^,\r\n]+,\s*([\d.]+)').Groups[1].Value
$old = Get-DriverVersion $id
"Adapter: $chip   current driver: $old   new driver: $new"

if (-not $PSCmdlet.ShouldProcess($Adapter, "Install driver $new")) { return }
Assert-Admin
$out = pnputil /add-driver $inf /install
$code = $LASTEXITCODE
$out
$published = [regex]::Match(($out -join "`n"), 'oem\d+\.inf').Value
if (-not $published) { throw "pnputil did not add the driver (exit $code)" }
[pscustomobject]@{ Published = $published; InstanceId = $id; OldVersion = $old } | ConvertTo-Json | Set-Content $stateFile -Encoding UTF8

if (-not (Wait-Healthy $id 45)) {
    'The adapter did not start with the new driver, so I am removing it.'
    Remove-AddedDriver $published $id
    'RESULT: ROLLED BACK'
    exit 2
}
$now = Get-DriverVersion $id
if ([version]$now -ne $new) { "RESULT: NOT IN USE. Windows kept version $now."; exit 3 }
"RESULT: INSTALLED $now. Restart needed: $($code -eq 3010)"
