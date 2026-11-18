# C07-LAB03 Rotate and archive Brewbase logs

> Lesson: [C07-L03 Providers, drives and the file system](../../lessons/L03_Providers_Drives_And_The_File_System.md) · Tier: `local` · Cost: free · About 60 to 90 minutes · Status: draft

## Objective

Write `rotate.ps1`, a script that finds JSON log files older than seven days, compresses them into dated archives, deletes each original only after the archive has been verified, reports the space saved, and supports a safe dry run with `-WhatIf`.

## Environment and cost

Windows PowerShell 5.1 or PowerShell 7 on Windows or Linux. No network, no accounts, no cost. All files are created in your temp folder and removed by the cleanup script.

## Prerequisites

[C07-L02](../../lessons/L02_Discovery_And_The_Object_Pipeline.md) and [C07-L03](../../lessons/L03_Providers_Drives_And_The_File_System.md) read.

## Tools and versions

Any PowerShell 5.1 or 7. The scripts were run on Windows PowerShell 5.1 (build 5.1.26100.9711, Microsoft.PowerShell.Archive 1.0.1.0) during authoring. They have **not** been run on PowerShell 7 or Linux. The reference solution adds `System.IO.Compression.FileSystem` explicitly because Windows PowerShell 5.1 does not load it by default; PowerShell 7 does not need it, and adding it there is harmless.

## What you will build

```text
<temp>/c07-lab03/
  logs/        fixture: 24 JSON-lines logs (orders-api and inventory-api, 12 days) and README.txt
  rotate.ps1   you complete it (the starter has five TODO steps)
  archive/     rotate.ps1 creates it: brewbase-logs-YYYY-MM-DD.zip files and report.json
```

Ages are chosen so the cutoff is unambiguous: the file for "N days ago" is N days minus one hour old, so days 1 to 7 are recent (14 files) and days 8 to 12 are old (10 files, five archives). `README.txt` is 30 days old but is not a `.json` log and must not be touched.

## Steps

1. **Create the fixture and the starter script.**

   ```powershell
   powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\setup.ps1
   ```

   Expected output (paths differ):

   ```text
   Lab folder ready: C:\Users\you\AppData\Local\Temp\c07-lab03
   Fixture: 25 files in logs (24 JSON logs from the last 12 days plus README.txt).
   Complete C:\Users\you\AppData\Local\Temp\c07-lab03\rotate.ps1, run it with -WhatIf first, then for real, then run check.ps1
   ```

2. **Look at the fixture** and note which files are older than seven days:

   ```powershell
   Get-ChildItem "$env:TEMP\c07-lab03\logs" | Sort-Object LastWriteTime | Select-Object Name, Length, LastWriteTime
   ```

3. **Complete `rotate.ps1`** by following the TODO comments. Work in this order: list the old files (print them without changing anything), group them by date, then add the archive, the verification and only at the end the deletion.

4. **Dry run first.** Nothing may be created or removed:

   ```powershell
   & "$env:TEMP\c07-lab03\rotate.ps1" -LogPath "$env:TEMP\c07-lab03\logs" -ArchivePath "$env:TEMP\c07-lab03\archive" -WhatIf
   ```

   You should see `What if:` lines for every file that would be removed.

5. **Run it for real**, then run it a second time. The second run must print `Nothing to rotate.`

   ```powershell
   & "$env:TEMP\c07-lab03\rotate.ps1" -LogPath "$env:TEMP\c07-lab03\logs" -ArchivePath "$env:TEMP\c07-lab03\archive"
   ```

   Expected last line of the first run (the byte count depends on the compressor, so yours may differ by a few hundred bytes): `Archived 10 files into 5 archives; saved 216770 bytes.`

6. **Read `report.json`** in the archive folder and confirm the numbers against the archives.

## Validation

```powershell
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\check.ps1
```

`check.ps1` prints `PASS`/`FAIL` lines and exits 1 on failure (15 checks): no old `.json` left, the 14 recent files and `README.txt` untouched, five dated archives holding ten files whose names match the archive date and whose content is readable, `report.json` consistent with the archives, a harmless second run, and a `-WhatIf` run on a throw-away copy of the fixture that must change nothing. It prints the dry-run lines for that copy; that is expected. `solution.ps1` writes a reference `rotate.ps1` and runs a dry run and a real run; use it after your own attempt.

## Troubleshooting

| Symptom | Cause | Fix |
|---|---|---|
| `Compress-Archive : The path '...archive' either does not exist` in a `-WhatIf` run | In Windows PowerShell 5.1, `Compress-Archive` checks the destination folder even with `-WhatIf` | In dry-run mode, test the folder first and print a message instead (see the reference solution) |
| `Unable to find type [IO.Compression.ZipFile]` | The assembly is not loaded in Windows PowerShell 5.1 | `Add-Type -AssemblyName System.IO.Compression.FileSystem` at the top |
| `FAIL no .json log older than 7 days remains` | Deletion happens only after verification, and verification failed or was skipped | Print the verification result; compare `Name` and `Length` of each file with the zip entry |
| `FAIL README.txt untouched` | Filter used `*` instead of `*.json`, or no `-File` | Filter on `*.json` and add `-File` |
| `FAIL 5 dated archives exist found 1` | Grouped by month, or all files put in one archive | Group by `LastWriteTime.ToString('yyyy-MM-dd')` |
| The second run fails with "archive already exists" | `Compress-Archive` refuses to overwrite an existing zip | Skip when nothing is old; use `-Update` if a zip for that date exists |
| `FAIL -WhatIf keeps all 24 logs` | `-WhatIf` is not passed to `Remove-Item`, or the script ignores the switch | Pass `-WhatIf:$WhatIf` (or branch) on every command that changes state |

## Cleanup

```powershell
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\cleanup.ps1
```

## Stretch goals

- Add a `-Confirm`-style prompt: ask once before deleting, and skip the prompt when the script runs unattended.
- Keep the archives for 30 days and delete older ones, with `-WhatIf` support.
- Make the script write a one-line summary to a log file with a timestamp, using `Add-Content`.
- Run the same script in PowerShell 7 and compare the zip entry names with `Expand-Archive` on Linux.
