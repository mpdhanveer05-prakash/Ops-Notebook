---
id: C07-L03
course: C07
module: C07-M1
title: Providers, drives and the file system
level: beginner
type: hands-on
estimated_minutes: 120
prerequisites: [C07-L02]
environment: local
cost: "Free. No accounts and no paid services."
tools: ["Windows PowerShell 5.1 (outputs recorded on build 5.1.26100.9711, Microsoft.PowerShell.Archive 1.0.1.0) or PowerShell 7", "A temp folder you can write to"]
diagrams: []
labs: [C07-LAB03]
deprecations: []
status: draft
last_reviewed: 2026-11-16
validated_on: null
---

# Providers, drives and the file system

## 1. Lesson introduction

The Brewbase servers write JSON log files all day. Left alone, the log folder fills the disk within weeks, and a full disk stops the orders API. The fix everyone writes sooner or later is a **log rotation** script: find the old files, compress them, check the archives, delete the originals. It sounds easy, and it is also the kind of script that causes outages when it is wrong, because the last step deletes data. A path with a typo, an empty variable that turns `C:\logs\*` into `C:\*`, a file written in the wrong encoding: each of these has ended careers.

PowerShell gives you two things that make this safer. First, **providers**: one set of commands (`Get-ChildItem`, `Get-Item`, `Set-Item`, `Remove-Item`) that works the same way on files, the Windows registry, environment variables, certificates and variables, so you learn the verbs once. Second, the **`-WhatIf` and `-Confirm` switches** that let any command that changes things show what it *would* do first.

In this lesson you will learn how providers and drives work, how to read, search and write files with the right encoding, how to write paths that work on Windows and Linux, why scripts must not use aliases, and how to archive and clean up logs safely. The lab has you write the rotation script for real, with a checker that proves a dry run changes nothing.

**The problem this lesson solves:** file and system housekeeping is repetitive and dangerous. You need commands that behave the same everywhere you look, text handling that does not corrupt data, and a habit of previewing every destructive action.

## 2. Prerequisites

- [C07-L02](L02_Discovery_And_The_Object_Pipeline.md): objects, properties, and the pipeline with `Where-Object`, `Select-Object`, `Sort-Object` and `Measure-Object`.
- You know what a file path, a folder and a file extension are. For the Linux parts, that paths use `/`.

**Self-check:**

1. What does `Get-ChildItem | Sort-Object Length -Descending | Select-Object -First 3` return? (The three largest items, as objects, largest first.)
2. Why must you not put `Format-Table` in the middle of a pipeline? (It outputs formatting objects, not your data.)
3. What type are the values that `Import-Csv` returns? (Strings; cast them for numeric work.)

## 3. Learning objectives

By the end of this lesson you will be able to:

1. Navigate the FileSystem, Registry, Environment, Certificate and Variable providers with the same item cmdlets.
2. Read, search and write files with correct encodings and cross-platform paths.
3. Explain alias and case-sensitivity pitfalls when scripts move between Windows and Linux.
4. Archive and clean up log files safely using `-WhatIf` before making changes.

## 4. Conceptual explanation

### 4.1 Providers and PSDrives

A **provider** is a plug-in that exposes some kind of data store as if it were a folder tree. A **PSDrive** is a named entry point into a provider, written like a drive letter with a colon. You already use one without noticing: `C:` is a PSDrive that belongs to the **FileSystem** provider. `Get-PSProvider` lists the providers, and `Get-PSDrive` lists the drives. On the authoring machine (Windows PowerShell 5.1):

```powershell
Get-PSProvider | Format-Table Name, Drives -AutoSize
```

```text
Name        Drives
----        ------
Registry    {HKLM, HKCU}
Alias       {Alias}
Environment {Env}
FileSystem  {C}
Function    {Function}
Variable    {Variable}
```

```powershell
Get-PSDrive | Format-Table Name, Provider, Root -AutoSize
```

```text
Name     Provider                                  Root
----     --------                                  ----
Alias    Microsoft.PowerShell.Core\Alias
C        Microsoft.PowerShell.Core\FileSystem      C:\
Cert     Microsoft.PowerShell.Security\Certificate \
Env      Microsoft.PowerShell.Core\Environment
Function Microsoft.PowerShell.Core\Function
HKCU     Microsoft.PowerShell.Core\Registry        HKEY_CURRENT_USER
HKLM     Microsoft.PowerShell.Core\Registry        HKEY_LOCAL_MACHINE
Variable Microsoft.PowerShell.Core\Variable
WSMan    Microsoft.WSMan.Management\WSMan
```

(The listing was filtered to the `C:` drive and every non-file-system drive; other disks, if present, are not shown.) The list tells you where PowerShell can walk: files (`C:`), registry hives (`HKLM:`, `HKCU:`), environment variables (`Env:`), certificate stores (`Cert:`), shell variables (`Variable:`), aliases (`Alias:`), functions (`Function:`) and WinRM settings (`WSMan:`, used in L14). Which providers exist depends on the platform: the Registry provider and the `HKLM:`/`HKCU:` drives exist only on Windows, while FileSystem, Environment, Variable, Alias and Function exist everywhere. PowerShell 7 on Linux and macOS also exposes a `Cert:` drive for certificates, but with fewer capabilities than on Windows (verify on your system with `Get-PSDrive`).

