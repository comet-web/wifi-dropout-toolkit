---
name: fix-wifi-dropouts
description: Diagnose and fix Wi-Fi that keeps disconnecting, dropping or failing to connect on one Windows 10 or 11 PC. Use this skill whenever someone says their Wi-Fi keeps dropping, turns off by itself, disconnects randomly, connects but has no internet, or works on every device except this computer, even if they only ask to "reset the network" or "update the Wi-Fi driver". Also use it for USB Wi-Fi dongles, for "Dynamic key exchange did not succeed within configured time", "The network is disconnected by the driver" or "The specific network is not available", for WLAN-AutoConfig events 8002, 8003 and 11006, and for a 169.254 address on Wi-Fi. Bundles PowerShell scripts for a read-only report, a network comparison test, and power-saving and driver changes that can be undone.
license: MIT
compatibility: Windows 10 or 11 with English system text, Windows PowerShell 5.1. Two of the four scripts need administrator approval.
---

# Fix Wi-Fi dropouts on one Windows PC

Find out which part is failing before changing anything: the adapter, its driver, Windows, the router, or the internet line. Comparing two networks on the same PC separates most of these within minutes. Guessing at fixes hides the evidence.

The scripts are in `scripts/` next to this file. Run them with
`powershell -NoProfile -ExecutionPolicy Bypass -File <script>`.

| Script | Changes anything? | Administrator? |
|---|---|---|
| `Get-WifiReport.ps1` | No | No |
| `Test-WifiNetwork.ps1` | Switches network, unless already on it | No |
| `Set-WifiPowerSaving.ps1` | Yes, `-Undo` restores | Yes |
| `Install-WifiDriver.ps1` | Yes, `-Undo` restores | Yes |

## Protect the connection you are using

You may depend on the Wi-Fi you are testing. If it drops between two of your commands, you can be cut off with the PC offline.

- Get a fallback first: a phone hotspot the PC has already joined once, or a cable. Pass it as `-Fallback`.
- Do each disruptive step in **one** command that also reconnects. Never disconnect in one command and reconnect in the next.
- Tell the person before the connection drops, and check that no download, call or scheduled job is relying on it.

## Workflow

### 1. Report (changes nothing)

Run `Get-WifiReport.ps1`. Note the driver's age, the failures per day, the most common reasons, and the longest run of good days. You need that last number in step 5.

### 2. Compare two networks

```powershell
.\Test-WifiNetwork.ps1 -Name "Home network" -Fallback "Phone hotspot"
.\Test-WifiNetwork.ps1 -Name "Phone hotspot"
```

Ask the person to move the phone until its signal roughly matches the home network. Without that, a strong hotspot only shows that a strong signal works.

### 3. Read the results

| Result | What it shows | What it does not show |
|---|---|---|
| Hotspot good, home bad, similar signal | The adapter, driver and Windows can hold a connection. Look at the router, its channel, or how the two work together | Which of those three it is |
| Both bad | The fault follows the PC: adapter, driver, USB port or power | That the router is fine |
| Router pings lost | The Wi-Fi link is failing | Why |
| Router pings fine, internet pings lost | Wi-Fi is fine. Look at the router's internet line | A fault on this PC |
| Connected, but a 169.254 address | The PC joined but got no address from the router | Whether the request or the reply was lost |
| Key exchange fails often, but sometimes works | The saved password is right. Security messages are lost or late | Which side loses them |
| Key exchange always fails | Check the password first | A hardware fault |

"Disconnected by the user" is also logged when a **program** asks for the disconnect, so it does not prove that a person did it.

### 4. Change one thing, then repeat step 2

Take the first one that fits the evidence:

1. **Restart the router.** Unplug it for 30 seconds. Do not press its reset button, which erases its settings.
2. **Move a USB adapter** to another port, away from USB 3 devices.
3. **Power saving:** `Set-WifiPowerSaving.ps1`. Most likely when drops follow idle time or sleep.
4. **Driver:** `Install-WifiDriver.ps1 -InfPath <file.inf>`. Find the chip ID in the report, and search for it in the Microsoft Update Catalog or on the maker's site. Avoid driver-updater tools. If two drivers fail the same way, stop blaming the driver.
5. **Router channel:** 2.4 GHz on 1, 6 or 11, with 20 MHz width. The owner must sign in; don't guess passwords. If they can't, write a short message for them to send to their internet provider.
6. **Go around it:** a network cable, or an adapter that supports 5 GHz and current Windows.

Leave a full Windows network reset until last. It erases saved networks and VPN settings, and it can't help if another network already works on the same PC.

Preview both change scripts with `-WhatIf`. To run one as administrator and still read its output:

```powershell
$script = 'C:\full\path\scripts\Set-WifiPowerSaving.ps1'
$log = Join-Path $env:TEMP 'wifi-step.log'
$cmd = "try { & '$script' *> '$log' } catch { `$_ | Out-File '$log' -Append; exit 1 }; exit `$LASTEXITCODE"
$p = Start-Process powershell.exe -Verb RunAs -Wait -PassThru -ArgumentList '-NoProfile', '-ExecutionPolicy', 'Bypass', '-Command', "`"$cmd`""
"exit $($p.ExitCode)"; Get-Content $log
```

Windows shows the person an approval prompt. If they decline it, nothing ran: ask before trying again. Trust the `RESULT:` line in the log.

### 5. Confirm it before calling it fixed

Dropouts come in bursts, so a good hour proves little. Call it fixed only when the connection has lasted longer than the longest good spell in the report, and for at least a full day. Then run the report again and compare failures per day.

## Privacy

Reports hide network names by default. Leave `-ShowNames` off for anything that will be shared. Keep network names, MAC addresses and Wi-Fi passwords out of web searches, and never run `netsh ... key=clear`.

## What to tell the person

Use plain words, in this order:

1. What is failing, and the test that shows it.
2. What you changed, and how to undo it.
3. The one thing to do next.
4. What is still uncertain.
