# C07-L10 REST APIs and web requests: reference solution and marking notes

Two parts: the practical assignment (`Test-BrewApi.ps1`) and the lab (`labs/LAB10_The_Daily_Orders_Report_Is_Empty/files/`: `Get-DailyReport.fixed.ps1` and `New-TestOrders.ps1`, installed by `solution.ps1`). Everything was run in Windows PowerShell 5.1 against the lab's mock orders-api; nothing was run in PowerShell 7.

## Assignment: `Test-BrewApi.ps1`

```powershell
[CmdletBinding()]
param(
    [string]$BaseUrl = 'http://127.0.0.1:18780',
    [string]$Token = $env:BREWBASE_TOKEN
)
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
if (-not $Token) { throw 'No token. Set $env:BREWBASE_TOKEN or pass -Token.' }

# One request; always returns the status code and body text, whether the call succeeded or not.
function Invoke-ApiRaw {
    param([string]$Path, [string]$Method = 'GET', [hashtable]$Headers = @{}, [string]$Body, [string]$ContentType)
    $p = @{ Uri = "$BaseUrl$Path"; Method = $Method; Headers = $Headers; UseBasicParsing = $true; TimeoutSec = 15 }
    if ($Body) { $p.Body = $Body }
    if ($ContentType) { $p.ContentType = $ContentType }
    try {
        $r = Invoke-WebRequest @p -ErrorAction Stop
        [pscustomobject]@{ Status = [int]$r.StatusCode; Text = [string]$r.Content }
    }
    catch {
        $resp = $_.Exception.Response
        if (-not $resp) { throw }                       # no HTTP answer at all (connection refused, timeout): let it surface
        $text = ''
        if ($_.ErrorDetails -and $_.ErrorDetails.Message) { $text = $_.ErrorDetails.Message }      # PowerShell 7 puts the body here
        elseif ($resp -is [System.Net.HttpWebResponse]) {                                            # Windows PowerShell 5.1: read the stream
            $sr = New-Object System.IO.StreamReader($resp.GetResponseStream())
            try { $text = $sr.ReadToEnd() } finally { $sr.Dispose() }
        }
        [pscustomobject]@{ Status = [int]$resp.StatusCode; Text = $text }
    }
}

$good = @{ Authorization = "Bearer $Token" }
$order = '{"customer":"contract-test","lines":[{"sku":"MILK-OAT-1L","qty":1}]}'
$cases = @(
    @{ Name = 'GET /orders without a token';       Expect = 401; Args = @{ Path = '/orders?page=1' } },
    @{ Name = 'GET /orders with a token';          Expect = 200; Args = @{ Path = '/orders?page=1'; Headers = $good } },
    @{ Name = 'GET /orders/ORD-9999 (unknown id)'; Expect = 404; Args = @{ Path = '/orders/ORD-9999'; Headers = $good } },
    @{ Name = 'POST /orders without a content type'; Expect = 415; Args = @{ Path = '/orders'; Method = 'POST'; Headers = $good; Body = $order } },
    @{ Name = 'POST /orders with an unknown SKU';  Expect = 400; Args = @{ Path = '/orders'; Method = 'POST'; Headers = $good; ContentType = 'application/json'; Body = '{"customer":"x","lines":[{"sku":"NOPE","qty":1}]}' } },
    @{ Name = 'POST /orders valid order';          Expect = 201; Args = @{ Path = '/orders'; Method = 'POST'; Headers = $good; ContentType = 'application/json'; Body = $order } }
)
$results = foreach ($c in $cases) {
    $a = $c.Args
    $r = Invoke-ApiRaw @a
    [pscustomobject]@{ Check = $c.Name; Expected = $c.Expect; Actual = $r.Status; Result = $(if ($r.Status -eq $c.Expect) { "PASS" } else { "FAIL" }); Detail = $r.Text.Substring(0, [math]::Min(40, $r.Text.Length)) }
}
$results | Format-Table -AutoSize
$failed = @($results | Where-Object Result -eq 'FAIL').Count
if ($failed) { Write-Output "$failed of $($results.Count) checks failed."; exit 1 }
Write-Output "All $($results.Count) checks passed."
```

Output against the running mock with the lab token (Windows PowerShell 5.1):

```text
Check                               Expected Actual Result
-----                               -------- ------ ------
GET /orders without a token              401    401 PASS
GET /orders with a token                 200    200 PASS
GET /orders/ORD-9999 (unknown id)        404    404 PASS
POST /orders without a content type      415    415 PASS
POST /orders with an unknown SKU         400    400 PASS
POST /orders valid order                 201    201 PASS

All 6 checks passed.
```

(The script as printed here also has a `Detail` column with the first 40 characters of each body; it is left out above to keep the lines short.) With `-Token wrong` the first row stays `PASS` and the other five show `Actual 401` and `FAIL`, followed by `5 of 6 checks failed.` and exit code 1. With the mock stopped, the script ended with `Invoke-WebRequest : Unable to connect to the remote server` and exit code 1.

### Marking notes

- **Helper (30%).** One function returning status and text for success and failure; `Response` null check so a connection failure is not reported as a status; `-UseBasicParsing`, `-TimeoutSec`, `-ErrorAction Stop`.
- **Cases (30%).** All six with the right method, headers, body and content type. The 415 case must omit the content type; the 400 case must send valid JSON with an invalid value.
- **Output and exit code (20%).** Table with the four columns, a summary line, exit 1 on any failure, 0 otherwise.
- **Hygiene (20%).** Strict mode, no token printed, splatting rather than repeated long lines, no `SilentlyContinue`.
- Accept solutions that use `-SkipHttpErrorCheck -StatusCodeVariable` only if they say they require PowerShell 7 (`#Requires -Version 7`); the brief asks for portable code.

## Lab

`solution.ps1` installs two scripts:

- `Get-DailyReport.ps1` (from `Get-DailyReport.fixed.ps1`): a bearer header and a clear terminating error on 401 (no retry); `Invoke-BrewApi` with up to four attempts for 429, 503 and no-response failures, waiting for `Retry-After` (capped at 30 seconds) or 1, 2, 4 seconds; a `do/while` page loop on `next_page` with a hard limit of 1000 pages; a check that the collected count equals `total`; `ConvertTo-Json -Depth 10` plus a read-back test that `orders[0].lines[0].product.sku` survived.
- `New-TestOrders.ps1`: three `POST /orders` calls with a hashtable body, `ConvertTo-Json -Depth 5 -Compress`, `-ContentType 'application/json'`, bearer header and a `catch` that reports the status.

Expected figures for the seeded data (9 orders, 354.60 revenue): `BEAN-COL-1KG` 8 units, `BEAN-ETH-1KG` 5, `CUP-12OZ-50` 5, `MILK-OAT-1L` 4; with the three test orders added the API holds 12 orders. The request log after one correct run is four requests: page 1 (200), page 2 (429), page 2 again (200), page 3 (200).

Verified: `setup.ps1`, `check.ps1` (9 FAIL lines: the broken start), `solution.ps1`, `check.ps1` (17 PASS, "All checks passed."), `cleanup.ps1`.
