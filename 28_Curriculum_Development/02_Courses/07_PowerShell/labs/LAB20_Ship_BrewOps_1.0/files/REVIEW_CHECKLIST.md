# PowerShell automation review checklist

Use it on another learner's toolkit (or on the starter). For every finding write: **where**, **what**, **why it matters**, **suggested fix**. A finding without a reason is an opinion.

1. **Structure.** Module with Public/Private, manifest with an explicit export list, thin entry scripts, tests, README, CHANGELOG, version.
2. **Safety.** Every command that changes state supports `-WhatIf`; destructive ones refuse dangerous input (drive roots, empty paths); idempotent (a second run changes nothing).
3. **Errors.** `$ErrorActionPreference = 'Stop'` or `-ErrorAction Stop` where it matters; no empty `catch`; exit codes that a scheduler can use.
4. **Secrets.** None in code, config, logs or tests; credentials come from a vault or an identity.
5. **External calls.** Timeouts, retries only for idempotent calls, back-off, and a clear failure when retries run out.
6. **Logging.** Structured, one correlation ID per run, no secrets, useful at 3 a.m.
7. **Output.** Objects, not formatted text; `[OutputType]`; no `Write-Host` for data.
8. **Config vs parameters.** Defaults in a data file, overrides by parameter, documented precedence.
9. **Portability.** `Join-Path`, no hard-coded drive letters or backslashes, no Windows-only cmdlets without a guard.
10. **Tests.** Behaviour, not implementation; mocks for external calls; `-WhatIf` and failure paths tested; coverage gate (70 percent here) is a floor, not a goal.
11. **Help.** Comment-based help with a synopsis, parameters and an example on every public command.
12. **Release.** Versioned, checksummed, signed (when policy requires), published from a clean build, immutable versions.
