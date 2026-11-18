# C07-L02 Ten operational questions, ten pipelines: reference solution and marking notes

`labs/LAB02_Ten_Operational_Questions_Ten_Pipelines/solution.ps1` writes this solution to the working folder as `answers.ps1`. It was run on Windows PowerShell 5.1: with it, `check.ps1` printed PASS for all 12 checks; with the untouched starter file, 11 checks failed (the one that passed was "no Format-* or Write-Host", which an empty file satisfies).

## Values the fixture must produce

| Question | Expected answer |
|---|---|
| Q1 | `access-2026-11-01.log` (65536), `access-2026-11-02.log` (40960), `worker-2026-11-02.log` (30720) |
| Q2 | `orders-api` 3, `inventory-api` 2, `worker` 2, `web` 2 |
| Q3 | 165.5 (169472 bytes / 1024); `readme.txt` is not a log |
| Q4 | `Caramel Syrup`, `Cream 1L`, `Decaf Beans 1kg`, `Lid 12oz`, `Oat Milk 1L` (Qty 4, 5, 6, 9, 8) |
| Q5 | `Beans` (1104.75; Syrups 180.80; Dairy 91.70; Supplies 56.05) |
| Q6 | Beans 17.25, Dairy 2.47, Supplies 0.06, Syrups 6.93 |
| Q7 | `inventory-api`, `orders-api`, `web`, `worker` |
| Q8 to Q10 | Live values; the checker accepts the top 3 processes, a 10 percent tolerance and the exact three longest environment values |

## Reference pipelines (excerpt)

```powershell
# Q1
Get-ChildItem -Path (Join-Path $Data 'logs') -Recurse -File -Filter *.log |
    Sort-Object -Property Length -Descending | Select-Object -First 3

# Q4: numbers must be cast, because Import-Csv returns text
Import-Csv -Path (Join-Path $Data 'inventory.csv') | Where-Object { [int]$_.Qty -lt 10 } |
    Sort-Object -Property Name | Select-Object -ExpandProperty Name

# Q5: calculated property, group, measure, sort, first
Import-Csv -Path (Join-Path $Data 'inventory.csv') |
    Select-Object Category, @{ Name = 'Value'; Expression = { [int]$_.Qty * [double]$_.UnitPrice } } |
    Group-Object -Property Category |
    Select-Object Name, @{ Name = 'Total'; Expression = { ($_.Group | Measure-Object -Property Value -Sum).Sum } } |
    Sort-Object -Property Total -Descending | Select-Object -First 1 -ExpandProperty Name
```

The other functions are in `solution.ps1`. Other correct forms exist (for example `Group-Object -AsHashTable` for Q2); accept any answer that returns the right type and passes the check.

## Model `notes.md` (excerpt)

> The three biggest log files are `access-2026-11-01.log` (64 KB), `access-2026-11-02.log` (40 KB) and `worker-2026-11-02.log` (30 KB), found with `Get-ChildItem ... | Sort-Object Length -Descending | Select-Object -First 3`. Trustworthy because the sizes are `Length` properties (numbers), and the three largest add up to less than the 165.5 KB total from `Measure-Object`.
> The service with the most files is `orders-api` (3 files). Reorder: Caramel Syrup (4), Cream 1L (5), Decaf Beans 1kg (6), Oat Milk 1L (8) and Lid 12oz (9), the items with fewer than 10 in stock. Quantities were cast with `[int]` first, because as text they sort wrongly.
> I used the full name `Get-ChildItem` where `ls` would also work, because aliases differ on Linux and between machines.

## Marking notes

| Requirement | Evidence | Typical shortfall |
|---|---|---|
| 1. All 12 checks pass | `check.ps1` output | Q4 to Q6 fail because of text comparison |
| 2. Q1 to Q7 are object pipelines | No `-split`, no `Select-String` on lines | Parsing `Get-ChildItem` text output |
| 3. No `Format-*`, `Write-Host`, `Out-String` | Checked by `check.ps1` | Left in from debugging |
| 4. Numbers cast | `[int]`, `[double]` in Q4 to Q6 | Works by accident on one value and fails on another |
| 5. `notes.md` | Three answers with pipelines and a trust statement | Answers without evidence |
| 6. Alias note | One sentence with a reason | Reason is "style" rather than portability |

A submission that passes the checker through `Where-Object` on text lines, or by hard-coding the expected answers, fails requirement 2 even though the checker passes.
