# C07-L09 Structured data and text: reference solution and marking notes

Two parts: the practical assignment (`Compare-Config.ps1`) and the lab (`labs/LAB09_Reconcile_Brewbase_Inventory_Exports/files/Reconcile-Inventory.ps1`, installed by `solution.ps1`). Both were run in Windows PowerShell 5.1; neither was run in PowerShell 7.

## Assignment: `Compare-Config.ps1`

```powershell
[CmdletBinding()]
param(
    [Parameter(Mandatory)][string]$ReferencePath,
    [Parameter(Mandatory)][string]$DifferencePath,
    [Parameter(Mandatory)][string]$OutDir
)
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

function ConvertTo-FlatPath {
    param([Parameter(Mandatory)]$InputObject, [string]$Prefix = '')
    foreach ($p in $InputObject.PSObject.Properties) {
        $path = if ($Prefix) { "$Prefix.$($p.Name)" } else { $p.Name }
        if ($p.Value -is [System.Management.Automation.PSCustomObject]) {
            ConvertTo-FlatPath -InputObject $p.Value -Prefix $path
        }
        else {
            [pscustomobject]@{ Path = $path; Value = ($p.Value -join ',') }
        }
    }
}

function Read-JsonFile([string]$Path) {
    try { Get-Content -LiteralPath $Path -Raw -ErrorAction Stop | ConvertFrom-Json }
    catch { throw "Cannot read JSON from ${Path}: $($_.Exception.Message)" }
}

$ref = @{}; ConvertTo-FlatPath (Read-JsonFile $ReferencePath)  | ForEach-Object { $ref[$_.Path] = $_.Value }
$dif = @{}; ConvertTo-FlatPath (Read-JsonFile $DifferencePath) | ForEach-Object { $dif[$_.Path] = $_.Value }

$rows = foreach ($k in (@($ref.Keys) + @($dif.Keys) | Sort-Object -Unique)) {
    $inRef = $ref.ContainsKey($k); $inDif = $dif.ContainsKey($k)
    $kind = if (-not $inDif) { 'Removed' } elseif (-not $inRef) { 'Added' } elseif ($ref[$k] -ne $dif[$k]) { 'Changed' } else { $null }
    if ($kind) {
        # Compare real values, but never write secrets to the report.
        $secret = $k -match '(?i)password|token|secret|key'
        $show = { param($v) if ($secret -and $v) { '***' } else { $v } }
        [pscustomobject]@{
            Path       = $k
            Kind       = $kind
            Reference  = $(if ($inRef) { & $show $ref[$k] } else { '' })
            Difference = $(if ($inDif) { & $show $dif[$k] } else { '' })
        }
    }
}
$rows = @($rows)

New-Item -ItemType Directory -Path $OutDir -Force | Out-Null
$rows | Export-Csv -LiteralPath (Join-Path $OutDir 'diff.csv') -NoTypeInformation -Encoding UTF8
$counts = $rows | Group-Object Kind | ForEach-Object { "$($_.Count) $($_.Name.ToLower())" }
$summary = if ($rows.Count) { $counts -join ', ' } else { 'no differences' }
$frag = if ($rows.Count) { $rows | ConvertTo-Html -Fragment } else { '<p>The two files are equal.</p>' }
ConvertTo-Html -Title 'Config differences' -Body "<h1>Config differences</h1><p>$summary</p>$($frag -join "`n")" |
    Set-Content -LiteralPath (Join-Path $OutDir 'diff.html') -Encoding UTF8
Write-Output "Differences: $($rows.Count) ($summary)"
if ($rows.Count -gt 0) { exit 1 }
```

### Test data and results

`staging.json`:

```json
{"cache":{"ttl":60,"size":128},"db":{"host":"db1","port":5432,"password":"s3cret"},"debug":true}
```

`prod.json`:

```json
{"cache":{"ttl":300,"size":128},"db":{"host":"db2","port":5432,"password":"other"},"workers":4}
```

```powershell
powershell -NoProfile -File .\Compare-Config.ps1 -ReferencePath staging.json -DifferencePath prod.json -OutDir out
$LASTEXITCODE
Get-Content out\diff.csv
Select-String -Path out\* -Pattern 's3cret', 'other'
```

Output on Windows PowerShell 5.1:

```text
Differences: 5 (3 changed, 1 removed, 1 added)
1
"Path","Kind","Reference","Difference"
"cache.ttl","Changed","60","300"
"db.host","Changed","db1","db2"
"db.password","Changed","***","***"
"debug","Removed","True",""
"workers","Added","","4"
```

`Select-String` printed nothing. With the same file twice the script printed `Differences: 0 (no differences)` and exited 0. With `{bad` in the reference file it threw `Cannot read JSON from bad.json: Invalid object passed in, ':' or '}' expected. (5): {bad`. In 5.1 `Export-Csv -Encoding UTF8` writes a byte order mark; `Import-Csv` reads it correctly, but a strict consumer may not.

### Marking notes

- **Parsing (20%).** `-Raw` read, `ConvertFrom-Json` inside `try`, an error that names the file. Deduct for splitting JSON text by hand.
- **Flattening and comparing (30%).** Recursive walk or equivalent; hashtable index by path; the three kinds correct. Full credit also for arrays handled with `-join`.
- **Secrets (20%).** Mask by key name, and the changed password is still reported. The common error is masking before comparing, which hides the change (4 rows instead of 5).
- **Outputs and exit code (20%).** `diff.csv` columns, `diff.html` with a summary and table, exit 1 on differences and 0 on none, no `#TYPE` line.
- **Quality (10%).** Strict mode, `$ErrorActionPreference = 'Stop'`, `-LiteralPath`, comments only where needed.
- Accept `Compare-Object` based solutions that flatten first, provided the Changed rows are paired up correctly.

## Lab

`solution.ps1` copies `files/Reconcile-Inventory.ps1` to the lab folder. Key decisions in it, which you can use when marking a learner's version:

- CSV quantity cast to `[int]` at the edge; API quantity is `available + reserved`, which is why `BEAN-KEN-500G` is 12 versus 16 and `BEAN-COL-1KG` 25 versus 23.
- XML read with `Select-Xml -XPath '//item'`; `incoming` is kept per SKU and added to the mismatch rows as context.
- Log lines matched with a pattern anchored on `WARN\s+reservation failed`, so the INFO and ERROR lines are excluded, and the timestamp is written as ISO 8601 text so the CSV does not depend on regional settings.
- `Export-Csv -NoTypeInformation`; HTML built from three `ConvertTo-Html -Fragment` pieces plus a summary sentence from the real counts.

Verified: `setup.ps1`, then `check.ps1` (FAIL, script missing), `solution.ps1`, `check.ps1` (17 PASS, "All checks passed."), `cleanup.ps1`.
