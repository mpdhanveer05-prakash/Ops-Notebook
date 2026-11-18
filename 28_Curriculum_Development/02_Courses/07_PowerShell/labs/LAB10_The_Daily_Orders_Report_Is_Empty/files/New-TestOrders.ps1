<#
.SYNOPSIS
Places three test orders on the orders-api (reference solution for step 2 of C07-LAB10).
#>
[CmdletBinding()]
param(
    [string]$BaseUrl = 'http://127.0.0.1:18780',
    [string]$Token = $env:BREWBASE_TOKEN
)
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
if (-not $Token) { throw 'No token. Set $env:BREWBASE_TOKEN or pass -Token.' }
$headers = @{ Authorization = "Bearer $Token" }

$tests = @(
    @{ customer = 'test-a'; lines = @(@{ sku = 'BEAN-ETH-1KG'; qty = 2 }) },
    @{ customer = 'test-b'; lines = @(@{ sku = 'MILK-OAT-1L'; qty = 6 }, @{ sku = 'CUP-12OZ-50'; qty = 1 }) },
    @{ customer = 'test-c'; lines = @(@{ sku = 'BEAN-COL-1KG'; qty = 1 }) }
)
foreach ($t in $tests) {
    $body = $t | ConvertTo-Json -Depth 5 -Compress        # -Depth: the lines array is nested, so never rely on the default
    try {
        $o = Invoke-RestMethod -Uri "$BaseUrl/orders" -Method Post -Headers $headers -ContentType 'application/json' -Body $body
        Write-Output "Placed $($o.id) for $($o.customer): total $($o.total), status $($o.status)"
    }
    catch {
        $status = if ($_.Exception.Response) { [int]$_.Exception.Response.StatusCode } else { 0 }
        throw "POST /orders failed for $($t.customer) (HTTP $status): $($_.Exception.Message)"
    }
}