You can create your own drive for a long path. `New-PSDrive -Name Logs -PSProvider FileSystem -Root <path>` gives you `Logs:` as a short alias for that folder for the current session; `Remove-PSDrive Logs` removes it. On the authoring machine, `Get-ChildItem Logs:\ -Filter *.json` listed the 14 JSON files of the lab folder through such a drive. Drives created this way last only for the session unless you add `-Persist` (Windows, network paths only), so a script that needs one must create it itself.

### 4.2 One set of commands for every provider

Because every provider speaks the same **item** vocabulary, a handful of commands work everywhere:

| Command | Alias (Windows PowerShell) | Does |
|---|---|---|
| `Get-ChildItem` | `ls`, `dir`, `gci` | List the children of a container (folder, registry key, store) |
| `Get-Item` | `gi` | Get one item |
| `Get-ItemProperty` | `gp` | Read properties (for the registry: its values) |
| `Set-ItemProperty` | `sp` | Change a property or registry value |
| `New-Item`, `Remove-Item`, `Copy-Item`, `Move-Item`, `Rename-Item` | `ni`, `ri`/`rm`, `cp`, `mv`, `rni` | Create, delete, copy, move, rename |
| `Test-Path` | | Does it exist? Returns `True` or `False` |
| `Set-Location`, `Get-Location` | `cd`, `pwd` | Change and show the current location |

The registry, read on Windows:

```powershell
Get-ItemProperty 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion' | Select-Object ProductName, CurrentBuild | Format-List
Get-ChildItem 'HKCU:\Software\Microsoft' | Select-Object -First 3 -ExpandProperty PSChildName
```

```text
ProductName  : Windows 10 Pro
CurrentBuild : 26200

Accessibility
Active Setup
ActiveMovie
```

A registry **key** is like a folder (`Get-ChildItem` lists its subkeys) and its **values** are like properties (`Get-ItemProperty` reads them). Look at the result: `ProductName` says "Windows 10 Pro" although build 26200 is a Windows 11 build. Microsoft never updated that value, so on this machine the registry text is misleading and the build number is the reliable fact. A script that decides by `ProductName` would be wrong. Lesson: provider data is data, not truth; check what the value really means.

Environment variables are items in `Env:`:

```powershell
Get-Item Env:OS | Format-Table Name, Value -AutoSize
$env:PATH.Split([IO.Path]::PathSeparator).Count
```

```text
Name Value
---- -----
OS   Windows_NT
```

`$env:NAME` is the shortcut for reading and writing `Env:NAME`. A change with `$env:X = 'y'` lasts for the current process and the programs it starts; it does not change the machine settings. Certificates are in `Cert:\CurrentUser\...` and `Cert:\LocalMachine\...` (on Windows, `Get-ChildItem Cert:\CurrentUser\Root` lists trusted root certificates, each an `X509Certificate2` object with `Subject`, `NotAfter` and `Thumbprint`; L19 uses them for signing). Variables live in `Variable:`; `Get-ChildItem Variable:` lists every variable in the session, including automatic ones such as `$?`.

One practical consequence of the shared vocabulary: **the same pipeline skills carry over.** `Get-ChildItem Cert:\CurrentUser\My | Where-Object NotAfter -lt (Get-Date).AddDays(30)` finds certificates that expire within 30 days using exactly the `Where-Object` you learned for files.

### 4.3 Listing and finding files

`Get-ChildItem` on a file system path returns `FileInfo` and `DirectoryInfo` objects. The parameters you need:

| Parameter | Effect |
|---|---|
| `-Recurse` | Include everything below, to any depth; `-Depth 2` limits the depth (with `-Recurse`, Windows PowerShell 5.0 and later) |
| `-File`, `-Directory` | Return only files or only folders |
| `-Filter *.json` | Name filter applied by the provider before objects are created; fast; one pattern |
| `-Include *.json, *.log` | Name filter applied by PowerShell afterwards; several patterns; **works only with `-Recurse` or a wildcard path** |
| `-Exclude` | The same, to leave patterns out |
| `-Force` | Include hidden and system items |

The `-Include` rule is a documented trap, and it is real. On the authoring machine, with 14 JSON files in `logs`:

```powershell
(Get-ChildItem .\logs -Include *.json).Count
(Get-ChildItem .\logs -Include *.json -Recurse).Count
(Get-ChildItem .\logs -Filter *.json).Count
```

```text
0
14
14
```

The first command silently returns nothing. Prefer `-Filter` for a single pattern and `-Include` only together with `-Recurse` (or `Get-ChildItem .\logs\*`). `-Force` matters for hidden files: after hiding one file, `-Filter *.json` counted 14, and with `-Force` it counted 15. Scripts that clean up should say explicitly whether hidden files are in scope.

