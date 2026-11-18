# C07-L20 Building a production-grade automation toolkit: knowledge check answers

1. **b) The return value of `ShouldProcess` is not used as a gate.** `SupportsShouldProcess` tells PowerShell the function supports `-WhatIf` and `-Confirm`. `$PSCmdlet.ShouldProcess(target, action)` returns `$false` under `-WhatIf`, but if the caller ignores the return value and always makes the change, `-WhatIf` has no effect. The fix: `if (-not $PSCmdlet.ShouldProcess(...)) { return }` immediately before each change.

2. **b) MINOR.** Adding a new optional parameter with a default is backward-compatible: existing callers still work. MAJOR would apply only if an existing parameter was removed, renamed or its behaviour changed in a way that breaks callers.

3. **Idempotence.** The command reads the directory first and returns `AlreadyExists` without touching anything if the user is already there. Running it twice produces the same result as running it once, so retrying it is safe.

4. **A boundary or refusal test.** Coverage shows which lines ran, not whether the command behaves correctly at its boundaries. A test that calls `New-BrewUser -UserName /` or `Remove-BrewTempData -Path C:\` and asserts that it throws, combined with a `-WhatIf` test that asserts zero changes, would catch this class of bug.

5. `$PSBoundParameters.ContainsKey('LogPath')` — returns `$true` only when the caller explicitly passed `-LogPath`, even if the value equals the default.

6. **The correlation ID (`corrId`).** Each run generates one ID when the module loads. Every log line from that run carries the same ID, so filtering the log by ID shows only that run's lines, even if three runs overlap in the same file.

7. **`1.0.1`** — a bug fix that changes no interface is a PATCH increment. Overwriting `1.0.0` is not acceptable: the existing zip and checksum would be replaced, and servers that already installed `1.0.0` would have different bits to what the repository says.

8. **Root cause: `Get-ACL` is a Windows-only cmdlet not available on Linux.** Correct fix: replace `Get-ACL` with cross-platform code (read permissions with `Get-Item` and check `.Attributes`, or avoid the check entirely if it was defensive). Do not add a Windows-only check and silently skip on Linux — that leaves the Linux path untested. The Windows CI runner passes because `Get-ACL` exists there; the Ubuntu runner reveals the platform dependency.
