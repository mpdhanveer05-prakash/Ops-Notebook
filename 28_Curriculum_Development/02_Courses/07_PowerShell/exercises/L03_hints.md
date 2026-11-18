# C07-L03 Rotate and archive Brewbase logs: assignment hints

Open one hint at a time, only after a real attempt.

<details>
<summary>Hint 1: start read-only</summary>

Write the selection first and print it: `Get-ChildItem -LiteralPath $LogPath -Filter *.json -File | Where-Object { $_.LastWriteTime -lt $cutoff }`. You should see 10 files and no `README.txt`. Do not add `Compress-Archive` or `Remove-Item` until this prints exactly what you expect.
</details>

<details>
<summary>Hint 2: the cutoff and the empty case</summary>

`$cutoff = (Get-Date).AddDays(-$OlderThanDays)`. Wrap the selection in `@( ... )` so that `.Count` works when there are zero or one items. If the count is 0, print `Nothing to rotate.` and `return`. The check runs your script twice and expects the second run to do nothing and not fail.
</details>

<details>
<summary>Hint 3: one archive per date</summary>

`Group-Object -Property { $_.LastWriteTime.ToString('yyyy-MM-dd') }` gives one group per date; the group's `Name` is the date text and `Group` holds the files. The archive name is `"brewbase-logs-$($group.Name).zip"` inside `$ArchivePath`, built with `Join-Path`. `Compress-Archive -LiteralPath $paths -DestinationPath $zip` takes an array of full paths (`$group.Group.FullName`).
</details>

<details>
<summary>Hint 4: verifying the archive</summary>

In Windows PowerShell 5.1 add `Add-Type -AssemblyName System.IO.Compression.FileSystem` first. Then `$zip = [IO.Compression.ZipFile]::OpenRead($path)`, read `$zip.Entries` (each has `Name` and `Length`), and call `$zip.Dispose()` in a `finally` block so the file is not left locked (you cannot delete an open zip). Compare every original's `Name` and `Length` with an entry. Only when all match, call `Remove-Item -LiteralPath`.
</details>

<details>
<summary>Hint 5: -WhatIf</summary>

Declare `[switch]$WhatIf` and pass `-WhatIf:$WhatIf` to every command that changes state (`New-Item`, `Compress-Archive`, `Remove-Item`). In Windows PowerShell 5.1, `Compress-Archive -WhatIf` fails if the destination folder does not exist, so in dry-run mode test the folder and print a message such as `What if: would create <zip> with 2 files` instead. Skip the verification and the report in dry-run mode, because there is no archive to verify.
</details>

<details>
<summary>Hint 6: the report</summary>

Keep running totals while you loop: files archived, archives, bytes original (`Measure-Object -Property Length -Sum` on the group before deleting), bytes archived (`(Get-Item -LiteralPath $zip).Length`). After the loop, build a `[pscustomobject]` with the six fields and pipe it to `ConvertTo-Json | Set-Content`. `BytesSaved` is `BytesOriginal - BytesArchived`.
</details>

<details>
<summary>Hint 7: a check fails about the second run or -WhatIf</summary>

Run the script by hand with the same parameters the check uses: `& .\rotate.ps1 -LogPath <logs> -ArchivePath <archive>` twice, then with `-WhatIf` on a fresh copy of the fixture (rerun `setup.ps1`). Look for a command that is not covered by the switch, or an error when the archive folder already exists.
</details>
