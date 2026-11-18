# C07-LAB09 check. Prints PASS or FAIL per check and exits 1 if any FAIL.
$lab    = if ($env:LAB_DIR) { $env:LAB_DIR } else { Join-Path $env:TEMP 'c07-lab09' }
$script = Join-Path $lab 'Reconcile-Inventory.ps1'
$out    = Join-Path $lab 'out'
$script:failed = 0
function Test-Check([string]$Name, [scriptblock]$Test) {
    $ok = $false
    try { $ok = [bool](& $Test) } catch { $ok = $false }
    if ($ok) { Write-Output "PASS $Name" } else { Write-Output "FAIL $Name"; $script:failed++ }
}
Test-Check 'Reconcile-Inventory.ps1 exists' { Test-Path $script }
if (-not (Test-Path $script)) { Write-Output 'FAIL cannot continue without the script'; exit 1 }
if (Test-Path $out) { Remove-Item $out -Recurse -Force }
$ran = $true
try { & $script -DataDir "$lab\data" -OutDir $out | Out-Null } catch { $ran = $false }
Test-Check 'script ran without an error' { $ran }

$mm = @(Import-Csv "$out\mismatches.csv")
Test-Check 'mismatches.csv has exactly 4 rows' { $mm.Count -eq 4 }
Test-Check 'columns: Sku, Kind, CsvQty, ApiQty' { $p = $mm[0].PSObject.Properties.Name; ('Sku', 'Kind', 'CsvQty', 'ApiQty' | Where-Object { $p -notcontains $_ }).Count -eq 0 }
Test-Check 'BEAN-COL-1KG: quantity mismatch 25 versus 23' { $r = $mm | Where-Object Sku -eq 'BEAN-COL-1KG'; $r.Kind -eq 'QtyMismatch' -and [int]$r.CsvQty -eq 25 -and [int]$r.ApiQty -eq 23 }
Test-Check 'BEAN-KEN-500G: quantity mismatch 12 versus 16 (API available plus reserved)' { $r = $mm | Where-Object Sku -eq 'BEAN-KEN-500G'; $r.Kind -eq 'QtyMismatch' -and [int]$r.CsvQty -eq 12 -and [int]$r.ApiQty -eq 16 }
Test-Check 'GRND-ESP-250 is only in the CSV' { ($mm | Where-Object Sku -eq 'GRND-ESP-250').Kind -eq 'OnlyInCsv' }
Test-Check 'TEA-EARL-100 is only in the API' { ($mm | Where-Object Sku -eq 'TEA-EARL-100').Kind -eq 'OnlyInApi' }
Test-Check 'matching SKUs are not listed (BEAN-ETH-1KG, MILK-OAT-1L)' { -not ($mm | Where-Object { $_.Sku -in 'BEAN-ETH-1KG', 'MILK-OAT-1L', 'BEAN-BRA-1KG' }) }

$fl = @(Import-Csv "$out\failures.csv")
Test-Check 'failures.csv has exactly 4 reservation failures' { $fl.Count -eq 4 }
Test-Check 'failures carry order, sku, requested and available as parsed fields' { $r = $fl | Where-Object Order -eq 'ORD-1011'; $r.Sku -eq 'BEAN-KEN-500G' -and [int]$r.Requested -eq 6 -and [int]$r.Available -eq 0 }
Test-Check 'failure reasons are parsed (sku_unknown for ORD-1019)' { ($fl | Where-Object Order -eq 'ORD-1019').Reason -eq 'sku_unknown' }
Test-Check 'INFO and ERROR log lines are not in failures.csv' { -not ($fl | Where-Object { $_.Order -in 'ORD-1005', 'ORD-1024' }) }

$html = Get-Content "$out\report.html" -Raw
Test-Check 'report.html is HTML with a table' { $html -match '<html' -and $html -match '<table' }
Test-Check 'report.html mentions every mismatched SKU' { ('BEAN-COL-1KG', 'BEAN-KEN-500G', 'GRND-ESP-250', 'TEA-EARL-100' | Where-Object { $html -notmatch [regex]::Escape($_) }).Count -eq 0 }
Test-Check 'report.html states 4 mismatches and 4 reservation failures' { $html -match '4 mismatches' -and $html -match '4 reservation failures' }
Test-Check 'report.html has a failures-by-SKU section with BEAN-COL-1KG counted twice' { $html -match 'Failures by SKU' -and $html -match 'BEAN-COL-1KG</td><td>2</td>' }

if (Test-Path $out) { Remove-Item $out -Recurse -Force }
if ($script:failed -gt 0) { Write-Output "$($script:failed) check(s) failed."; exit 1 }
Write-Output 'All checks passed.'