To search **inside** files use `Select-String`, which is "grep" for objects. It returns `MatchInfo` objects with `Filename`, `LineNumber`, `Line` and `Pattern`:

```powershell
Select-String -Path .\logs\orders-api-*.json -Pattern '"requestId":1100,' | Select-Object -First 2 Filename, LineNumber | Format-Table -AutoSize
```

```text
Filename                   LineNumber
--------                   ----------
orders-api-2026-11-04.json        100
orders-api-2026-11-05.json        100
```

The pattern is a **regular expression** by default; add `-SimpleMatch` to search for literal text, `-CaseSensitive` for case, `-List` for only the first match per file, and `-Context 2,2` for surrounding lines. On the same fixture the pattern `"ms":5[0-9]` counted 840 matching lines without `-List` and 24 files with it, which is the difference between "how many lines" and "how many files".

### 4.4 Reading and writing text files

**Reading.** `Get-Content` returns a file as an **array of strings, one per line**. That is what you want for a log, because each line becomes one object in the pipeline. `-Raw` returns the whole file as one string instead (needed for JSON or for multi-line patterns). `-TotalCount 2` reads the first two lines, `-Tail 1` the last one, and `-Tail 20 -Wait` follows a growing log like `tail -f` (stop with Ctrl+C). On a 200-line log:

```powershell
$f = (Get-ChildItem .\logs -Filter orders*.json | Select-Object -First 1).FullName
(Get-Content $f).GetType().Name
(Get-Content $f -Raw).GetType().Name
(Get-Content $f).Count
(Get-Content $f -TotalCount 2).Count
Get-Content $f -Tail 1
```

```text
Object[]
String
200
2
{"ts":"2026-11-04T00:00:00","level":"INFO","svc":"orders-api","msg":"request handled","requestId":1200,"ms":35}
```

`Get-Content` reads the whole file when you do not limit it, so for a multi-gigabyte log use `-Tail`, `-TotalCount` or `Select-String` (which also streams), not `Get-Content big.log | Where-Object ...` on the full file.

**Writing.** Four commands write text. Know their differences:

| Command | Behaviour |
|---|---|
| `Set-Content -Path f -Value x` | Replaces the file's content with strings |
| `Add-Content -Path f -Value x` | Appends to the file |
| `Out-File -FilePath f` (and `>`, `>>`) | Writes what the object would show on screen (formatted, wrapped to a width); for objects prefer `Export-Csv` or `ConvertTo-Json` |
| `[IO.File]::WriteAllText(path, text)` | .NET call; fastest, explicit about encoding, no PowerShell surprises |

`>` and `>>` are `Out-File` with default settings. They are fine at the keyboard and risky in scripts, because of the next topic.

### 4.5 Encodings: the silent corruptor

A text file is bytes, and the **encoding** is the rule that maps characters to bytes. The letter `e` with an acute accent (U+00E9) is the byte `E9` in the Windows-1252 code page and the two bytes `C3 A9` in UTF-8. A program that reads with the wrong rule shows garbage or a question mark. Windows PowerShell 5.1 and PowerShell 7 have **different defaults**, which is the classic source of damage when files move between them or to Linux. This is what each 5.1 command wrote for that one character (bytes in hex, recorded on the authoring machine):

```powershell
Set-Content a.txt $e                      # E9 0D 0A
Set-Content b.txt $e -Encoding UTF8       # EF BB BF C3 A9 0D 0A
$e | Out-File c.txt                       # FF FE E9 00 0D 00 0A 00
$e > d.txt                                # FF FE E9 00 0D 00 0A 00
Set-Content e.txt $e -Encoding ASCII      # 3F 0D 0A   (a question mark: the character could not be stored)
[IO.File]::WriteAllText('f.txt', $e)      # C3 A9
```

(`$e` is `[string][char]0xE9`; `0D 0A` is the Windows line ending.) Reading the lines:

- `Set-Content` with no encoding wrote ANSI (`E9`).
- `Set-Content -Encoding UTF8` wrote UTF-8 **with a byte-order mark** (`EF BB BF`, three bytes at the start). Many Linux tools do not expect a BOM, and a BOM at the start of a JSON or shell file breaks some parsers.
- `Out-File` and `>` wrote **UTF-16** (`FF FE ... 00`), two bytes per character, which most tools treat as binary.
- `-Encoding ASCII` replaced the character with `?`, permanently losing information.
- The .NET call wrote UTF-8 without a BOM, the format most other systems expect.

Reading has the same problem in reverse. The file `f.txt` above is UTF-8 without a BOM. Windows PowerShell 5.1 reads BOM-less files as ANSI by default:

```powershell
(Get-Content b.txt) -eq $e                        # True  (the BOM tells it the file is UTF-8)
(Get-Content f.txt -Encoding UTF8) -eq $e         # True
(Get-Content f.txt) -eq $e                        # False (read as ANSI: two wrong characters)
```

