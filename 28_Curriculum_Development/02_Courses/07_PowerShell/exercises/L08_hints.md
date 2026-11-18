# C07-L08 Error handling and debugging: assignment hints

These hints cover the practical assignment (hardening `Copy-Reports.ps1`) and, at the end, the lab. Open one at a time, only after a real attempt.

<details>
<summary>Hint 1: the first lines</summary>

Begin with `[CmdletBinding()]`, `param(...)`, then `Set-StrictMode -Version Latest` and `$ErrorActionPreference = 'Stop'`. Read the CSV with `$servers = @(Import-Csv -LiteralPath $CsvPath)` and throw if `$servers.Count -eq 0`. The `@( )` makes `.Count` work for zero or one rows.
</details>

<details>
<summary>Hint 2: one server, one try</summary>

Put the `Copy-Item` and the native check for one server inside a `try { } catch { }` inside the `foreach`. In the `catch`, call `Write-Warning` with the server name and the message, and add the name to a `List[string]` or an array. Do not `throw` from the `catch`, otherwise the remaining servers are skipped.
</details>

<details>
<summary>Hint 3: the native check</summary>

Run `cmd /c "type `"$dest`" >nul"` and read `$LASTEXITCODE` on the very next line: `if ($LASTEXITCODE -ne 0) { throw "native check failed with exit code $LASTEXITCODE" }`. Because the `throw` is inside the `try`, your own `catch` records the failure for that server. To test it, point one server at a `report.txt` that has been copied but then deleted, or temporarily change the command to `cmd /c exit 5`.
</details>

<details>
<summary>Hint 4: the end of the script</summary>

After the loop: `if ($failed.Count -gt 0) { throw "Report collection failed for: $($failed -join ', ')" }` and only then `Write-Output 'All reports collected.'`. Test the exit code by running the script as a child process: `powershell -NoProfile -File .\Copy-Reports.ps1 ...; $LASTEXITCODE`.
</details>

<details>
<summary>Hint 5: the string trap</summary>

`"No servers found in $CsvPath: nothing to do"` is a parse error in PowerShell, because `$CsvPath:` is read as a drive-qualified variable. Write `${CsvPath}` or `$($CsvPath)` before a colon.
</details>

<details>
<summary>Hint 6 (lab): finding the four faults</summary>

Fault 1 shows up as soon as you add `-ErrorAction Stop` to `Copy-Item`. Fault 2 is visible in the output ("validate: unreplaced token ...") followed by "OK". Fault 3 only matters once the `catch` runs, and strict mode names the misspelled variable. Fault 4: the summary file is empty even though two `.cfg` files exist; look at the `-Filter`. After fixing all four, remember to add an assertion that something was provisioned.
</details>
