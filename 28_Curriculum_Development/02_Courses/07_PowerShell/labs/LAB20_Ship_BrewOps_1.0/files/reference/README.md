# BrewOps

PowerShell operations toolkit for the Brewbase reference application (training material).

## Commands

| Command | Purpose | Safe to repeat | `-WhatIf` |
|---|---|---|---|
| `Get-BrewHealth` | Disk and optional endpoint checks | yes (read-only) | n/a |
| `New-BrewReport` | JSON report, one per day | yes (replaces the day's file) | yes |
| `New-BrewUser` | Onboard a user in a JSON directory | yes (`AlreadyExists`) | yes |
| `Remove-BrewTempData` | Delete files older than N days | yes | yes |
| `Get-BrewConfig` | Show effective settings | yes | n/a |

## Install and run

```powershell
Import-Module ./src/BrewOps/BrewOps.psd1
Get-BrewHealth | New-BrewReport -OutputDir ./reports
./bin/Invoke-BrewOpsNightly.ps1 -OutputDir ./reports   # exit 0 healthy, 1 warning, 2 critical, 4 error
```

## Configuration

Defaults live in `src/BrewOps/Config/brewops.psd1` (no secrets). A parameter beats the file; the file beats the built-in default.

## Test, build, release

```powershell
Invoke-Pester ./tests                       # Pester 5
./build.ps1 -Version 1.0.0 -RepositoryPath ./repo
```

Releases are immutable: a version already in the repository is never overwritten. See `CHANGELOG.md`.
