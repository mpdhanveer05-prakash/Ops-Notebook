<#
.SYNOPSIS
Builds the Brewbase daily orders report from the orders-api.
.DESCRIPTION
Writes report.json and summary.txt to OutDir. Token comes from -Token or $env:BREWBASE_TOKEN.
#>
param(
    [string]$BaseUrl = 'http://127.0.0.1:18780',
    [string]$Token = $env:BREWBASE_TOKEN,
    [string]$OutDir = (Join-Path (Get-Location) 'out')
)

$headers = @{ Authorization = $Token }

# Fetch the orders
$resp = Invoke-RestMethod "$BaseUrl/orders?page=1&limit=4" -Headers $headers -ErrorAction SilentlyContinue
$orders = $resp.items

# Summarise
$count = ($orders | Measure-Object).Count
$revenue = ($orders | Measure-Object -Property total -Sum).Sum
$units = @{}
foreach ($o in $orders) {
    foreach ($l in $o.lines) { $units[$l.sku] += $l.qty }
}

New-Item -ItemType Directory -Path $OutDir -Force | Out-Null
$report = [ordered]@{ generated = (Get-Date).ToString('s'); orderCount = $count; orders = $orders }
$report | ConvertTo-Json | Set-Content -LiteralPath (Join-Path $OutDir 'report.json') -Encoding UTF8

$lines = @("Orders: $count", ('Revenue: {0}' -f ([double]$revenue).ToString('F2', [cultureinfo]::InvariantCulture)))
foreach ($k in ($units.Keys | Sort-Object)) { $lines += "$k $($units[$k])" }
$lines | Set-Content -LiteralPath (Join-Path $OutDir 'summary.txt') -Encoding UTF8
Write-Output 'Report written.'
