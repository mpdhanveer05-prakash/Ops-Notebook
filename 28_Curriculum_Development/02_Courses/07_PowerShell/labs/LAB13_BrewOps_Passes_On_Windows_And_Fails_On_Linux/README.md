# C07-LAB13 BrewOps passes on Windows and fails on Linux

> Lesson: [C07-L13 Testing with Pester and static analysis](../../lessons/L13_Testing_With_Pester_And_Static_Analysis.md) · Tier: `local-vm` · Cost: free · About 150 minutes · Status: draft · **Broken-start lab**

## Objective

Write Pester 5 tests for a module that works on Windows, run it on the Ubuntu VM where five things fail, diagnose each failure from its error message, and fix the module so the same suite passes on both platforms.

## Environment and cost

Windows PowerShell 5.1 or PowerShell 7 on Windows, plus the Ubuntu Server 24.04 VM with PowerShell 7 (C07-L01). Pester 5 on both (`Install-Module Pester -MinimumVersion 5.0 -Scope CurrentUser -Force -SkipPublisherCheck` on Windows PowerShell 5.1). PSScriptAnalyzer optional but recommended. No cost.

## Prerequisites

C07-L12 and C07-L13 sections 4 to 7.

## Tools and versions

Pester 5.x, PSScriptAnalyzer 1.2x, PowerShell 7 current LTS on the VM. The scripts in this folder were run only on Windows PowerShell 5.1.26100.9711 (with in-box Pester 3.4.0).

## What you will build

```text
%TEMP%\c07-lab13\
  BrewOpsPorts\     provided module: Public\ (six functions), Private\, Data\Defaults.json, manifest
  tests\            you write BrewOpsPorts.Tests.ps1 here
```

## Steps

1. **Create the starting state on Windows.**

   ```powershell
   powershell -NoProfile -ExecutionPolicy Bypass -File .\setup.ps1
   ```

   Expected: `Lab folder ready: ...\c07-lab13` and a hint line.

2. **Prove the fault exists.** Run `.\check.ps1`. Expected (recorded on Windows PowerShell 5.1):

   ```text
   FAIL no Windows-only aliases (Get-BrewLogErrorCount.ps1:cat, Get-BrewLogFiles.ps1:ls)
   FAIL no Windows-only cmdlets (Get-BrewHostInfo.ps1:Get-WmiObject)
   FAIL no hard-coded backslash separators (Get-BrewConfigPath.ps1:$Root\config\brewops.json)
   FAIL file and folder names in Get-BrewDefault match the real case
   FAIL tests file has at least 7 It blocks (found 0)
   SKIP Pester 5 is not installed here; ...
   5 check(s) failed
   ```

   The exit code is 1. (Ignore that the checks name the faults: in the real lab you find them from the Linux failures first, and use `check.ps1` as the final confirmation.)

3. **Write the tests.** Create `tests\BrewOpsPorts.Tests.ps1` with at least seven `It` blocks covering the six public functions (`Get-BrewLogFiles`, `Get-BrewLogErrorCount`, `Get-BrewHostInfo`, `Get-BrewConfigPath`, `Get-BrewFileLabel`, `Get-BrewDefault`). Use `$TestDrive`, build expected paths with `Join-Path`, and include one `Mock ... -ModuleName BrewOpsPorts` with `Should -Invoke`. Run `Invoke-Pester .\tests -Output Detailed`. On Windows everything passes.

4. **Run on Linux.** Copy the folder to the VM (`scp -r` the whole `c07-lab13` folder), then:

   ```bash
   pwsh -NoProfile -Command "Invoke-Pester ./c07-lab13/tests -Output Detailed"
   ```

   Expected: five failures. Write the exact error text of each into `FAILURES.md`. Illustrative messages (not recorded): a `-Filter` parameter error, a `cat` option error, `Get-WmiObject` not recognized, a path with the wrong separator, a file not found for `data/defaults.json`.

5. **Diagnose and fix.** For each failure decide: path, command or data (lesson 5.3). Fix the module under `BrewOpsPorts\Public`. Rerun on Windows, copy again, rerun on Linux until both are green.

6. **Check.** On Windows, `.\check.ps1`; on the VM, `pwsh ./check.ps1` with `LAB_DIR` set to the lab folder (`export LAB_DIR=$HOME/c07-lab13`; the scripts use `[IO.Path]::GetTempPath()` otherwise). Expected after the fix: five `PASS` lines, the Pester result line, then `All checks passed`.

7. **Static analysis.** Add `PSScriptAnalyzerSettings.psd1` (lesson 4.8) and run `Invoke-ScriptAnalyzer -Path .\BrewOpsPorts -Recurse -Settings .\PSScriptAnalyzerSettings.psd1`. Expected: no output.

## Validation

`check.ps1` parses each module file with the PowerShell parser and checks: no Windows-only aliases (`ls`, `cat`, `sleep`, `rm`, `cp`, `mv`, `ps`, `curl`, `wget`, `diff`, `kill`), no `Get-WmiObject`/`Get-EventLog`/`Get-CimInstance`, no hard-coded separators in the module's string literals, the folder and file names used by `Get-BrewDefault` match the real case, the tests file has at least seven `It` blocks, and (when Pester 5 is installed) `Invoke-Pester` reports zero failures with at least seven passes. These checks are specific to this lab's module; they are a teaching stand-in for PSScriptAnalyzer.

## Troubleshooting

| Symptom | Cause | Fix |
|---|---|---|
| Pester prints parameter errors on `Should -Be` | Pester 3 is loaded | Import Pester 5 explicitly |
| `Install-Module` error about publisher | In-box signed Pester | `-SkipPublisherCheck -Force` |
| Tests pass on Windows but the Linux run reports `The term 'Import-Module' ...` or cannot find the module | Wrong relative path in `BeforeAll` | Build the path with `Join-Path (Join-Path $PSScriptRoot '..') 'BrewOpsPorts'` |
| `check.ps1` says the Data file is a case mismatch on Windows | The literal names in `Get-BrewDefault` do not match `Data`/`Defaults.json` exactly | Fix the literals; Windows hides the problem, the check does not |
| Only four failures on Linux | A test did not cover one of the faulty functions | Add the missing test |

## Cleanup

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File .\cleanup.ps1
```

On the VM: `rm -rf ~/c07-lab13`.

## Stretch goals

1. Add a `-Skip` condition to a Windows-only test and prove it is skipped on Linux.
2. Configure coverage for `BrewOpsPorts\Public` and set a 70 percent target.
3. Write a GitHub Actions job (C11) that runs the suite on `windows-latest` and `ubuntu-latest` (outline only).