**PowerShell 7 changes the defaults:** every cmdlet that writes text uses **UTF-8 without a BOM** by default (the lab report from L01 shows `C3` as the first byte). In PowerShell 7 `-Encoding UTF8` also means no BOM, and `utf8BOM` is the explicit BOM option; the values `utf8NoBOM`, `utf8BOM`, `utf32` and others exist (not run on the authoring machine; check `Get-Help Set-Content -Parameter Encoding` in your version). The consequences for your scripts:

1. **State the encoding explicitly** whenever a file may leave the machine or be read by another tool: `-Encoding UTF8` in 7, and in 5.1 either accept the BOM or use the .NET call for BOM-less output.
2. **Do not use `>` for data files** in scripts that run on 5.1.
3. **Use JSON or CSV with a stated encoding** for files exchanged between systems, and test the round trip with one non-ASCII character.

### 4.6 Paths that work on Windows and Linux

Windows paths look like `C:\Brewbase\logs\orders.json`; Linux paths like `/var/log/brewbase/orders.json`. Windows PowerShell accepts both `\` and `/` on Windows, but PowerShell 7 on Linux accepts only `/`. Two rules keep scripts portable:

- **Never build a path by joining strings with a backslash.** Use `Join-Path` (or `[IO.Path]::Combine`), which uses the right separator for the platform.
- **Use `$PSScriptRoot`** (the folder of the running script, L04) to find files next to your script, not a hard-coded folder.

```powershell
Join-Path 'C:\Brewbase' 'logs\orders.json'                    # C:\Brewbase\logs\orders.json
Split-Path 'C:\Brewbase\logs\orders.json' -Parent             # C:\Brewbase\logs
Split-Path 'C:\Brewbase\logs\orders.json' -Leaf               # orders.json
Split-Path 'C:\Brewbase\logs\orders.json' -Qualifier          # C:
[IO.Path]::GetExtension('orders.json')                        # .json
[IO.Path]::DirectorySeparatorChar                             # \ on Windows, / on Linux
(Resolve-Path .\logs).Path                                    # the full path of a relative path (it must exist)
```

All of these outputs were recorded on Windows. `Resolve-Path` fails if the path does not exist; `Join-Path` does not care, because it only builds text. `Test-Path` answers whether it exists.

**Wildcards are special in `-Path`.** The characters `*`, `?` and `[ ]` are wildcards for the parameter `-Path`. A real file called `report[1].txt` therefore breaks the obvious code:

```powershell
New-Item -ItemType File -Path '.\report[1].txt' -Force | Out-Null
Test-Path '.\report[1].txt'                     # False: [1] was treated as "the character 1"
Test-Path -LiteralPath '.\report[1].txt'        # True
```

Use `-LiteralPath` whenever the path comes from data (a file listing, user input, an API), and use `-Path` only when you want wildcard matching. The lab solution uses `-LiteralPath` throughout.

### 4.7 Aliases and case sensitivity when a script moves between systems

You saw in L01 that Windows PowerShell 5.1 defines `ls`, `dir`, `cat`, `curl`, `wget` and others as aliases. Two problems follow. First, an alias hides the real command: `curl` in 5.1 is `Invoke-WebRequest`, not the `curl` program. Second, the aliases differ by platform and version: in PowerShell 7 on Linux and macOS, `ls`, `cat`, `cp`, `mv` and `rm` are not aliases, so the operating system's own programs run, with different parameters and **text output instead of objects**. A script that says `ls -Recurse` works on Windows and fails on Linux. **In scripts, always write the full name** (`Get-ChildItem`, `Get-Content`, `Invoke-WebRequest`). Aliases are for typing at the keyboard. PSScriptAnalyzer flags aliases in scripts (L13).

**Case sensitivity** depends on the file system and the operator, not on PowerShell:

- Windows file systems are case-insensitive but case-preserving: `Test-Path .\LOGS` returned `True` for a folder named `logs` on the authoring machine.
- Linux file systems (ext4 and most others) are case-sensitive: `./LOGS` and `./logs` are different folders, so `Test-Path ./LOGS` is `False` (expected on Linux, not run on the authoring machine).
- PowerShell's own comparison operators (`-eq`, `-like`, `-match`) are case-insensitive on every platform; the `c` versions (`-ceq`, `-clike`, `-cmatch`) are case-sensitive. `'Logs' -eq 'logs'` is always `True`.

A script developed on Windows can therefore work with `logs\App.json` and `LOGS\app.json` interchangeably and then fail on Linux. Use the exact case of real names, and test on both platforms if the script will run on both.

### 4.8 Changing things safely: -WhatIf, -Confirm and verify-then-delete

Cmdlets that change state implement two safety switches (the feature is called ShouldProcess):

- **`-WhatIf`** reports what the command would do and does nothing.
- **`-Confirm`** asks before each action.

```powershell
Get-ChildItem .\logs -Filter *.json -File | Where-Object LastWriteTime -lt (Get-Date).AddDays(-7) | Select-Object -First 2 | Remove-Item -WhatIf
```

```text
What if: Performing the operation "Remove File" on target "C:\Users\you\AppData\Local\Temp\c07-lab03\logs\inventory-api-2026-11-04.json".
What if: Performing the operation "Remove File" on target "C:\Users\you\AppData\Local\Temp\c07-lab03\logs\inventory-api-2026-11-05.json".
```

Two preference variables control the defaults. `$WhatIfPreference` is `False` by default; set it to `$true` in a session and every ShouldProcess command becomes a dry run (recorded: `False`). `$ConfirmPreference` is `High` by default (recorded), which means commands whose impact is High (such as formatting a disk) ask automatically while `Remove-Item` on a file (impact Medium) does not. `Remove-Item` on a **non-empty folder** without `-Recurse` asks anyway.

A dry run is only trustworthy if it is the same code path as the real run. The rotation script in the lab accepts a `-WhatIf` switch and passes it to every command that changes things; the check proves a dry run on a fresh copy of the fixture changes nothing.

The second safety habit is **verify, then delete**. Deleting after compressing is only safe if you have checked that the archive really contains what you think. The lab's script opens each zip with `System.IO.Compression.ZipFile`, confirms every file name is present with the same length, and deletes the originals only then. A failed verification stops the script and keeps the originals.

`Compress-Archive` creates a zip from files or folders and `Expand-Archive` unpacks it. Know its limits in Windows PowerShell 5.1: it will not overwrite an existing archive unless you use `-Update` or `-Force`, and it has documented limitations with very large files (about 2 GB) and with the path separators it stores for files inside folders; for big or cross-platform archives use the .NET `ZipFile` class or a dedicated tool. These limitations were not reproduced on the authoring machine. One behaviour that was: `Compress-Archive -WhatIf` still requires the destination **folder** to exist, and fails with `The path '...archive' either does not exist or is not a valid file system path` if it does not. A dry run script must therefore test the folder and print its own message in that case. This is an example of a safety feature behaving differently from your expectation, which you only learn by running it.

## 5. Architecture and working principles

### 5.1 How an item cmdlet reaches the data

When you run `Get-ChildItem HKLM:\SOFTWARE`, `Get-ChildItem` does not know what a registry is. It parses the path, sees the drive `HKLM:`, finds the provider that owns that drive and asks it to list the children. The provider returns objects (`RegistryKey` objects here, `FileInfo` for the file system, `X509Certificate2` for certificates), and from then on you are in the ordinary object pipeline of L02. That design explains three things you have seen:

- The **same cmdlets** work everywhere, because they ask the provider.
- The **objects differ** by provider, so `Get-Member` is your guide in each. Files have `Length`; certificates have `NotAfter`.
- **Some parameters exist only for some providers.** `-Filter` is implemented by the file system provider, which is why it is fast there; `-Recurse` works on any container.

The path language has two layers. Wildcards in `-Path` are expanded by the provider; `-LiteralPath` turns that off. A trailing `\*` means "the children of". Relative paths are relative to the provider's **current location**, which is per drive: `Set-Location HKCU:\Software` changes where relative registry paths start without moving your `C:` location.

### 5.2 A checklist for any script that deletes

Before writing a `Remove-Item` into a script, make sure each of these is true. Each item answers a way that deletion scripts have gone wrong.

1. **The target is built from a non-empty value.** If `$dir` is `$null` or empty, `"$dir\*"` becomes `\*`, which PowerShell resolves to the root of the current drive. This is the real behaviour; here it is with `-WhatIf` (nothing was removed), run from a temp folder:

   ```powershell
   $dir = $null
   "Target text: [$dir\*]"
   Remove-Item "$dir\*" -Recurse -WhatIf
   ```

   ```text
   Target text: [\*]
   What if: Performing the operation "Remove Directory" on target "C:\PerfLogs".
   What if: Performing the operation "Remove Directory" on target "C:\Program Files".
   ...
   ```

   The command is aimed at the top-level folders of the drive. Guard against it: `if ([string]::IsNullOrWhiteSpace($dir) -or -not (Test-Path -LiteralPath $dir)) { throw 'refusing to delete: $dir is empty or missing' }`.
2. **The selection is narrow.** Filter by extension, by age and by folder, and print the list before acting.
3. **You tried `-WhatIf` and read the output.**
4. **Something exists as a backup or archive, and you checked it** (verify, then delete).
5. **The script is idempotent:** running it twice is harmless (nothing left to do, no error).
6. **Failures stop the script:** set `$ErrorActionPreference = 'Stop'` so that a failed archive does not lead on to the delete step (L08 explains why this is not automatic).

### 5.3 The log rotation algorithm

The lab script follows this plan, which you can reuse for any "find, store, verify, remove" job:

1. Compute the **cutoff**: now minus seven days. Compare with `LastWriteTime`, the time the file was last changed.
2. **List** matching files: `Get-ChildItem -Filter *.json -File` in the log folder, `Where-Object LastWriteTime -lt $cutoff`. Do not recurse unless you mean to.
3. If the list is empty, say so and stop: the run was successful and had nothing to do.
4. **Group** by the date of `LastWriteTime` so each archive holds one day: `Group-Object { $_.LastWriteTime.ToString('yyyy-MM-dd') }`.
5. For each group: **compress** into `brewbase-logs-<date>.zip`; **open** the zip and compare the names and sizes of its entries with the originals; if they match, **delete** the originals; if not, write an error and keep them.
6. Write a **report** with the numbers (files archived, archives, bytes before, bytes after, bytes saved) so that a human or a monitoring job can see what happened.

Every step uses something from this lesson or the last: `Get-ChildItem`, `Where-Object`, `Group-Object`, `Measure-Object`, `Compress-Archive`, `Remove-Item` with `-LiteralPath` and `-WhatIf`, and `ConvertTo-Json` for the report.

## 6. Real-world engineering examples

These are illustrative scenarios, not reports about real companies.

**Example 1: a log rotation that ate the logs.** A team wrote `Compress-Archive` followed by `Remove-Item` on the same list. On the night the archive volume was full, `Compress-Archive` failed with an error that did not stop the script, so the next line deleted the originals. The fix was exactly the lab's pattern: stop on error, verify the archive and delete only after success.

**Example 2: the wildcard in the file name.** An export tool created files named like `orders[2026-11].json`. A cleanup script used `Remove-Item -Path $file` on each one and printed "cannot find path" for every file, because `[ ]` was read as a wildcard set. Switching to `-LiteralPath` fixed it at once.

**Example 3: the BOM.** A script on a Windows jump host wrote a JSON configuration with `Set-Content -Encoding UTF8` and an Ubuntu service refused to start with a parse error at "character 1". The file began with the three-byte BOM (`EF BB BF`). After the team moved the script to PowerShell 7 (BOM-less UTF-8 by default) the file parsed.

**Example 4: the certificate sweep.** A weekly task runs `Get-ChildItem Cert:\LocalMachine\My | Where-Object NotAfter -lt (Get-Date).AddDays(30)` and emails the subject and expiry date of anything about to expire. The same `Where-Object` skill from L02, applied to a different provider.

## 7. Technical demonstration

The task: preview and run a rotation of Brewbase logs older than seven days, from the command line, before you automate it in the lab. Use the lab's fixture (run `setup.ps1` of LAB03, which creates `c07-lab03` in your temp folder), then work from that folder.

First, **look**. How much would the rotation touch? This is read-only:

```powershell
$cut = (Get-Date).AddDays(-7)
Get-ChildItem .\logs -File | Where-Object LastWriteTime -lt $cut | Measure-Object Length -Sum | Select-Object Count, Sum
```

```text
Count    Sum
-----    ---
   11 229047
