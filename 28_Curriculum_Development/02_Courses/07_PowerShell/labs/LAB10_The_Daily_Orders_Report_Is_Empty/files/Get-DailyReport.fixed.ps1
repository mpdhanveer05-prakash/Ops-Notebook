<#
.SYNOPSIS
Builds the Brewbase daily orders report from the orders-api.
.DESCRIPTION
Reads every page of GET /orders with a bearer token, retries 429 and 503 with a bounded back-off,
checks that all orders were collected, and writes report.json and summary.txt to OutDir.
Token comes from -Token or $env:BREWBASE_TOKEN. Exits non-zero with a clear message on failure.
.EXAMPLE
.\Get-DailyReport.ps1 -BaseUrl http://127.0.0.1:18780 -OutDir .\out
#>
[CmdletBinding()]
param(
    [string]$BaseUrl = 'http://127.0.0.1:18780',
    [string]$Token = $env:BREWBASE_TOKEN,
    [string]$OutDir = (Join-Path (Get-Location) 'out')
)
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

function Get-RetryDelay($Response, [int]$Attempt) {
    $wait = [math]::Pow(2, $Attempt - 1)              # 1, 2, 4 seconds
    if ($Response -and $Response.Headers) {
        $ra = $null
        if ($Response.Headers -is [System.Net.WebHeaderCollection]) { $ra = $Response.Headers['Retry-After'] }   # Windows PowerShell 5.1
        else { $v = $null; if ($Response.Headers.TryGetValues('Retry-After', [ref]$v)) { $ra = $v | Select-Object -First 1 } }  # PowerShell 7
        $n = 0
        if ([int]::TryParse("$ra", [ref]$n) -and $n -gt 0) { $wait = [math]::Min($n, 30) }   # the server's hint wins, capped
    }
    $wait
}

function Invoke-BrewApi {
    param([Parameter(Mandatory)][string]$Uri, [Parameter(Mandatory)][hashtable]$Headers, [int]$MaxAttempts = 4)
    for ($attempt = 1; ; $attempt++) {
        try {
            return Invoke-RestMethod -Uri $Uri -Headers $Headers -TimeoutSec 15 -ErrorAction Stop
        }
        catch {
            $resp = $_.Exception.Response
            $status = if ($resp) { [int]$resp.StatusCode } else { 0 }
            if ($status -eq 401) { throw "401 Unauthorized from $Uri. Check the bearer token (-Token or `$env:BREWBASE_TOKEN)." }
            $transient = ($status -eq 429) -or ($status -eq 503) -or ($status -eq 0)
            if (-not $transient -or $attempt -ge $MaxAttempts) {
                throw "Request to $Uri failed after $attempt attempt(s) (HTTP $status): $($_.Exception.Message)"
            }
            $wait = Get-RetryDelay $resp $attempt
            Write-Warning "HTTP $status from $Uri; retry $attempt of $($MaxAttempts - 1) in $wait s"
            Start-Sleep -Seconds $wait
        }
    }
}

if (-not $Token) { throw 'No token. Set $env:BREWBASE_TOKEN or pass -Token.' }
$headers = @{ Authorization = "Bearer $Token" }

# Follow the pages until next_page is null; keep a hard limit so a faulty server cannot loop us forever.
$all = New-Object System.Collections.Generic.List[object]
$page = 1; $total = $null; $guard = 0
do {
    $r = Invoke-BrewApi -Uri "$BaseUrl/orders?page=$page&limit=4" -Headers $headers
    foreach ($o in $r.items) { $all.Add($o) }
    $total = $r.total
    $page = $r.next_page
    $guard++
} while ($page -and $guard -lt 1000)
if ($all.Count -ne $total) { throw "Expected $total orders but collected $($all.Count)." }

$revenue = 0.0
$units = @{}
foreach ($o in $all) {
    $revenue += [double]$o.total
    foreach ($l in $o.lines) { $units[$l.sku] = [int]$units[$l.sku] + [int]$l.qty }
}

New-Item -ItemType Directory -Path $OutDir -Force | Out-Null
$reportPath = Join-Path $OutDir 'report.json'
$report = [ordered]@{ generated = (Get-Date).ToString('s'); orderCount = $all.Count; orders = $all }
$report | ConvertTo-Json -Depth 10 | Set-Content -LiteralPath $reportPath -Encoding UTF8

# Prove the file kept the deep values (JSON depth truncation is silent).
$back = Get-Content -LiteralPath $reportPath -Raw | ConvertFrom-Json
if (-not $back.orders[0].lines[0].product.sku) { throw "report.json lost nested data: raise the -Depth of ConvertTo-Json." }

$lines = @("Orders: $($all.Count)", ('Revenue: {0}' -f $revenue.ToString('F2', [cultureinfo]::InvariantCulture)))
foreach ($k in ($units.Keys | Sort-Object)) { $lines += "$k $($units[$k])" }
$lines | Set-Content -LiteralPath (Join-Path $OutDir 'summary.txt') -Encoding UTF8
Write-Output "Report written: $($all.Count) orders."
