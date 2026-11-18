# C07-LAB04 Build a server inventory object model

> Lesson: [C07-L04 Variables, types and operators](../../lessons/L04_Variables_Types_And_Operators.md) · Tier: `local` · Cost: free · About 60 to 90 minutes · Status: draft

## Objective

Turn a messy text dump of Brewbase servers into typed `[pscustomobject]` records: validate the address, version, date and role of every line, report every problem you find, and return the valid servers sorted, with an ordered hashtable index by name.

## Environment and cost

Windows PowerShell 5.1 or PowerShell 7 on Windows or Linux. No network, no accounts, no cost.

## Prerequisites

[C07-L04](../../lessons/L04_Variables_Types_And_Operators.md) read (sections 4.1 to 4.7 explain every operator and type used here).

## Tools and versions

Any PowerShell 5.1 or 7. The scripts ran on Windows PowerShell 5.1 (build 5.1.26100.9711) during authoring: the empty starter fails, the reference solution passes all 18 checks. They have **not** been run on PowerShell 7 or Linux. The checker prints no culture-dependent text, but `Format-Table` shows dates in your system's format.

## What you will build

```text
<temp>/c07-lab04/
  servers.txt     given: 12 data lines, 1 blank line, 1 comment line, 1 line with no separators
  inventory.ps1   you complete it: defines Import-ServerInventory -Path
```

`Import-ServerInventory` returns one object with `Servers` (7 typed objects, sorted by commissioned date then name), `Invalid` (6 objects explaining each rejected line) and `Index` (an `[ordered]` dictionary name to server). The data rules are written at the top of the starter file.

## Steps

1. **Create the working folder.**

   ```powershell
   powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\setup.ps1
   ```

   Expected output (your temp path differs):

   ```text
   Lab folder ready: C:\Users\you\AppData\Local\Temp\c07-lab04
   Edit C:\Users\you\AppData\Local\Temp\c07-lab04\inventory.ps1, then run check.ps1
   ```

2. **Read `servers.txt`** and predict which lines are invalid and why. Try the casts by hand: `[ipaddress]'10.1'`, `[version]'7.x'`, `[datetime]'2026-02-30'`. One of them surprises you.

3. **Parse one good line** into a `[pscustomobject]` with typed properties and confirm each type with `.GetType().Name`.

4. **Complete `Import-ServerInventory`** with TryParse methods (`[ipaddress]::TryParse`, `[version]::TryParse`, `[datetime]::TryParseExact`) so that a bad value never throws, collecting **all** problems of a line before rejecting it.

5. **Try it:**

   ```powershell
   . "$env:TEMP\c07-lab04\inventory.ps1"
   $inv = Import-ServerInventory -Path "$env:TEMP\c07-lab04\servers.txt"
   $inv.Servers | Format-Table Name, Address, Version, @{ n = 'Commissioned'; e = { $_.Commissioned.ToString('yyyy-MM-dd') } }, Role
   $inv.Invalid | Format-Table LineNumber, Name, Reason -Wrap
   $inv.Index['db01'].Version.Major
   ```

   The last line should print `5`.

## Validation

```powershell
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\check.ps1
```

18 `PASS`/`FAIL` lines, exit code 1 on any failure: the shape of the result; 7 valid and 6 invalid; every server property has the right type; the exact sort order; `Index` is an `[ordered]` dictionary in that order; three servers are older than version 7.6; the rejected names; each rejected line mentions the right fields (`queue01` must report **both** version and commissioned); and two style rules (`[pscustomobject]`/`[ordered]` used, no `+=` growing an array). `solution.ps1` writes a reference `inventory.ps1`.

## Troubleshooting

| Symptom | Cause | Fix |
|---|---|---|
| `edge01` is accepted as `10.0.0.1` | `[ipaddress]` accepts the shorthand `10.1` | Require exactly four dotted parts (or a colon) before `TryParse` |
| `queue01` reports only one problem | You rejected the line at the first failure | Collect problems in a list, then decide |
| `Cannot convert value "2026-02-30" to type "System.DateTime"` | Cast throws on a bad date | Use `[datetime]::TryParseExact` |
| Servers come back in file order | Sorting missing, or only sorted by one key | `Sort-Object -Property Commissioned, Name` |
| `Index` is a plain hashtable | `@{}` instead of `[ordered]@{}` | Use `[ordered]@{}` |
| `Version` looks right but is a string | The property is assigned the text | Assign `[version]$v` |
| `FAIL source does not use +=` | `$list += ...` used | Use `[System.Collections.Generic.List[object]]::new()` and `.Add()` |

## Cleanup

```powershell
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\cleanup.ps1
```

## Stretch goals

- Add `-AsJson` to write the valid servers to a file with `ConvertTo-Json` and read them back with `ConvertFrom-Json`: which property types survive the round trip?
- Add an `Age` property (a `[timespan]`) from `Commissioned` to a given date.
- Add a `Tags` array property and a case-insensitive `-contains` check.
