# C07-L03 Providers, drives and the file system: knowledge check answers

1. **b) `HKLM:`.** The Registry provider and its drives (`HKLM:`, `HKCU:`) exist only on Windows. The Environment, Variable, Alias, Function and FileSystem providers exist on every platform.

2. **b) nothing.** In Windows PowerShell 5.1, `-Include` is only effective with `-Recurse` or when the path ends in a wildcard (for example `.\logs\*`). It returned 0 on the authoring machine for a folder with 14 JSON files. Use `-Filter *.json` instead, or add `-Recurse`.

3. In Windows PowerShell 5.1, `-Encoding UTF8` writes UTF-8 **with a byte-order mark** (`EF BB BF`) at the start. The Linux parser does not expect those bytes and fails at "character 1". Prevent it by: (a) writing BOM-less UTF-8 with `[IO.File]::WriteAllText($path, $text)` (recorded bytes `C3 A9` for the test character, no BOM), or (b) running the script in PowerShell 7, where `Set-Content` and `-Encoding UTF8` write BOM-less UTF-8. Also acceptable: configure the consumer to accept a BOM, and test the round trip with a non-ASCII character.

4. `False`, then `True`. In `-Path`, `[1]` is a wildcard set meaning "the character 1", so `a[1].txt` is read as the pattern for a file named `a1.txt`, which does not exist. `-LiteralPath` turns wildcards off and matches the real name. Rule: use `-LiteralPath` for paths that come from data.

5. `"$LogDir\*"` becomes `\*`, which PowerShell resolves to the top-level contents of the current drive's root. With `-Recurse -Force` the command would try to delete system and program folders (the real behaviour was shown with `-WhatIf` in the lesson). Guard:
   ```powershell
   if ([string]::IsNullOrWhiteSpace($LogDir) -or -not (Test-Path -LiteralPath $LogDir -PathType Container)) {
       throw 'Refusing to delete: LogDir is empty or does not exist.'
   }
   ```
   First run: the same command with `-WhatIf`, reading the list of targets; better still, a read-only `Get-ChildItem -LiteralPath $LogDir` that shows exactly what is selected. Credit for also narrowing the selection (extension, age).

6. Saved = 229000 - 12230 = **216770 bytes**. Percentage saved = 216770 / 229000 = 0.9466, which is **94.7 percent**. The checker can recompute BytesOriginal (sum of the uncompressed entry lengths), BytesArchived (sum of the zip file sizes) and therefore BytesSaved from the archives alone. It cannot know what you intended to archive unless the fixture is fixed, which is why the fixture is.

7. ```powershell
   Get-ChildItem Cert:\CurrentUser\My |
       Where-Object { $_.NotAfter -gt (Get-Date) -and $_.NotAfter -lt (Get-Date).AddDays(30) } |
       Sort-Object NotAfter | Select-Object Subject, NotAfter
   ```
   The first condition excludes certificates that have already expired (a different list, perhaps also useful). Credit any equivalent that sorts by `NotAfter` and selects the two properties.

8. Any three: (a) an alias hides the real command and can mean different things on different machines or versions (`curl` is `Invoke-WebRequest` in 5.1); (b) on Linux and macOS `ls`, `cat`, `cp`, `mv` and `rm` are not aliases, so they run native programs with different parameters and text output; (c) the next reader, or the CI agent, may not have your personal aliases; (d) full names are searchable and self-describing, and PSScriptAnalyzer flags aliases in scripts; (e) aliases are for typing speed and a script is typed once.

9. Guard first, then preview:
   ```powershell
   if ([string]::IsNullOrWhiteSpace($work) -or -not (Test-Path -LiteralPath $work -PathType Container)) { throw 'work folder missing' }
   Get-ChildItem -LiteralPath $work -Filter *.tmp -File |
       Where-Object LastWriteTime -lt (Get-Date).AddDays(-3) |
       Remove-Item -WhatIf
   ```
   No `-Recurse`, so subfolders are untouched. Remove `-WhatIf` only after reading the list. Credit also for the `-File` restriction and for using the same pipeline for the preview and the real run.
