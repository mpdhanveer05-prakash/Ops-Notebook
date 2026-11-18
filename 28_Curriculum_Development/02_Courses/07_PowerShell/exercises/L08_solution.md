# C07-L08 Error handling and debugging: reference solution and marking notes

Two parts: the practical assignment (`Copy-Reports.ps1`) and the lab fix (`labs/LAB08_The_Provisioning_Script_Says_Done_But_Nothing_Happened/files/Provision-Brewbase.fixed.ps1`, installed by `solution.ps1`). Both were run in Windows PowerShell 5.1.

## Assignment: `Copy-Reports.ps1`

```powershell
[CmdletBinding()]
param(
    [Parameter(Mandatory)][string]$CsvPath,
    [string]$OutDir = (Join-Path (Get-Location) 'reports')
)
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

$servers = @(Import-Csv -LiteralPath $CsvPath)
if ($servers.Count -eq 0) { throw "No servers found in ${CsvPath}." }
New-Item -ItemType Directory -Path $OutDir -Force | Out-Null

$failed = New-Object System.Collections.Generic.List[string]
foreach ($s in $servers) {
    try {
        $dest = Join-Path $OutDir "$($s.Name).txt"
        Copy-Item -LiteralPath (Join-Path $s.Source 'report.txt') -Destination $dest
        cmd /c "type `"$dest`" >nul"
        if ($LASTEXITCODE -ne 0) { throw "native check failed with exit code $LASTEXITCODE" }
        Write-Verbose "Collected $($s.Name)"
    }
    catch {
        Write-Warning "FAILED $($s.Name): $($_.Exception.Message)"
        $failed.Add($s.Name)
    }
}

if ($failed.Count -gt 0) { throw "Report collection failed for: $($failed -join ', ')" }
Write-Output 'All reports collected.'
```

Observed results (child process, two source folders `a` and `b`):

| Input | Exit code | Output |
|---|---|---|
| both folders exist | 0 | `All reports collected.` |
| `srv2` points to a missing folder | 1 | `WARNING: FAILED srv2: Cannot find path '...\nope\report.txt' because it does not exist.` and an error "Report collection failed for: srv2"; `srv1.txt` was collected; no success message |
| header row only | 1 | error "No servers found in ...\empty.csv." |

The default for `-OutDir` uses `Get-Location`, not `$PSScriptRoot` (which is empty in a `param()` default for a `[CmdletBinding()]` script on Windows PowerShell 5.1).

## Marking notes

| Criterion | Evidence |
|---|---|
| Defensive settings | `Set-StrictMode -Version Latest` and `$ErrorActionPreference = 'Stop'` before any work |
| Per-server handling | Each server in its own `try`/`catch`; the catch records and continues; one bad server does not hide the good ones |
| Native check | `$LASTEXITCODE` read directly after the `cmd` call and converted into an error |
| Final outcome | Non-zero exit with the failed names listed; no success message unless all succeeded |
| Assertions | Empty CSV fails with a clear message |
| No swallowing | No empty `catch`; every failure appears in a warning and in the final error |

Common weaker answers: a single `try` around the whole loop (the first failure stops everything), `$ErrorActionPreference = 'SilentlyContinue'` "so the script does not crash", checking `$?` instead of `$LASTEXITCODE`, and printing the success message before testing the failure list.

## Lab: what was wrong and how it was fixed

| # | Fault in the broken script | Symptom | Fix in `Provision-Brewbase.fixed.ps1` |
|---|---|---|---|
| 1 | `Copy-Item` failure is non-terminating, so the `try` never catches it | A red error scrolls past; no `payments.cfg`; script says complete | `$ErrorActionPreference = 'Stop'` and `-ErrorAction Stop` semantics; catch records the service |
| 2 | `& $Validator $dest` exit code ignored | `validate: unreplaced token` printed, then `OK web` | `if ($LASTEXITCODE -ne 0) { throw ... }` immediately after the call |
| 3 | `$failedCout++` (typo of `$failedCount`) in the `catch` | Even when the catch runs, `exit 1` never happens | `Set-StrictMode -Version Latest`; a `List[string]` named `$failed` that is checked at the end |
| 4 | `Get-ChildItem $OutDir -Filter *.conf` while files are `*.cfg` | `summary.txt` is empty | Correct filter, exclude failed services, and `throw 'Nothing was provisioned.'` when none were |

A fifth defect appears when the script is rewritten as an advanced function or script: `$PSScriptRoot` inside a `param()` default is empty in Windows PowerShell 5.1 with `[CmdletBinding()]`, so the default for `-Validator` is set in the body. A sixth is `"No services in $ConfigPath: ..."`, which does not parse; use `${ConfigPath}`.

Verified: after `setup.ps1` the lab's `check.ps1` printed 9 `FAIL` lines; after `solution.ps1` it printed `All checks passed.`
