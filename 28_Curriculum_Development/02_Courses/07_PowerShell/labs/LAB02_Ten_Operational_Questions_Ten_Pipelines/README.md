# C07-LAB02 Ten operational questions, ten pipelines

> Lesson: [C07-L02 Discovery and the object pipeline](../../lessons/L02_Discovery_And_The_Object_Pipeline.md) · Tier: `local` · Cost: free · About 60 to 90 minutes · Status: draft

## Objective

Answer ten operational questions with object pipelines: seven about a fixed Brewbase fixture (log folders and a stock CSV) and three about your own machine. A checker computes each answer independently and compares.

## Environment and cost

Windows PowerShell 5.1 or PowerShell 7 on Windows or Linux. No network, no accounts, no cost. The fixture is created in your temp folder and removed by the cleanup script.

## Prerequisites

[C07-L01](../../lessons/L01_Two_PowerShells_And_A_Cross_Platform_Setup.md) and [C07-L02](../../lessons/L02_Discovery_And_The_Object_Pipeline.md) read.

## Tools and versions

Any PowerShell 5.1 or 7. The scripts ran on Windows PowerShell 5.1 (build 5.1.26100.9711) during authoring. They have **not** been run on PowerShell 7 or on Linux; the question set avoids Windows-only commands so that it should work there.

## What you will build

```text
<temp>/c07-lab02/
  data/logs/<service>/*.log   fixture: 4 service folders, 9 .log files and one readme.txt
  data/inventory.csv          fixture: 12 stock items (Sku, Name, Category, Qty, UnitPrice)
  answers.ps1                 you edit: ten functions Get-Q1 ... Get-Q10, each a pipeline
```

## Steps

1. **Create the fixture and the starter file.**

   ```powershell
   powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\setup.ps1
   ```

   Expected output (your temp path differs):

   ```text
   Lab folder ready: C:\Users\you\AppData\Local\Temp\c07-lab02
   Edit C:\Users\you\AppData\Local\Temp\c07-lab02\answers.ps1, then run check.ps1
   ```

   On Linux: `pwsh -File ./setup.ps1`. Set `LAB_DIR` first to use another folder (its name must end in `c07-lab02`).

2. **Explore before you answer.** Open a shell in the data folder and look at the objects:

   ```powershell
   Set-Location (Join-Path $env:TEMP 'c07-lab02\data')
   Get-ChildItem logs -Recurse -File | Get-Member -MemberType Property | Select-Object -First 10
   Import-Csv inventory.csv | Get-Member
   ```

   Why: you need to know the property names and types (`Length` is a number; every CSV value is text) before you write a pipeline.

3. **Answer the questions in `answers.ps1`.** Each function receives `-Data` (the data folder) and must **return** the answer, not print it. The comment above each function states the question and the expected return type. Replace `return $null` with a pipeline.

4. **Check your work** after each one or two answers; failures show `got` and `want`.

   ```powershell
   powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\check.ps1
   ```

5. **Write `notes.md`** next to `answers.ps1` (see the lesson's practical assignment): the three biggest files, the service with the most files and the items to reorder, each with the pipeline you used.

## Validation

`check.ps1` prints `PASS`/`FAIL` lines and exits 1 if anything fails (12 checks):

- Q1 to Q7 compare your answers with values the checker recomputes from the fixture with plain loops.
- Q8 to Q10 compare with live values measured by the checker. A little drift is accepted: the process using the most memory may be any of the top three, the number of distinct process names may differ by 10 percent, and the three longest environment values must match exactly.
- The file must contain at least 10 pipeline bars and no `Format-Table`, `Format-List`, `Write-Host` or `Out-String`.

`solution.ps1` writes a complete reference `answers.ps1`. Use it after your own attempt.

## Troubleshooting

| Symptom | Cause | Fix |
|---|---|---|
| `FAIL Q1 ... got []` | The function returned nothing or the objects had no `Name` | Run `Get-Q1 -Data "$env:TEMP\c07-lab02\data"` by hand and pipe to `Get-Member` |
| `FAIL Q4 ... got [Cream 1L, ...]` has extra or missing items | Numbers compared as text | Cast: `[int]$_.Qty` |
| `FAIL Q2 ... got [<null>]` | The function printed instead of returned a hashtable, or built it but did not output it | End the function with the hashtable variable on its own line |
| `FAIL Q6` differs in the last digit | Rounding applied at the wrong step | Average first, then `[math]::Round($avg, 2)` |
| `FAIL Q8 ... want one of [...]` | You sorted by `WorkingSet` text or took the wrong property | Sort by `WorkingSet64` (a number), take the first, expand `Name` |
| `FAIL answers.ps1 has no Format-* or Write-Host` | A display command is left in the file | Remove it; return objects and let the caller decide how to show them |
| `running scripts is disabled on this system` | Execution policy (Windows) | Run with `-ExecutionPolicy Bypass`, as in the commands above |

## Cleanup

```powershell
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\cleanup.ps1
```

This deletes the working folder (fixture, answers, notes).

## Stretch goals

- Rewrite Q5 with a single `Group-Object` and `Measure-Object` per group and no helper variable.
- Add a question of your own about the fixture and extend `check.ps1` with a plain-loop expected value.
- Answer Q2 again with `Group-Object -AsHashTable -Property` and compare readability.
- On PowerShell 7, run `$PSVersionTable.PSVersion` before and after; do any of your pipelines behave differently?
