# Instructions for agents

## Here to fix someone's Wi-Fi?

Read and follow [`skills/fix-wifi-dropouts/SKILL.md`](skills/fix-wifi-dropouts/SKILL.md). Start with `Get-WifiReport.ps1`, which changes nothing.

You may be using the Wi-Fi you are testing. Arrange a fallback network before any step that disconnects it.

## Here to change this repository?

- Scripts must run on Windows PowerShell 5.1 and contain only ASCII characters.
- `Get-WifiReport.ps1` stays read-only.
- Any script that changes a setting must save the original first, support `-WhatIf` and `-Undo`, and restore the original if the adapter stops working.
- Never commit network names, MAC addresses, passwords, logs, or driver files.
- Keep the scripts inside the skill folder, so that copying the folder copies everything.
- If you change what a script does, update `SKILL.md` and `README.md` to match.

Before committing, check that each script parses, then run the report and the `-WhatIf` previews:

```powershell
Get-ChildItem .\skills\fix-wifi-dropouts\scripts\*.ps1 | ForEach-Object {
    $e = $null
    [void][Management.Automation.Language.Parser]::ParseFile($_.FullName, [ref]$null, [ref]$e)
    "$($_.Name): $(@($e).Count) errors"
}
```
