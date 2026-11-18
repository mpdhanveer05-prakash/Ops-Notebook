# C07-L03 Rotate and archive Brewbase logs: reference solution and marking notes

`labs/LAB03_Rotate_And_Archive_Brewbase_Logs/solution.ps1` writes the reference `rotate.ps1` into the working folder and runs a dry run and a real run. It was run on Windows PowerShell 5.1 (Microsoft.PowerShell.Archive 1.0.1.0): the unsolved starter fails 8 of the checks that apply, and with the reference solution `check.ps1` printed PASS for all 15 checks. It has not been run on PowerShell 7 or Linux.

## Expected results on the fixture

| Item | Expected |
|---|---|
| Files older than 7 days | 10 (days 8 to 12, two services each); `README.txt` (30 days old) is **not** a candidate |
| Archives | 5, named `brewbase-logs-<date>.zip` with the dates of the five oldest days |
| Remaining in `logs` | 14 recent `.json` files and `README.txt` |
| `report.json` | FilesArchived 10, ArchiveCount 5, BytesOriginal 229000, BytesArchived about 12230 (varies slightly with the compressor), BytesSaved = BytesOriginal - BytesArchived (216770 when archived is 12230) |
| Second run | prints `Nothing to rotate.`; archives unchanged |
| `-WhatIf` on a fresh fixture | 24 logs remain, no archive created, `What if:` lines printed |

## Reference design (summary)

1. `$cutoff = (Get-Date).AddDays(-$OlderThanDays)`; `$old = @(Get-ChildItem -Path $LogPath -Filter *.json -File | Where-Object { $_.LastWriteTime -lt $cutoff })`; if `$old.Count -eq 0`, print `Nothing to rotate.` and `return`.
2. Create `$ArchivePath` if missing (`New-Item -Force -WhatIf:$WhatIf`).
3. Group by `LastWriteTime.ToString('yyyy-MM-dd')`, sorted by name. For each group: in dry-run mode print the planned actions (using `Compress-Archive -WhatIf` only if the folder exists) and `Remove-Item -WhatIf`, then `continue`. Otherwise `Compress-Archive` (with `-Update` if the zip exists), open the zip with `ZipFile.OpenRead`, compare every original's name and length, `Dispose()` in `finally`, and **only if all match** `Remove-Item -LiteralPath`. On a mismatch `Write-Error` with `$ErrorActionPreference = 'Stop'` ends the script before deleting.
4. Accumulate counts and bytes; write `report.json` with `ConvertTo-Json`.

## Model `design.md`

> If verification of an archive fails, the script stops at once with an error (because `$ErrorActionPreference` is `Stop`) and does not delete that date's originals; earlier dates already archived stay archived. If `-LogPath` is empty the mandatory parameter prompts or fails, and the script also refuses to run if the folder does not exist, so a missing value can never turn into a path at the drive root. `report.json` is written with `-Encoding UTF8`; in Windows PowerShell 5.1 that adds a byte-order mark, which is acceptable because only PowerShell and tools that accept a BOM read it. For consumers that do not, the script would use `[IO.File]::WriteAllText` instead.

(Note for markers: the reference script relies on `Get-ChildItem` failing for a missing `-LogPath`, as `$ErrorActionPreference = 'Stop'` turns that into a terminating error. A stricter submission adds an explicit `Test-Path` guard; award credit for it.)

## Marking notes

| Requirement | Evidence | Typical shortfall |
|---|---|---|
| 1. Parameters | `Get-Help .\rotate.ps1` or the `param` block | Hard-coded folders |
| 2. One archive per date, other files untouched | Five zips, `README.txt` present | Filter `*` instead of `*.json`; one zip for everything |
| 3. Verify, then delete | Zip opened and entries compared before `Remove-Item` | Deletes right after `Compress-Archive` without checking |
| 4. `-WhatIf` changes nothing | `check.ps1` dry run on the probe copy | `-WhatIf` passed to some commands only |
| 5. Second run harmless | `Nothing to rotate.` | Error "archive already exists" |
| 6. Consistent report | Numbers match the zips | `BytesSaved` computed from hard-coded values |
| 7. `Join-Path`, `-LiteralPath`, no aliases | Read the script | `ls`, `rm`, string concatenation with `\` |
| 9. `design.md` | Covers failure, empty path, encoding | Silent on what happens when verification fails |

A script that passes `check.ps1` but deletes before verifying (for example because the fixture happened to archive correctly) fails requirement 3.
