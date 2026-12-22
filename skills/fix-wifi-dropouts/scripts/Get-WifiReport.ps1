<#
.SYNOPSIS
  Shows why Wi-Fi keeps dropping on this PC. Read-only: changes nothing.
.DESCRIPTION
  Summarises the adapter, its driver, its power settings, nearby networks, and the
  connection failures in the Windows Wi-Fi log. Network names are replaced with
  "Network 1", "Network 2" and so on, so the report is safer to share.
.PARAMETER ShowNames
  Show real network names. Do not post that version publicly.
.EXAMPLE
  powershell -ExecutionPolicy Bypass -File .\Get-WifiReport.ps1
#>
param(
    [string]$Adapter = 'Wi-Fi',
    [ValidateRange(1, 90)][int]$Days = 7,
    [switch]$ShowNames
)

$ErrorActionPreference = 'Stop'
$names = @{}
function Get-Label([string]$name) {
    if (-not $name) { return '(hidden)' }
    if ($ShowNames) { return $name }
    if (-not $names.ContainsKey($name)) { $names[$name] = "Network $($names.Count + 1)" }
    $names[$name]
}
function Get-Field([string]$text, [string]$pattern) {
    [regex]::Match($text, "(?m)^\s*(?:$pattern)\s*:\s*(.+?)\s*$").Groups[1].Value
}

$nic = Get-NetAdapter -Name $Adapter
"== Adapter"
"Name:    $($nic.InterfaceDescription)"
"Status:  $($nic.Status), $($nic.LinkSpeed)"
"Driver:  $($nic.DriverVersion), dated $($nic.DriverDate), from $($nic.DriverProvider)"
"Chip ID: $([regex]::Match($nic.PnPDeviceID, '(VID_\w{4}&PID_\w{4}|VEN_\w{4}&DEV_\w{4})').Value)"

"`n== Power saving"
$ss = Get-NetAdapterAdvancedProperty -Name $Adapter -RegistryKeyword '*SelectiveSuspend' -ErrorAction SilentlyContinue
"Adapter selective suspend: $(if ($ss) { $ss.DisplayValue } else { 'not offered by this driver' })"
$usb = powercfg /qh SCHEME_CURRENT 2a737441-1930-4402-8d77-b2bebba308a3 48e6b7a6-50f5-4782-a5d4-53bb8f07e226 | Select-String 'Current AC Power Setting Index:\s*0x([0-9a-fA-F]+)'
"USB selective suspend (plugged in): $(if ($usb) { if ([Convert]::ToInt32($usb.Matches[0].Groups[1].Value, 16)) { 'On' } else { 'Off' } } else { 'unknown' })"

"`n== Current connection"
$link = (netsh wlan show interfaces) -join "`n"
"State: $(Get-Field $link 'State')"
$ssid = Get-Field $link 'SSID'
if ($ssid) { "On $(Get-Label $ssid): signal $(Get-Field $link 'Signal'), channel $(Get-Field $link 'Channel'), $(Get-Field $link 'Radio type')" }

"`n== Nearby networks"
$scan = (netsh wlan show networks mode=bssid) -join "`n"
foreach ($m in [regex]::Matches($scan, '(?ms)^SSID \d+ :(.*?)$(.*?)(?=^SSID \d+ :|\z)')) {
    $signals  = [regex]::Matches($m.Groups[2].Value, '(?m)^\s*Signal\s*:\s*(\d+%)') | ForEach-Object { $_.Groups[1].Value }
    $channels = [regex]::Matches($m.Groups[2].Value, '(?m)^\s*Channel\s*:\s*(\d+)') | ForEach-Object { $_.Groups[1].Value }
    "$(Get-Label $m.Groups[1].Value.Trim()): signal $($signals -join '/'), channel $($channels -join '/')"
}

"`n== Wi-Fi log, last $Days days"
$events = @(Get-WinEvent -FilterHashtable @{
    LogName = 'Microsoft-Windows-WLAN-AutoConfig/Operational'
    Id = 8001, 8002, 8003, 11006
    StartTime = (Get-Date).AddDays(-$Days)
} -ErrorAction SilentlyContinue)
if (-not $events) { 'No events found.'; return }
"Oldest event found: $($events[-1].TimeCreated) (the log is small, so older ones may be gone)"
$events | Group-Object { $_.TimeCreated.ToString('yyyy-MM-dd') } | Sort-Object Name | ForEach-Object {
    $g = $_.Group
    "$($_.Name)  connected=$(@($g | Where-Object Id -eq 8001).Count)  failed to connect=$(@($g | Where-Object Id -eq 8002).Count)  security failed=$(@($g | Where-Object Id -eq 11006).Count)  dropped=$(@($g | Where-Object Id -eq 8003).Count)"
}
"`nReasons:"
$events | Where-Object { $_.Id -in 8002, 8003 } | ForEach-Object {
    $kind = if ($_.Id -eq 8002) { 'failed ' } else { 'dropped' }
    "$kind | $(Get-Field $_.Message 'Failure Reason|Reason')"
} | Group-Object | Sort-Object Count -Descending | ForEach-Object { '{0,5}  {1}' -f $_.Count, $_.Name }
