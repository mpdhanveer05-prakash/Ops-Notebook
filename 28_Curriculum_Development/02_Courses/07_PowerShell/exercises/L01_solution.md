# C07-L01 Two PowerShells and a cross-platform setup: reference solution and marking notes

`labs/LAB01_Same_Shell_Two_Operating_Systems/solution.ps1` automates the report runs and writes a model `choice.md`. What was actually run while authoring: Windows PowerShell 5.1 (build 5.1.26100.9711) on Windows 11. PowerShell 7 and Linux were **not** run there, so the 7 and Linux columns below are what a correct run should show, not a recorded run.

## Expected report values

| Field | Windows PowerShell 5.1 (recorded) | PowerShell 7 on Windows (expected) | PowerShell 7 on Ubuntu (expected) |
|---|---|---|---|
| `PSEdition` | `Desktop` | `Core` | `Core` |
| `PSVersion` | `5.1.26100.9711` | the 7.x version you installed | the 7.x version you installed |
| `Platform` | `Windows` | `Windows` | `Linux` |
| `DotNetRuntime` | `.NET Framework 4.8.9363.0` | `.NET` followed by the version your build uses | same |
| `ProfilePath` | `...\Documents\WindowsPowerShell\Microsoft.PowerShell_profile.ps1` | `...\Documents\PowerShell\Microsoft.PowerShell_profile.ps1` | `~/.config/powershell/Microsoft.PowerShell_profile.ps1` |
| `DirectorySeparator` | `\` | `\` | `/` |
| `SetContentFirstByte` | `E9` | `C3` | `C3` |
| `ProfileMarker` | `brewbase-c07` | `brewbase-c07` | `brewbase-c07` |

`PSReadLineVersion` and `PredictionSource` are filled in only when PSReadLine is loaded (an interactive shell); in a `-NoProfile` non-interactive run they are `null`. That is not an error.

## Model `choice.md`

> **Decision:** use PowerShell 7 (the current LTS release, version recorded from `$PSVersionTable.PSVersion` in `report-7.json`) for all new Brewbase scripts and for the Ubuntu build agents. Keep Windows PowerShell 5.1 only for the vendor module that does not load in 7 and for the existing scheduled tasks on the jump host, until each is tested and switched to `pwsh -File`.
> **Evidence:** the support dates were read from the PowerShell support lifecycle page on the day of the lab; PowerShell 7.4 LTS has ended support (November 2026), so no image may pin it.
> **Next review:** a calendar reminder two months before the end-of-support date of the LTS line I installed.
> **Three differences seen in the reports:** `PSEdition` Desktop against Core; `.NET Framework 4.8` against modern .NET; default file encoding first byte `E9` against `C3`. A script that would break: one that calls `Get-WmiObject` or uses `curl` as an alias.

## Marking notes

| Requirement | Evidence | Typical shortfall |
|---|---|---|
| 1. PowerShell 7 installed, exact version recorded | `report-7.json` has `PSEdition` `Core` and a 7.x `PSVersion` | Report made in 5.1 and renamed |
| 2. `check.ps1` accepts reports | All `PASS` lines | Marker missing because `-NoProfile` was used |
| 3. Linux report (if available) | `Platform` `Linux`, separator `/` | Report copied from Windows |
| 4. VS Code | `code --list-extensions` shows `ms-vscode.powershell`; the session menu shows both shells | Extension installed but only one shell selectable |
| 5. `choice.md` | Decision, exceptions, evidence, review date | Version not stated, or no support date |
| 6. Three differences and one breaking script | Named from the reports | Differences copied from the lesson without checking the reports |
| 7. All checks pass | `check.ps1` exit code 0 | Used `-Allow51Only` without installing 7 |

A submission that passes the checker but whose note names no support date and no review date should be marked as incomplete.
