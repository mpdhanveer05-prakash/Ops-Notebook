<#
.SYNOPSIS
Reconciles the Brewbase stock CSV, the orders-api JSON dump and the supplier XML, and builds a report.

.DESCRIPTION
Reads stock.csv, api.json, supplier.xml and reservations.log from DataDir. Writes to OutDir:
mismatches.csv (SKUs whose counts disagree or that exist in only one source), failures.csv
(parsed reservation failures from the log) and report.html.

.PARAMETER DataDir
Folder holding the four input files.

.PARAMETER OutDir
Folder for the three output files. Created when missing.

.EXAMPLE
.\Reconcile-Inventory.ps1 -DataDir .\data -OutDir .\out
#>
[CmdletBinding()]
param(
    [Parameter(Mandatory)][string]$DataDir,
    [Parameter(Mandatory)][string]$OutDir
)
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

# 1. CSV: warehouse stock. Import-Csv returns strings, so convert the number.
$csv = @(Import-Csv -LiteralPath (Join-Path $DataDir 'stock.csv') | ForEach-Object {
    [pscustomobject]@{ Sku = $_.sku; Name = $_.name; Qty = [int]$_.qty_on_hand }
})

# 2. JSON: orders-api view. Stock the API knows about is available plus reserved.
$json = Get-Content -LiteralPath (Join-Path $DataDir 'api.json') -Raw | ConvertFrom-Json
$api = @($json.items | ForEach-Object {
    [pscustomobject]@{
        Sku      = $_.sku
        Qty      = [int]$_.available + [int]$_.reserved
        Supplier = $_.details.supplier.name
    }
})

# 3. XML: incoming deliveries per SKU, via XPath.
$incoming = @{}
foreach ($node in (Select-Xml -Path (Join-Path $DataDir 'supplier.xml') -XPath '//item').Node) {
    $incoming[$node.sku] = [int]$node.incoming
}

# 4. Compare: index both sides by SKU, then walk the union of SKUs.
$csvBySku = @{}; foreach ($r in $csv) { $csvBySku[$r.Sku] = $r }
$apiBySku = @{}; foreach ($r in $api) { $apiBySku[$r.Sku] = $r }
$allSkus = @($csvBySku.Keys) + @($apiBySku.Keys) | Sort-Object -Unique

$mismatches = foreach ($sku in $allSkus) {
    $c = $csvBySku[$sku]; $a = $apiBySku[$sku]
    if ($c -and -not $a) {
        [pscustomobject]@{ Sku = $sku; Kind = 'OnlyInCsv'; CsvQty = $c.Qty; ApiQty = $null; Diff = $null; Incoming = $incoming[$sku] }
    }
    elseif ($a -and -not $c) {
        [pscustomobject]@{ Sku = $sku; Kind = 'OnlyInApi'; CsvQty = $null; ApiQty = $a.Qty; Diff = $null; Incoming = $incoming[$sku] }
    }
    elseif ($c.Qty -ne $a.Qty) {
        [pscustomobject]@{ Sku = $sku; Kind = 'QtyMismatch'; CsvQty = $c.Qty; ApiQty = $a.Qty; Diff = ($c.Qty - $a.Qty); Incoming = $incoming[$sku] }
    }
}
$mismatches = @($mismatches)

# 5. Text log: named captures turn each failure line into an object.
$pattern = '^(?<ts>\S+)\s+WARN\s+reservation failed order=(?<order>\S+) sku=(?<sku>\S+) requested=(?<req>\d+) available=(?<avail>\d+) reason=(?<reason>\S+)'
$failures = @(Get-Content -LiteralPath (Join-Path $DataDir 'reservations.log') | ForEach-Object {
    if ($_ -match $pattern) {
        [pscustomobject]@{
            Time      = [datetime]::Parse($Matches.ts, [System.Globalization.CultureInfo]::InvariantCulture, [System.Globalization.DateTimeStyles]::RoundtripKind)
            Order     = $Matches.order
            Sku       = $Matches.sku
            Requested = [int]$Matches.req
            Available = [int]$Matches.avail
            Reason    = $Matches.reason
        }
    }
})

# 6. Outputs. -NoTypeInformation is needed in Windows PowerShell 5.1 and harmless in 7.
# Write times as ISO 8601 text so the files do not depend on the machine's regional settings.
New-Item -ItemType Directory -Path $OutDir -Force | Out-Null
$failureRows = $failures | Select-Object @{ n = 'Time'; e = { $_.Time.ToUniversalTime().ToString('yyyy-MM-ddTHH:mm:ssZ') } }, Order, Sku, Requested, Available, Reason
$mismatches | Export-Csv -LiteralPath (Join-Path $OutDir 'mismatches.csv') -NoTypeInformation
$failureRows | Export-Csv -LiteralPath (Join-Path $OutDir 'failures.csv') -NoTypeInformation

$bySku = $failures | Group-Object Sku | Sort-Object Count -Descending |
    ForEach-Object { [pscustomobject]@{ Sku = $_.Name; Failures = $_.Count } }
$h1 = $mismatches | ConvertTo-Html -Fragment -PreContent '<h2>Count mismatches</h2>'
$h2 = $failureRows | ConvertTo-Html -Fragment -PreContent "<h2>$($failures.Count) reservation failures</h2>"
$h3 = $bySku | ConvertTo-Html -Fragment -PreContent '<h2>Failures by SKU</h2>'
$head = '<title>Brewbase inventory reconciliation</title><style>body{font-family:sans-serif}table{border-collapse:collapse}td,th{border:1px solid #888;padding:4px 8px}</style>'
$body = @("<h1>Brewbase inventory reconciliation</h1><p>$($mismatches.Count) mismatches, $($failures.Count) reservation failures.</p>", ($h1 -join "`n"), ($h2 -join "`n"), ($h3 -join "`n")) -join "`n"
ConvertTo-Html -Head $head -Body $body | Set-Content -LiteralPath (Join-Path $OutDir 'report.html') -Encoding UTF8

Write-Output "Mismatches: $($mismatches.Count); reservation failures: $($failures.Count)."
