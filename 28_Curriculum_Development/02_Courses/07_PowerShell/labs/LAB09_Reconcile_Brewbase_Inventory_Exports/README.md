# C07-LAB09 Reconcile Brewbase inventory exports

> Lesson: [C07-L09 Structured data and text](../../lessons/L09_Structured_Data_And_Text.md) · Tier: `local` · Cost: free · About 90 minutes · Status: draft

## Objective

Brewbase keeps stock in three places that disagree: the warehouse CSV export, a JSON dump from the orders-api and a supplier XML file. A fourth source, the orders-api log, records reservation failures as text. Write one script that combines the three structured files into comparable objects, lists every mismatch, parses the log with named captures and produces an HTML report.

## Environment and cost

Windows with Windows PowerShell 5.1 or PowerShell 7. No internet, accounts or paid services. Everything lives in `%TEMP%\c07-lab09` and is deleted by `cleanup.ps1`.

## Prerequisites

C07-L09 read, in particular sections 4.1 to 4.5 and the demonstration in section 7.

## Tools and versions

Windows PowerShell 5.1 or PowerShell 7. Authored and run on Windows PowerShell 5.1.26100; not run on PowerShell 7. The YAML part of the lesson is not used in this lab.

## What you will build

```text
%TEMP%\c07-lab09\
  data\stock.csv           sku, name, qty_on_hand, location (8 rows)
  data\api.json            items with available, reserved and nested supplier details
  data\supplier.xml        incoming deliveries per SKU
  data\reservations.log    INFO, WARN and ERROR lines from the orders-api
  Reconcile-Inventory.ps1  your script
  out\                     mismatches.csv, failures.csv, report.html (written by your script)
```

## Steps

1. **Set up.** From the lab folder:

   ```powershell
   powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\setup.ps1
   ```

2. **Look at the data** in `%TEMP%\c07-lab09\data`. Open each file and note its shape: flat rows, nested objects, attributes, free text.

3. **Write `%TEMP%\c07-lab09\Reconcile-Inventory.ps1`** with the parameters `-DataDir` and `-OutDir` (both mandatory). It must:
   - read the CSV and turn `qty_on_hand` into an integer;
   - read the JSON; the orders-api quantity of a SKU is `available` plus `reserved`;
   - read the XML with `Select-Xml` and keep `incoming` per SKU;
   - compare CSV and API by SKU and emit one object per problem with the columns `Sku`, `Kind` (`QtyMismatch`, `OnlyInCsv` or `OnlyInApi`), `CsvQty` and `ApiQty` (you may add `Diff` and `Incoming`); SKUs that agree are not listed;
   - match only the `WARN ... reservation failed` lines of the log with named captures and emit `Time`, `Order`, `Sku`, `Requested`, `Available` and `Reason` as typed fields;
   - write `mismatches.csv` and `failures.csv` (no `#TYPE` line) and `report.html` with a summary sentence such as "4 mismatches, 4 reservation failures", a table of mismatches, a table of failures and a "Failures by SKU" table (use `Group-Object`).

4. **Run it and read the output:**

   ```powershell
   cd $env:TEMP\c07-lab09
   .\Reconcile-Inventory.ps1 -DataDir .\data -OutDir .\out
   Import-Csv .\out\mismatches.csv | Format-Table
   Start-Process .\out\report.html
   ```

5. **Check my work:**

   ```powershell
   powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\check.ps1
   ```

   Expected: `All checks passed.` If you are stuck, `solution.ps1` installs the reference script; compare it with yours.

## Validation

`check.ps1` runs your script in the lab folder and prints one `PASS` or `FAIL` line for each of these: the script exists and runs; `mismatches.csv` has exactly four rows with the right columns; `BEAN-COL-1KG` is 25 versus 23; `BEAN-KEN-500G` is 12 versus 16; `GRND-ESP-250` is only in the CSV; `TEA-EARL-100` is only in the API; agreeing SKUs are absent; `failures.csv` has four rows with parsed numbers and reasons and no INFO or ERROR lines; `report.html` is a table containing every mismatched SKU, the counts and a failures-by-SKU section. It exits 1 if any check fails. It fails before you write the script and passes after `solution.ps1`.

## Troubleshooting

| Symptom | Cause | Fix |
|---|---|---|
| `BEAN-KEN-500G` shows 12 versus 12 | You used only `available` from the API | Add `reserved` |
| Every row is a mismatch, quantities look equal | You compared strings with integers | Cast `qty_on_hand` to `[int]` |
| `failures.csv` has a `#TYPE` first line | Windows PowerShell 5.1 default | Add `-NoTypeInformation` |
| Failures count is 6 or 7 | The pattern matches INFO or ERROR lines | Anchor on `WARN\s+reservation failed` |
| `Select-Xml` returns nothing | Wrong XPath | `//item` selects every item at any depth |
| Supplier name is blank | `ConvertFrom-Json` result is nested | Use `$_.details.supplier.name` |

## Cleanup

```powershell
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\cleanup.ps1
```

## Stretch goals

- Add the `Incoming` quantity to the HTML table and highlight rows where incoming stock will close the gap.
- Export the combined object set to JSON with enough `-Depth` and prove nothing was truncated.
- Write the log parser as a function that accepts pipeline input.
