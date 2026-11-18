# C07-LAB20 Ship BrewOps 1.0

> Lesson: [C07-L20 Building a production-grade automation toolkit](../../lessons/L20_Building_A_Production_Grade_Automation_Toolkit.md) · Tier: `local` · Cost: Free · About 240 minutes · Status: draft · Automation: `partial` · Broken start: no

## Objective

Take the BrewOps module from a 0.9.0 prototype (two commands, three tests) to a signed, checksummed 1.0 release: five commands (Get-BrewHealth, Get-BrewDiskInfo, New-BrewUser, Remove-BrewTempData, Invoke-BrewNightly), structured logging with a correlation ID, retries, `-WhatIf` on every command that changes state, Pester tests above 70 % coverage, a CI workflow that passes on Windows and Ubuntu, and a versioned package published to a local repository.

## Environment and cost

Free. Runs entirely on your local machine. PowerShell 7 current LTS (or Windows PowerShell 5.1 — see the notes in section 4.10 of the lesson for 5.1 quirks). Pester 5 and PSScriptAnalyzer must be installed from the PowerShell Gallery. A GitHub account is needed only for the optional CI run.

## Prerequisites

C07-L13 (Pester and PSScriptAnalyzer), C07-L16 (scheduling and unattended running), C07-L19 (execution policy, signing). Pester 5.6+; PSScriptAnalyzer 1.22+.

## Tools and versions

Developed on Windows 11, PowerShell 7.4, Pester 5.6, PSScriptAnalyzer 1.22. The core steps work on PowerShell 5.1 with minor differences noted.

## What you will build

```text
BrewOps/
  src/BrewOps/
    BrewOps.psd1          module manifest (version 1.0.0)
    BrewOps.psm1          module root
    Public/
      Get-BrewHealth.ps1
      Get-BrewDiskInfo.ps1
      New-BrewUser.ps1
      Remove-BrewTempData.ps1
      Invoke-BrewNightly.ps1
    Private/
      Write-BrewLog.ps1
      Invoke-BrewRetry.ps1
      Get-BrewDirectoryUser.ps1
      Get-BrewConfig.ps1
    Config/brewops.psd1   defaults; no secrets
  bin/
    Invoke-BrewOpsNightly.ps1   thin entry script
  tests/
    BrewOps.Tests.ps1
  build.ps1
  CHANGELOG.md
  README.md
  PSScriptAnalyzerSettings.psd1
  .github/workflows/ci.yml    (optional CI)
  dist/                        (created by build.ps1)
```

## Steps

### Part A — Set up the prototype

1. **Install tools:**
   ```powershell
   Install-Module Pester -Force -SkipPublisherCheck
   Install-Module PSScriptAnalyzer -Force
   ```
2. **Clone or download the prototype.** The lab starter is in `labs/_shared/brewops-toolkit-0.9.0/`. Copy it to `%TEMP%\c07-lab20\BrewOps`.
3. **Run the existing tests:**
   ```powershell
   cd %TEMP%\c07-lab20\BrewOps
   Invoke-Pester -CI -CodeCoverage
   ```
   Expected: 3 tests pass, coverage is around 40 %.

### Part B — Add commands and tests

4. **Add `New-BrewUser.ps1`** (from lesson section 7.2). Add at least three Pester tests: an already-existing user returns `AlreadyExists`, a `-WhatIf` run returns nothing and touches no files, and a new user returns `Created`.
5. **Add `Remove-BrewTempData.ps1`** (from the practical assignment). Add the four required tests.
6. **Add `Invoke-BrewNightly.ps1`:** calls `Get-BrewHealth`, `Get-BrewDiskInfo`, logs the results, returns `[pscustomobject]@{HealthStatus; DiskFree; RanAtUtc}`.
7. **Run PSScriptAnalyzer:**
   ```powershell
   Invoke-ScriptAnalyzer -Path .\src\BrewOps -Recurse -Settings .\PSScriptAnalyzerSettings.psd1
   ```
   Fix all findings or add a justified suppression attribute.
8. **Run the full test suite:**
   ```powershell
   Invoke-Pester -CI -CodeCoverage
   ```
   Coverage must be 70 % or above.

### Part C — Build and publish

9. **Update the CHANGELOG** with a `## [1.0.0] - 2026-11-18` heading listing the five commands as *Added*.
10. **Build:**
    ```powershell
    .\build.ps1 -Version 1.0.0
    ```
    Expected: `dist\BrewOps-1.0.0.zip` and `dist\BrewOps-1.0.0.sha256`.
