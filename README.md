# Wi-Fi Dropout Toolkit: an agent skill for Wi-Fi that keeps disconnecting on Windows

**Wi-Fi keeps dropping on one Windows 10 or 11 PC while every other device is fine?** This skill lets an AI agent find out which part is failing (the adapter, driver, Windows, router or internet line) and fix it with changes that can be undone.

It is an [Agent Skill](skills/fix-wifi-dropouts/SKILL.md) with four PowerShell scripts. People can run the scripts without an agent too.

## Use it with an AI agent

**Claude Code:**

```
/plugin marketplace add comet-web/wifi-dropout-toolkit
/plugin install wifi-dropout-toolkit@wifi-dropout-toolkit
```

**Other agents that read `SKILL.md` files:** copy the `skills/fix-wifi-dropouts` folder into the agent's skills folder.

**Any other agent:** give it this link and ask it to follow the instructions:

```
https://raw.githubusercontent.com/comet-web/wifi-dropout-toolkit/main/skills/fix-wifi-dropouts/SKILL.md
```

Then describe the problem in your own words, for example: *"My Wi-Fi keeps disconnecting on this PC, but my phone is fine."*

## Symptoms it covers

- Wi-Fi disconnects by itself, many times a day
- Wi-Fi works on every device except one PC
- Connected to Wi-Fi, but no internet, or an address starting with `169.254`
- A USB Wi-Fi adapter (dongle) that keeps dropping
- These messages in the Windows Wi-Fi log (`WLAN-AutoConfig`):
  - `Dynamic key exchange did not succeed within configured time` (events 8002 and 11006)
  - `The network is disconnected by the driver` (event 8003)
  - `The specific network is not available` (event 8002)

## The tests and what they prove

| Test | If it goes well | If it goes badly |
|---|---|---|
| **Read the Wi-Fi log** | No failures logged: look at the internet line instead | Shows when it fails and the reason Windows gives |
| **Same PC, phone hotspot** | The adapter, driver and Windows can hold a connection | The fault follows the PC |
| **Hotspot at the same signal strength** | Weak signal is not the reason | The adapter struggles at that signal level |
| **Ping the router** | The Wi-Fi link is working | The Wi-Fi link is failing, not the internet provider |
| **Ping the internet** | The whole path works | If the router still answers, the fault is beyond the Wi-Fi |
| **Check for a `169.254` address** | The router gave this PC an address | The PC joined the Wi-Fi but got no address |
| **Try a second driver** | If the drops stop, the old driver was at fault | The same failure on two drivers points away from the driver |
| **Turn off power saving** | If the drops stop, power saving was the cause | Power saving is not the main cause |
| **Change the router's channel** | If the drops stop, the old channel was crowded or a poor match | The channel is not the main cause |
| **Use a network cable** | Everything except the Wi-Fi works | The fault is not only in the Wi-Fi |

Three rules keep the results honest:

1. **Change one thing at a time**, and run the same test before and after.
2. **Compare fairly.** Move the phone until its signal matches the router's.
3. **Wait before calling it fixed.** Dropouts come in bursts, so give it at least a full day, and longer than the longest good spell in the log.

## The scripts

| Script | What it does | Changes anything? |
|---|---|---|
| `Get-WifiReport.ps1` | Adapter, driver, power settings, nearby networks, and failures by day and reason | No |
| `Test-WifiNetwork.ps1` | Connects, checks for an address, and measures lost pings to the router and internet | Switches network, unless already on it |
| `Set-WifiPowerSaving.ps1` | Turns off power saving for the adapter and USB | Yes. `-Undo` restores it |
| `Install-WifiDriver.ps1` | Checks a driver's chip ID and signature, then installs it | Yes. `-Undo` removes it |

To run them yourself, open PowerShell in `skills/fix-wifi-dropouts/scripts`:

```powershell
powershell -ExecutionPolicy Bypass -File .\Get-WifiReport.ps1
powershell -ExecutionPolicy Bypass -File .\Test-WifiNetwork.ps1 -Name "Your router" -Fallback "Your phone"
```

The last two scripts need an administrator window. Add `-WhatIf` to preview what they would do.

## Good to know

- Needs English-language Windows, because the scripts read Windows' own text output.
- Expects one Wi-Fi adapter, named `Wi-Fi`. For another name, add `-Adapter "Your name"`.
- **Status:** the report and network test have been run in full. For the two scripts that make changes, only the previews and safety checks have been tested so far, so preview first.
- Reports hide network names unless you add `-ShowNames`. Read a report before you post it.
- No driver files are included, because they belong to their makers.

## Common questions

**Why does Wi-Fi drop on my PC but not on my phone?**
They use different adapters and drivers, and often different bands. Many cheap USB adapters support only 2.4 GHz, while phones usually prefer 5 GHz. The hotspot test shows which side to look at.

**What does "Dynamic key exchange did not succeed within configured time" mean?**
The PC and router did not finish setting up security in time. If it works some of the time, the saved password is right and the messages are being lost or delayed. If it never works, check the password first.

**Should I do a Windows network reset?**
Leave it until last. It erases saved networks and VPN settings, and it can't help if the PC already works well on another network.

**Should I use a driver-updater app?**
No. Use the [Microsoft Update Catalog](https://www.catalog.update.microsoft.com/) or the maker's website.

## Contributing

Reports from other adapters and Windows languages are welcome. See [AGENTS.md](AGENTS.md) for the rules, which apply to people and agents. Remove network names and device addresses first.

[MIT License](LICENSE). Made with [Claude Code](https://claude.com/claude-code).
