# C07-L09 Structured data and text: assignment hints

These hints cover the practical assignment (`Compare-Config.ps1`) and, at the end, the lab. Open one at a time, only after a real attempt.

<details>
<summary>Hint 1: reading the files</summary>

Wrap the read in a function: `Get-Content -LiteralPath $Path -Raw -ErrorAction Stop | ConvertFrom-Json` inside `try`, and in the `catch` `throw "Cannot read JSON from ${Path}: ..."`. Use `${Path}` with braces; a plain `"$Path:"` is parsed as a scope-qualified variable and fails. With `$ErrorActionPreference = 'Stop'` a missing file also lands in the `catch`.
</details>

<details>
<summary>Hint 2: flattening</summary>

Write a recursive function that loops over `$InputObject.PSObject.Properties`. If a property's value `-is [System.Management.Automation.PSCustomObject]`, call the function again with a longer prefix (`"$Prefix.$($p.Name)"`). Otherwise emit `[pscustomobject]@{ Path = ...; Value = ($p.Value -join ',') }`. The `-join` makes array values comparable.
</details>

<details>
<summary>Hint 3: comparing</summary>

Put each flat list into a hashtable keyed by path. Then loop over `(@($ref.Keys) + @($dif.Keys) | Sort-Object -Unique)`. For each key: only in the difference file is `Added`, only in the reference is `Removed`, in both with different values is `Changed`. `ContainsKey($k)` tells you which side has it. Store `$null` for "no difference" and emit nothing for it.
</details>

<details>
<summary>Hint 4: masking without losing changes</summary>

Compare the real values first, and mask only when building the output row: `$secret = $k -match '(?i)password|token|secret|key'`, then show `'***'` instead of the value when `$secret` is true and the value exists. If you mask while flattening, two different passwords both become `***` and the change disappears.
</details>

<details>
<summary>Hint 5: outputs and the exit code</summary>

Collect the rows with `$rows = @(foreach ... )`, then `Export-Csv -NoTypeInformation`. For HTML, `$rows | ConvertTo-Html -Fragment` for the table, and put a summary sentence built from `Group-Object Kind` in front of it. Finish with `if ($rows.Count -gt 0) { exit 1 }`. Test the exit code by running the script in a child process (`powershell -NoProfile -File .\Compare-Config.ps1 ...`) and reading `$LASTEXITCODE`.
</details>

<details>
<summary>Hint 6: how to check you did not leak a secret</summary>

After a run, `Select-String -Path out\* -Pattern 's3cret'` must find nothing. Also open `diff.html` and read it: the passwords should show as `***` in both columns.
</details>

## Lab hints (C07-LAB09)

<details>
<summary>Lab hint 1: combining the three structured files</summary>

Normalise first. For the CSV: `Import-Csv | ForEach-Object { [pscustomobject]@{ Sku = $_.sku; Qty = [int]$_.qty_on_hand } }`. For the JSON: `(Get-Content -Raw | ConvertFrom-Json).items` and `Qty = [int]$_.available + [int]$_.reserved`. Index both by SKU in hashtables and loop over the union of keys.
</details>

<details>
<summary>Lab hint 2: the log pattern</summary>

Anchor on the level and the message: `WARN\s+reservation failed order=(?<order>\S+) sku=(?<sku>\S+) requested=(?<req>\d+) available=(?<avail>\d+) reason=(?<reason>\S+)`. Loop over the lines with `ForEach-Object` and `if ($_ -match $pattern)`, and build one object from `$Matches`. Expect 4 failures.
</details>

<details>
<summary>Lab hint 3: the report</summary>

Make three fragments with `ConvertTo-Html -Fragment -PreContent '<h2>...</h2>'`, join them into one body, and wrap with `ConvertTo-Html -Head ... -Body ...`. `Group-Object Sku` gives the failures by SKU. The summary sentence must contain `4 mismatches` and `4 reservation failures`, written from the real counts, not typed in.
</details>
