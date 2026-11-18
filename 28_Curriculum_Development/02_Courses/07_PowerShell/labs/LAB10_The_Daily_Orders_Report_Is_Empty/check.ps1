# C07-LAB10 check: runs your scripts against the mock orders-api and proves each fix with the API's own request log.
# Prints PASS or FAIL per check; exits 1 if any FAIL. Fails right after setup.ps1 (broken start) and passes after solution.ps1.
$lab   = if ($env:LAB_DIR) { $env:LAB_DIR } else { Join-Path $env:TEMP 'c07-lab10' }
$port  = if ($env:LAB_PORT) { [int]$env:LAB_PORT } else { 18780 }
$base  = "http://127.0.0.1:$port"
$token = 'lab-token-not-a-secret'
$exe   = (Get-Process -Id $PID).Path
$report = Join-Path $lab 'Get-DailyReport.ps1'
$orders = Join-Path $lab 'New-TestOrders.ps1'
$script:failed = 0
function Test-Check([string]$Name, [scriptblock]$Test) {
    $ok = $false
    try { $ok = [bool](& $Test) } catch { $ok = $false }
    if ($ok) { Write-Output "PASS $Name" } else { Write-Output "FAIL $Name"; $script:failed++ }
}
function Reset-Api { Invoke-RestMethod "$base/_reset" -Method Post | Out-Null }
# Windows PowerShell 5.1 returns a top-level JSON array as ONE object, so enumerate it explicitly.
function Get-ApiLog { $r = Invoke-RestMethod "$base/_log"; foreach ($e in $r) { $e } }
function Invoke-Child([string]$Script, [string[]]$Arguments) {
    $text = & $exe -NoProfile -ExecutionPolicy Bypass -File $Script @Arguments 2>&1 | Out-String
    [pscustomobject]@{ Exit = $LASTEXITCODE; Text = $text }
}

try { Reset-Api } catch { Write-Output "FAIL the mock orders-api is not running on port $port (run setup.ps1)"; exit 1 }
if (-not (Test-Path $report)) { Write-Output 'FAIL Get-DailyReport.ps1 not found in the lab folder'; exit 1 }
$env:BREWBASE_TOKEN = $token
$out = Join-Path $lab 'check-out'

# T0: the report against the seeded API (9 orders, 3 pages, a 429 on page 2).
Reset-Api
if (Test-Path $out) { Remove-Item $out -Recurse -Force }
$r0 = Invoke-Child $report @('-BaseUrl', $base, '-OutDir', $out)
$summary = if (Test-Path "$out\summary.txt") { Get-Content "$out\summary.txt" } else { @() }
Test-Check 'report script exits 0 with the right token' { $r0.Exit -eq 0 }
Test-Check 'summary says 9 orders (all three pages collected)' { $summary -contains 'Orders: 9' }
Test-Check 'summary revenue is 354.60' { $summary -contains 'Revenue: 354.60' }
Test-Check 'units per SKU are right (COL 8, CUP 5, ETH 5, MILK 4)' { ($summary -contains 'BEAN-COL-1KG 8') -and ($summary -contains 'CUP-12OZ-50 5') -and ($summary -contains 'BEAN-ETH-1KG 5') -and ($summary -contains 'MILK-OAT-1L 4') }
Test-Check 'report.json keeps nested data (orders[0].lines[0].product.sku)' {
    $j = Get-Content "$out\report.json" -Raw | ConvertFrom-Json
    $j.orders.Count -eq 9 -and $j.orders[0].lines[0].product.sku -eq 'BEAN-COL-1KG'
}
$log = @(Get-ApiLog)
Test-Check 'request log: every request carried a valid bearer token' { $log.Count -gt 0 -and @($log | Where-Object { -not $_.bearer }).Count -eq 0 }
Test-Check 'request log: pages 1, 2 and 3 were all fetched successfully' {
    $ok = @($log | Where-Object { $_.status -eq 200 -and $_.path -eq '/orders' } | ForEach-Object { if ($_.query -match 'page=(\d+)') { [int]$Matches[1] } })
    ($ok -contains 1) -and ($ok -contains 2) -and ($ok -contains 3)
}
Test-Check 'request log: the 429 on page 2 was followed by a successful retry of page 2' {
    $i429 = @($log | Where-Object { $_.status -eq 429 })
    $i429.Count -eq 1 -and @($log | Where-Object { $_.n -gt $i429[0].n -and $_.status -eq 200 -and $_.query -match 'page=2' }).Count -ge 1
}
Test-Check 'request log: no more than 6 requests in total (no retry storm)' { $log.Count -le 6 }

# T1: a wrong token must fail loudly with the status in the message.
Reset-Api
$bad = Invoke-Child $report @('-BaseUrl', $base, '-OutDir', (Join-Path $lab 'check-out-bad'), '-Token', 'wrong-token')
Test-Check 'wrong token: non-zero exit' { $bad.Exit -ne 0 }
Test-Check 'wrong token: the message says 401' { $bad.Text -match '401' }
Test-Check 'wrong token: the script did not retry the 401' { @(Get-ApiLog | Where-Object { $_.status -eq 401 }).Count -eq 1 }

# T2: the test-order script.
Test-Check 'New-TestOrders.ps1 exists' { Test-Path $orders }
if (Test-Path $orders) {
    Reset-Api
    $r2 = Invoke-Child $orders @('-BaseUrl', $base)
    $log2 = @(Get-ApiLog)
    Test-Check 'test orders: exit 0' { $r2.Exit -eq 0 }
    Test-Check 'test orders: three POSTs, all 201 with a bearer token' { $p = @($log2 | Where-Object { $_.method -eq 'POST' }); $p.Count -eq 3 -and @($p | Where-Object { $_.status -ne 201 -or -not $_.bearer }).Count -eq 0 }
    Test-Check 'test orders: the API now holds 12 orders' { (Invoke-RestMethod "$base/orders?page=1&limit=100" -Headers @{ Authorization = "Bearer $token" }).total -eq 12 }
    if (Test-Path $out) { Remove-Item $out -Recurse -Force }
    $r3 = Invoke-Child $report @('-BaseUrl', $base, '-OutDir', $out)
    $summary3 = if (Test-Path "$out\summary.txt") { Get-Content "$out\summary.txt" } else { @() }
    Test-Check 'report after the test orders says 12 orders' { $r3.Exit -eq 0 -and $summary3 -contains 'Orders: 12' }
}
foreach ($d in $out, (Join-Path $lab 'check-out-bad')) { if (Test-Path $d) { Remove-Item $d -Recurse -Force } }
Reset-Api
if ($script:failed -gt 0) { Write-Output "$($script:failed) check(s) failed."; exit 1 }
Write-Output 'All checks passed.'