11. **Create a local repository and publish:**
    ```powershell
    $repo = "$env:TEMP\c07-lab20\LocalRepo"
    New-Item $repo -ItemType Directory -Force
    Register-PSResourceRepository -Name BrewOpsLocal -Uri $repo -Trusted
    Publish-PSResource -Path dist\BrewOps-1.0.0 -Repository BrewOpsLocal
    ```
12. **Install from the local repository:**
    ```powershell
    Install-PSResource -Name BrewOps -Version 1.0.0 -Repository BrewOpsLocal -Scope CurrentUser
    Import-Module BrewOps
    New-BrewUser -UserName brewops-dev -WhatIf
    ```
    Expected: `What if: Performing the operation "Create user with role barista" on target "brewops-dev"`.

### Part D — Optional: CI workflow

13. Push the repository to GitHub. The `.github/workflows/ci.yml` file runs on push: `Invoke-Pester -CI -CodeCoverage` on `windows-latest` and `ubuntu-latest`, then builds the package when a tag starting with `v` is pushed.
14. Create a release tag: `git tag v1.0.0 && git push origin v1.0.0`. Verify that the workflow produces a zip attachment.

### Part E — Peer review

15. Swap repositories with a colleague (or review the sample repository in `labs/_shared/brewops-review-target/`). Open the [review checklist](#review-checklist) and write one finding per row: file, line, observation, risk, suggested fix.

## Validation

```powershell
.\check.ps1
```

Checks (read-only): Pester passes with zero failures; coverage is 70 % or above; `dist\BrewOps-1.0.0.zip` exists; the SHA256 file exists and matches; the CHANGELOG contains `[1.0.0]`; the installed module's `ModuleVersion` is `1.0.0`; `New-BrewUser -WhatIf` outputs a "What if" line and returns nothing; `Remove-BrewTempData -Path C:\ -Confirm:$false` throws.

## Troubleshooting

| Symptom | Cause | Fix |
|---|---|---|
| `Invoke-Pester : Could not find module PSCoverageCompatibility` | Pester 5 coverage needs the latest build | `Update-Module Pester -Force` |
| `Publish-PSResource: Repository 'BrewOpsLocal' not found` | Repository not registered | Run the `Register-PSResourceRepository` step |
| `ShouldProcess` calls are logged but `-WhatIf` does not stop the change | Return value of `ShouldProcess` is ignored | Add `if (-not $PSCmdlet.ShouldProcess(...)) { return }` before the change |
| Coverage drops below 70 % after adding a command | The new command has no tests | Add at least a happy-path test and a `-WhatIf` test for each new command |
| `build.ps1` throws "CHANGELOG.md has no entry" | Version not in CHANGELOG | Add `## [1.0.0] - date` before the existing entries |

## Cleanup

```powershell
Uninstall-PSResource -Name BrewOps -Version 1.0.0
Unregister-PSResourceRepository -Name BrewOpsLocal
Remove-Item $env:TEMP\c07-lab20 -Recurse -Force
```

## Review checklist

| Area | Check | Finding? |
|---|---|---|
| Structure | One command per file, named after the function | |
| Structure | Only `src/BrewOps` is released (no tests in the zip) | |
| Safety | Every command that changes state uses `SupportsShouldProcess` | |
| Safety | Dangerous operations use `ConfirmImpact = 'High'` | |
| Safety | Drive roots and non-existent paths are refused | |
| Errors | `throw` for caller errors; `try/catch` with rethrow for unexpected failures | |
| Secrets | No credentials or tokens in configuration files or the log | |
| External calls | Retries on transient failures; not on non-idempotent operations | |
| Logging | Every public call writes at least a summary structured log line | |
| Logging | Correlation ID appears on every log line of a run | |
| Output | Public commands return objects, not text | |
| Configuration | Explicit parameter beats config, which beats built-in default | |
| Portability | No Windows-only cmdlets or hard-coded backslashes in cross-platform code | |
| Tests | Coverage at or above 70 % | |
| Tests | `-WhatIf` and second-run (idempotence) tests exist | |
| Help | Comment-based help on every public command | |
| Release | CHANGELOG has an entry for this version | |
| Release | The zip and checksum are in `dist/`; the zip does not include tests | |

## Verification record

Not run on a real machine. The lab was designed on Windows 11 with PowerShell 7.4; steps requiring a GitHub repository or a network connection are marked optional.

## Stretch goals

- Sign the release package with the lab certificate from C07-LAB19 and test installation under `AllSigned`.
- Add `-TimestampServer` to the signing call and explain what changes after the certificate expires.
- Add a drift check: compare `Get-InstalledPSResource -Name BrewOps` with the local repository and alert if the installed version is older than the latest.
