# C07-L02 Ten operational questions, ten pipelines: assignment hints

Open one hint at a time, only after a real attempt.

<details>
<summary>Hint 1: always start by looking at one object</summary>

For any question, run the source command alone, take the first object and pipe it to `Get-Member`: `Get-ChildItem logs -Recurse -File | Select-Object -First 1 | Get-Member`. Write down the property names (`Length`, `Name`, `Directory`) and their types. Then build the pipeline one stage at a time.
</details>

<details>
<summary>Hint 2: Q1, Q3 and Q7 (files and folders)</summary>

`Get-ChildItem -Recurse -File -Filter *.log` lists only the log files and is faster than filtering afterwards. `Sort-Object -Property Length -Descending | Select-Object -First 3` gives the three largest. For the total use `Measure-Object -Property Length -Sum` and divide `.Sum` by `1KB`. For folder names use `-Directory` and `Select-Object -ExpandProperty Name`.
</details>

<details>
<summary>Hint 3: Q2 (a hashtable of counts)</summary>

`Group-Object` returns objects with `Name` and `Count`. You need the **service** name, which is the name of the file's parent folder: group by a script block, `Group-Object { $_.Directory.Name }`. Create `$h = @{}`, set `$h[$_.Name] = $_.Count` for each group, and put `$h` on a line by itself at the end so the function returns it.
</details>

<details>
<summary>Hint 4: Q4, Q5 and Q6 (the CSV)</summary>

Every CSV value is text. Cast `Qty` with `[int]` and `UnitPrice` with `[double]` inside the script block or calculated property. Q4: `Where-Object { [int]$_.Qty -lt 10 }`, then sort by `Name` and expand `Name`. Q5: add a calculated property for `Qty * UnitPrice`, group by `Category`, sum each group's values with `Measure-Object`, sort descending, take the first group's `Name`. Q6: per group, `Measure-Object -Average` over the cast prices, then `[math]::Round($avg, 2)`.
</details>

<details>
<summary>Hint 5: Q8 to Q10 (your machine)</summary>

Q8: `Get-Process | Sort-Object WorkingSet64 -Descending | Select-Object -First 1 -ExpandProperty Name`. Q9: `Select-Object -ExpandProperty Name -Unique`, then `Measure-Object` and read `.Count`. Q10: `Get-ChildItem Env:` returns name and value pairs; sort by a script block that returns the **length** of the value (`$_.Value.Length`), descending.
</details>

<details>
<summary>Hint 6: a check says got [<null>]</summary>

The function returned nothing to the caller. Common causes: the result was assigned to a variable and never output; the pipeline ended in `Format-Table`; the value was written with `Write-Host`. A function returns everything left in the output stream, so end it with the value (or the variable) on its own line.
</details>

<details>
<summary>Hint 7: the note (notes.md)</summary>

Quote each pipeline, show its output (copy it from your terminal), and explain in one line why you trust it: for example "the sum of the four service totals equals the Measure-Object total of the whole folder". The check does not read `notes.md`; a person reviewing your work will.
</details>