```

Eleven files, because the selection above is too wide: it includes `README.txt` (30 days old, not a log). Narrow it to the JSON logs and count again:

```powershell
Get-ChildItem .\logs -Filter *.json -File | Where-Object LastWriteTime -lt $cut | Measure-Object | Select-Object -ExpandProperty Count
```

That returns `10`: five days of data (days 8 to 12), two services per day. The earlier selection would have archived and deleted the README. Your previews should be the same pipeline as your action, otherwise they prove nothing.

Next, **dry-run a deletion**:

```powershell
Get-ChildItem .\logs -Filter *.json -File | Where-Object LastWriteTime -lt $cut | Select-Object -First 2 | Remove-Item -WhatIf
```

The output is the two `What if: Performing the operation "Remove File" on target ...` lines shown in section 4.8, and both files still exist.

Then **run the reference rotation** the lab provides. The dry run prints one line per planned action; the real run ends with a summary. Paths are shortened here:

```text
--- dry run (-WhatIf)
What if: Performing the operation "Create Directory" on target "Destination: ...\c07-lab03\archive".
What if: would create ...\archive\brewbase-logs-2026-11-04.zip with 2 files
What if: Performing the operation "Remove File" on target "...\logs\inventory-api-2026-11-04.json".
What if: Performing the operation "Remove File" on target "...\logs\orders-api-2026-11-04.json".
(the same three lines for each of the dates up to 2026-11-08)
--- real run
Archived 10 files into 5 archives; saved 216770 bytes.
```

The first dry-run line comes from `New-Item -WhatIf` and the second is the script's own message, because `Compress-Archive -WhatIf` cannot run until the archive folder exists (section 4.8). The report written by the real run is `archive
eport.json`. On the authoring machine it contained:

```text
{
    "FilesArchived":  10,
    "ArchiveCount":  5,
    "BytesOriginal":  229000,
    "BytesArchived":  12230,
    "BytesSaved":  216770,
    "Cutoff":  "2026-11-09T18:34:39"
}
```

Check it: `BytesSaved` is 229000 minus 12230, which is 216770. The original size, 229000 bytes, equals the earlier 229047 for eleven items minus the 47-byte `README.txt`, so the report counted exactly the ten JSON logs. Your `BytesArchived` can differ by a few bytes because it depends on the compressor, but the subtraction must hold, and the lab's checker verifies it from the zip files themselves. The report file was written with `-Encoding UTF8`, which in Windows PowerShell 5.1 adds a byte-order mark; that is acceptable for a file only PowerShell reads, and a reason to prefer PowerShell 7 or a BOM-less write for files other tools consume (section 4.5). A second run printed `Nothing to rotate.`, so the script is idempotent, and the folder held the 14 recent logs plus `README.txt`.

## 8. Hands-on lab

**C07-LAB03: Rotate and archive Brewbase logs** (tier: local, free, about 60 to 90 minutes). Full instructions: `labs/LAB03_Rotate_And_Archive_Brewbase_Logs/README.md`.

Summary: `setup.ps1` creates a log folder with 24 JSON files from the last 12 days plus an unrelated old `README.txt`, and a starter `rotate.ps1` with five TODO steps. You complete the script: find the files older than seven days, archive them into dated zips, verify each zip, delete the originals only after verification, write `report.json`, and support `-WhatIf`. `check.ps1` inspects the result, re-runs your script on the finished folder (must be harmless) and runs it with `-WhatIf` on a fresh copy of the fixture (must change nothing).

Quick start (any PowerShell):

```powershell
cd labs\LAB03_Rotate_And_Archive_Brewbase_Logs
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\setup.ps1
# complete rotate.ps1 in the temp folder, dry run, real run (README steps 3 to 5)
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\check.ps1
```

Automation level: **partial**. The scripts are PowerShell, not Bash. They ran on Windows PowerShell 5.1: the unsolved start state fails 8 checks and the reference solution passes all 15. They have not been run on PowerShell 7 or Linux.

## 9. Common mistakes and troubleshooting

| Symptom | Cause | Fix |
|---|---|---|
| `Get-ChildItem -Include *.json` returns nothing | `-Include` only works with `-Recurse` or a wildcard in the path | Use `-Filter *.json`, or add `-Recurse`, or use `.\logs\*` |
| `Cannot find path` for a file that exists, with `[ ]` in its name | `[ ]` read as a wildcard in `-Path` | Use `-LiteralPath` for paths that come from data |
| Accented characters show as `Ã©` or `?` | The file was written and read with different encodings | Choose one encoding explicitly; use `-Encoding UTF8` on both sides; in 5.1 know that UTF8 adds a BOM |
| JSON or shell file fails to parse at "character 1" on Linux | A BOM (`EF BB BF`) at the start from `-Encoding UTF8` in Windows PowerShell 5.1 | Write BOM-less with `[IO.File]::WriteAllText`, or use PowerShell 7 |
| `Unable to find type [IO.Compression.ZipFile]` | Assembly not loaded in Windows PowerShell 5.1 | `Add-Type -AssemblyName System.IO.Compression.FileSystem` |
| `Compress-Archive` stops with "archive already exists" | It will not overwrite | `-Update` to add to it, `-Force` to replace, or build a unique name |
| `Compress-Archive -WhatIf` fails: "path ... either does not exist" | The destination folder is missing (Windows PowerShell 5.1) | Create it (outside of `-WhatIf`), or test it and print a message |
| Script works on Windows and fails on Linux with "parameter cannot be found" for `ls` or `cat` | On Linux `ls` and `cat` are real programs, not aliases | Use `Get-ChildItem` and `Get-Content` |
| `Test-Path ./LOGS` is `False` on Linux for a folder called `logs` | Linux file names are case-sensitive | Use the exact case |
| `Remove-Item "$dir\*"` aimed at the drive root | `$dir` was empty | Guard with `IsNullOrWhiteSpace` and `Test-Path` before deleting; always preview with `-WhatIf` |
| `-WhatIf` run still changed something | The script did not pass `-WhatIf` on to every state-changing command | Pass `-WhatIf:$WhatIf` consistently, or branch before acting |
| Registry value looks wrong (`ProductName` shows Windows 10 on Windows 11) | The value is stale, not an error in your code | Use a reliable fact (build number) and treat provider data critically |

**Debugging the lab check.** `FAIL no .json log older than 7 days remains N old files left` means the delete step did not run or the verification failed; print the verification result per archive. `FAIL -WhatIf keeps all 24 logs ... zips 3` means the dry run created archives: check that `Compress-Archive` is not reached in `-WhatIf` mode. The check prints the dry-run lines of its throw-away copy; they are expected output, not a problem.

## 10. Best practices

- **Preview first:** run every destructive script with `-WhatIf`, read the output, then run for real.
- **Verify before delete:** never remove an original until the copy has been checked by name and size (or hash).
- **Guard variables** that build delete paths, and keep the selection narrow (folder, extension, age).
- **Stop on errors** in scripts that change things (`$ErrorActionPreference = 'Stop'`).
- **Use `-LiteralPath`** for paths that come from data, `-Path` only for wildcards you wrote.
- **Build paths with `Join-Path`;** never concatenate separators.
- **State the encoding** whenever a file is shared; test with a non-ASCII character.
- **Use full cmdlet names in scripts;** keep aliases for the keyboard.
- **Match the case of real names** so scripts work on case-sensitive Linux file systems.
- **Make scripts idempotent** and write a short report of what they did.

## 11. Knowledge check

Answers are in `exercises/L03_answers.md`.

1. **(Multiple choice)** Which drive exists only on Windows?
   a) `Env:`  b) `HKLM:`  c) `Variable:`  d) `Function:`

2. **(Multiple choice)** `Get-ChildItem .\logs -Include *.json` (no `-Recurse`, no wildcard in the path) in Windows PowerShell 5.1 returns:
   a) all JSON files  b) nothing  c) only the first JSON file  d) an error

3. **(Conceptual)** A script on a Windows 5.1 jump host writes `config.json` with `Set-Content -Encoding UTF8`, and a Linux service reports a parse error at the first character. What happened, and what are two ways to prevent it?

4. **(Predict the output)** A file named `a[1].txt` exists. What do these print, and why?
   ```powershell
   Test-Path '.\a[1].txt'
   Test-Path -LiteralPath '.\a[1].txt'
   ```

5. **(Scenario)** A cleanup script runs `Remove-Item "$LogDir\*" -Recurse -Force`, with `$LogDir` read from a configuration file. The config key was renamed, so `$LogDir` is `$null`. What does the command target? Write the guard you would add and the first run you would do.

6. **(Calculation)** A rotation archived 10 files totalling 229000 bytes into zips totalling 12230 bytes. Compute the bytes saved and the percentage saved (one decimal). Which of the values is the checker able to recompute from the archives alone?

7. **(Practical)** On Windows, write a pipeline that lists the subject and expiry date of every certificate in the current user's personal store that expires within 30 days, soonest first.

8. **(Conceptual)** Give three reasons why a script should use `Get-ChildItem` instead of `ls`.

9. **(Practical)** Write the preview you would run before deleting every `*.tmp` file older than three days under `$work`, without recursion, and the guard that must come first.

## 12. Practical assignment

**Scenario.** The Brewbase platform team asks you to deliver a log rotation script they can run nightly on the Windows jump host and on the Linux build agents. It must never delete a log that is not safely archived. Complete **C07-LAB03** and add a short design note.

**Requirements.**

1. `rotate.ps1` accepts `-LogPath`, `-ArchivePath`, `-OlderThanDays` (default 7) and `-WhatIf`.
2. It archives `*.json` files older than the cutoff into `brewbase-logs-<yyyy-MM-dd>.zip`, one archive per date, and leaves other files (such as `README.txt`) alone.
3. It deletes an original only after its archive has been opened and the file name and length verified.
4. `-WhatIf` changes nothing, and the dry run output shows every planned action.
5. A second run is harmless and prints `Nothing to rotate.`
6. `report.json` lists FilesArchived, ArchiveCount, BytesOriginal, BytesArchived, BytesSaved and Cutoff, and the numbers are consistent.
7. All paths use `Join-Path` and `-LiteralPath`; no aliases are used.
8. `check.ps1` prints PASS for every check.
9. A short note (`design.md`, 100 to 200 words) states what the script does when verification fails, what happens when `-LogPath` is empty, and which encoding `report.json` uses and why that is acceptable.

Acceptance: all checks pass, and the note explains the failure behaviour in a way a teammate could rely on. Hints: `exercises/L03_hints.md`. Reference solution: `exercises/L03_solution.md`.

## 13. Lesson summary

- A **provider** exposes a data store as a tree; a **PSDrive** is a named entry point (`C:`, `HKLM:`, `Env:`, `Cert:`, `Variable:`). The same item cmdlets (`Get-ChildItem`, `Get-Item`, `Set-ItemProperty`, `Remove-Item`, `Test-Path`) work on all of them. Registry drives exist only on Windows.
- Use `-Filter` for one name pattern (fast), `-Include` only with `-Recurse`, `-Force` for hidden items, `-File`/`-Directory` to restrict the type.
- `Get-Content` returns lines (or one string with `-Raw`); `-Tail` and `-Wait` follow a log; `Select-String` searches contents with regular expressions.
- Encodings differ: Windows PowerShell 5.1 writes ANSI (`Set-Content`), UTF-16 (`Out-File`, `>`) and UTF-8 with BOM (`-Encoding UTF8`); PowerShell 7 writes BOM-less UTF-8 by default. State the encoding and test a non-ASCII character.
- Build paths with `Join-Path`, use `-LiteralPath` for data-derived paths, write full cmdlet names, and remember that Linux file names are case-sensitive.
- Preview with `-WhatIf`, verify an archive before deleting originals, guard variables in delete paths, stop on errors and make scripts idempotent.

**Next:** C07-L04 starts the language module: variables, types, operators, arrays, hashtables and `[pscustomobject]`, the building blocks you will use to model the server inventory.

## 14. Further learning

All optional.

- **PowerShell documentation** (Microsoft Learn): the reference for the item cmdlets, `about_Providers`, `about_Wildcards` and `about_Character_Encoding`. https://learn.microsoft.com/en-us/powershell/
- **PowerShell 101** (Microsoft, Mike F. Robbins): a free online book with chapters on files, providers and working with data. https://learn.microsoft.com/en-us/powershell/scripting/learn/ps101/00-introduction
- **Under The Wire** (community): free wargames in which many levels are about finding files and reading content with the commands from this lesson. https://underthewire.tech/ (service availability can vary).
