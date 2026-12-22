<#
.SYNOPSIS
  Tests one saved Wi-Fi network: does it connect, give an address, and stay up?
.DESCRIPTION
  Run it on the problem network, then on a phone hotspot, and compare the results.
  If this PC is already on the network, it measures without disconnecting.
  Otherwise it switches networks, which interrupts your internet for a moment.
.PARAMETER Fallback
  A saved network to return to if the test fails.
.EXAMPLE
  powershell -ExecutionPolicy Bypass -File .\Test-WifiNetwork.ps1 -Name "Home" -Fallback "My phone"
#>
param(
    [Parameter(Mandatory = $true)][string]$Name,
    [string]$Fallback,
    [string]$Adapter = 'Wi-Fi',
    [ValidateRange(1, 10)][int]$Attempts = 4,
    [ValidateRange(5, 600)][int]$Seconds = 35
)

$ErrorActionPreference = 'Stop'

function Get-CurrentNetwork {
    $i = (netsh wlan show interfaces) -join "`n"
    if ($i -match '(?m)^\s*State\s*:\s*connected\s*$') { [regex]::Match($i, '(?m)^\s*SSID\s*:\s*(.+?)\s*$').Groups[1].Value }
}
function Join-Network([string]$network, [int]$limit) {
    $clock = [Diagnostics.Stopwatch]::StartNew()
    netsh wlan connect name="$network" | Out-Null
    while ($clock.Elapsed.TotalSeconds -lt $limit) {
        Start-Sleep -Milliseconds 500
        if ((Get-CurrentNetwork) -eq $network) { return [math]::Round($clock.Elapsed.TotalSeconds, 1) }
    }
    return $null
}
function Wait-Gateway([int]$limit) {
    $end = (Get-Date).AddSeconds($limit)
    while ((Get-Date) -lt $end) {
        $ip = Get-NetIPAddress -InterfaceAlias $Adapter -AddressFamily IPv4 -ErrorAction SilentlyContinue | Where-Object { $_.IPAddress -notlike '169.254.*' }
        $route = Get-NetRoute -DestinationPrefix '0.0.0.0/0' -InterfaceAlias $Adapter -ErrorAction SilentlyContinue | Select-Object -First 1
        if ($ip -and $route) { return $route.NextHop }
        Start-Sleep -Milliseconds 700
    }
    return $null
}
function Measure-Link([string]$gateway) {
    $ping = New-Object Net.NetworkInformation.Ping
    $rows = @()
    $end = (Get-Date).AddSeconds($Seconds)
    while ((Get-Date) -lt $end) {
        foreach ($t in @(@('Router', $gateway), @('Internet', '1.1.1.1'))) {
            $ok = $false; $ms = $null
            try { $r = $ping.Send($t[1], 900); $ok = $r.Status -eq 'Success'; if ($ok) { $ms = $r.RoundtripTime } } catch { }
            $rows += [pscustomobject]@{ To = $t[0]; Ok = $ok; Ms = $ms }
        }
        Start-Sleep -Milliseconds 300
    }
    $rows | Group-Object To | ForEach-Object {
        $good = @($_.Group | Where-Object Ok)
        $stat = $good | Measure-Object Ms -Average -Maximum
        [pscustomobject]@{
            To = $_.Name; Sent = $_.Count; Lost = $_.Count - $good.Count
            LossPercent = [math]::Round(100 * ($_.Count - $good.Count) / $_.Count, 1)
            AverageMs = if ($good) { [math]::Round($stat.Average, 1) }; MaxMs = $stat.Maximum
        }
    }
}

$passed = $false
$already = (Get-CurrentNetwork) -eq $Name
foreach ($n in 1..$Attempts) {
    if ($already) { 'Already connected; measuring without disconnecting.' }
    else {
        $took = Join-Network $Name 12
        if ($null -eq $took) { "Attempt ${n}: did not connect"; continue }
        "Attempt ${n}: connected in $took s"
    }
    $gateway = Wait-Gateway 15
    if (-not $gateway) { '  Connected, but the router gave no address'; $already = $false; continue }
    $result = @(Measure-Link $gateway)
    $result | Format-Table -AutoSize | Out-String
    $passed = ($result | Where-Object To -eq 'Router').LossPercent -le 10
    break
}

if ($passed) { 'RESULT: PASS (10% or less lost to the router)'; exit 0 }
if ($Fallback -and (Get-CurrentNetwork) -ne $Fallback) {
    foreach ($n in 1..3) { if ($null -ne (Join-Network $Fallback 12)) { 'Switched to the fallback network.'; break } }
}
'RESULT: FAIL'
exit 2
