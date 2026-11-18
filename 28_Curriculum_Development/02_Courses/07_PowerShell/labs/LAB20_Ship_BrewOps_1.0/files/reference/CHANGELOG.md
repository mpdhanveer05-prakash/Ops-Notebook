# Changelog

All notable changes to BrewOps. Versions follow semantic versioning: MAJOR for breaking changes to public commands, MINOR for new commands or parameters, PATCH for fixes.

## [1.0.0] - 2026-11-16

### Added
- `New-BrewReport`: JSON health report, one file per day, idempotent, supports `-WhatIf`.
- `New-BrewUser`: onboarding into a JSON directory; idempotent; supports `-WhatIf`.
- `Remove-BrewTempData`: age-based cleanup with `-WhatIf`/`-Confirm`; refuses a drive root.
- Entry script `bin/Invoke-BrewOpsNightly.ps1` with exit codes 0, 1, 2 and 4.
- Pester tests with a 70 percent coverage gate; CI workflow for Windows and Ubuntu; `build.ps1` for a versioned, checksummed package.

### Changed
- `Get-BrewHealth` can check an HTTP endpoint with retries and exponential back-off.

## [0.9.0] - 2026-11-09

### Added
- `Get-BrewConfig` and `Get-BrewHealth` (disk check).
