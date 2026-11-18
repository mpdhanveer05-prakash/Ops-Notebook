# C07-L13 Make BrewOpsPorts portable: reference solution and marking notes

`labs/LAB13_BrewOps_Passes_On_Windows_And_Fails_On_Linux/solution.ps1` rewrites the five faulty functions and copies the reference tests from `files/reference_tests/BrewOpsPorts.Tests.ps1`.

## The five faults and fixes

| # | Function | Fault (category) | Linux symptom (expected, not run) | Fix |
|---|---|---|---|---|
| 1 | `Get-BrewLogFiles` | alias `ls` (command) | `-Filter` not a parameter of `/bin/ls` | `Get-ChildItem -Path $Directory -Filter *.log` |
| 2 | `Get-BrewLogErrorCount` | alias `cat` (command) | `cat` rejects `-Raw` | `Get-Content -LiteralPath $Path -Raw` |
| 3 | `Get-BrewHostInfo` | `Get-WmiObject` (command) | term not recognized | `RuntimeInformation::OSDescription`, `[Environment]::MachineName` |
| 4 | `Get-BrewConfigPath` | hard-coded `\` (path) | `root\config\brewops.json` instead of `root/config/brewops.json` | `Join-Path (Join-Path $Root 'config') 'brewops.json'` |
| 5 | `Get-BrewDefault` | `data/defaults.json` vs `Data/Defaults.json` (path, case) | file not found | use the exact names `Data` and `Defaults.json` |

## What was verified, and how

On Windows PowerShell 5.1.26100.9711 (authoring machine):

- `setup.ps1` then `check.ps1` printed five `FAIL` lines (aliases, Windows-only cmdlet, backslash, case, no tests) and exited with 1.
- `solution.ps1` then `check.ps1` printed five `PASS` lines, a `SKIP` for the Pester run and `All checks passed`.
- The five fixed functions were called by hand and returned the expected values (`root\config\brewops.json` on Windows, `3000`, `brew-orders`, `2`, `o.log`).

**Not verified:** the Pester 5 reference tests (only Pester 3.4.0 was available), the Linux failure messages and the fixed module on PowerShell 7 or Linux. A person must run the reference tests on both platforms before the lab is called validated.

## Notes for markers

- The test suite must compute expected paths with `Join-Path`; a literal `'root\config\brewops.json'` passes on Windows and fails on Linux, which defeats the lab.
- Reject any fix that deletes a failing test, wraps a function body in `try { } catch { }` to hide the error, or skips a test unconditionally.
- A strong `FAILURES.md` gives the actual text of each error and names the category; "works on my machine" is not a cause.
- Static analysis: a clean `Invoke-ScriptAnalyzer` run with the settings file (not run by the author), and a justification for any suppression.
