# MockOrdersApi.ps1 - a stand-in for the Brewbase orders-api for C07-LAB10. Offline; listens on 127.0.0.1 only; no admin rights.
# The real service is in the Compose stack from C12; this mock lets the lab run with no Docker and no network.
# The token below is a fixed lab value, not a secret.
#   GET  /orders?page=N&limit=M   needs "Authorization: Bearer lab-token-not-a-secret"; page size M (default 4)
#                                 body {page, pages, total, next_page, items[]}; Link header with rel="next"
#                                 the FIRST request for page 2 after a reset answers 429 with Retry-After: 1
#   GET  /orders/{id}             one order or 404
#   POST /orders                  needs Bearer and Content-Type application/json (else 415); 201 + the order; 400 if invalid
#   GET  /_log                    the request log (method, path, query, status, bearer), no token needed
#   POST /_reset                  back to the 9 seeded orders, empty log, no token needed
param([Parameter(Mandatory)][int]$Port)

$token  = 'lab-token-not-a-secret'
$prices = [ordered]@{ 'BEAN-ETH-1KG' = 24.00; 'BEAN-COL-1KG' = 22.50; 'MILK-OAT-1L' = 2.40; 'CUP-12OZ-50' = 9.00 }
$names  = @{ 'BEAN-ETH-1KG' = 'Ethiopia Yirgacheffe 1kg'; 'BEAN-COL-1KG' = 'Colombia Huila 1kg'; 'MILK-OAT-1L' = 'Oat milk 1L'; 'CUP-12OZ-50' = 'Paper cups, 12oz 50pk' }
$skus   = @($prices.Keys)

function New-Line([string]$Sku, [int]$Qty) {
    [ordered]@{ sku = $Sku; qty = $Qty; product = [ordered]@{ sku = $Sku; name = $names[$Sku]; price = $prices[$Sku] } }
}
function Reset-State {
    $script:orders = New-Object System.Collections.ArrayList
    $script:log = New-Object System.Collections.ArrayList
    $script:page2Limited = $false
    for ($i = 1; $i -le 9; $i++) {
        $lines = @(New-Line $skus[$i % 4] (($i % 3) + 1))
        if ($i % 2 -eq 0) { $lines += New-Line $skus[($i + 1) % 4] 1 }
        $total = 0.0; foreach ($l in $lines) { $total += $l.qty * $l.product.price }
        [void]$script:orders.Add([ordered]@{ id = "ORD-$(2000 + $i)"; status = 'PAID'; customer = "seed-$i"; lines = $lines; total = [math]::Round($total, 2) })
    }
}
function Send($ctx, [int]$Code, $Obj, [hashtable]$Headers = @{}) {
    $json = if ($null -eq $Obj) { '' } else { ConvertTo-Json -InputObject $Obj -Depth 10 -Compress }
    $bytes = [Text.Encoding]::UTF8.GetBytes($json)
    $res = $ctx.Response
    $res.StatusCode = $Code
    $res.ContentType = 'application/json'
    foreach ($k in $Headers.Keys) { $res.Headers.Add($k, [string]$Headers[$k]) }
    $res.OutputStream.Write($bytes, 0, $bytes.Length)
    $res.Close()
    return $Code
}

Reset-State
$listener = New-Object System.Net.HttpListener
$listener.Prefixes.Add("http://127.0.0.1:$Port/")
$listener.Start()
while ($listener.IsListening) {
    $ctx = $listener.GetContext()
    $req = $ctx.Request
    $path = $req.Url.AbsolutePath
    $method = $req.HttpMethod
    $auth = $req.Headers['Authorization']
    $bearer = ($auth -eq "Bearer $token")
    $code = 0
    try {
        if ($path -eq '/_log') { $code = Send $ctx 200 @($script:log.ToArray()); continue }
        if ($path -eq '/_reset' -and $method -eq 'POST') { Reset-State; $code = Send $ctx 200 @{ reset = $true }; continue }
        if (-not $bearer) {
            $code = Send $ctx 401 @{ error = 'unauthorized'; hint = 'send Authorization: Bearer <token>' }
        }
        elseif ($method -eq 'GET' -and $path -eq '/orders') {
            $limit = 4; [void][int]::TryParse($req.QueryString['limit'], [ref]$limit); if ($limit -lt 1) { $limit = 4 }
            $page = 1;  [void][int]::TryParse($req.QueryString['page'], [ref]$page);   if ($page -lt 1) { $page = 1 }
            $total = $script:orders.Count
            $pages = [int][math]::Ceiling($total / $limit)
            if ($page -eq 2 -and -not $script:page2Limited) {
                $script:page2Limited = $true
                $code = Send $ctx 429 @{ error = 'rate_limited'; retry_after_seconds = 1 } @{ 'Retry-After' = '1' }
            }
            else {
                $items = @($script:orders | Select-Object -Skip (($page - 1) * $limit) -First $limit)
                $next = if ($page -lt $pages) { $page + 1 } else { $null }
                $hdr = @{}
                if ($next) { $hdr['Link'] = "<http://127.0.0.1:$Port/orders?page=$next&limit=$limit>; rel=`"next`"" }
                $code = Send $ctx 200 ([ordered]@{ page = $page; pages = $pages; total = $total; next_page = $next; items = $items }) $hdr
            }
        }
        elseif ($method -eq 'GET' -and $path -match '^/orders/(?<id>[\w-]+)$') {
            $o = $script:orders | Where-Object { $_.id -eq $Matches.id } | Select-Object -First 1
            if ($o) { $code = Send $ctx 200 $o } else { $code = Send $ctx 404 @{ error = 'not_found' } }
        }
        elseif ($method -eq 'POST' -and $path -eq '/orders') {
            if (-not "$($req.ContentType)".StartsWith('application/json')) {
                $code = Send $ctx 415 @{ error = 'unsupported_media_type'; hint = 'send Content-Type: application/json' }
            }
            else {
                $text = (New-Object System.IO.StreamReader($req.InputStream, [Text.Encoding]::UTF8)).ReadToEnd()
                $in = $null; try { $in = $text | ConvertFrom-Json } catch { }
                $ok = $in -and $in.customer -and $in.lines -and (@($in.lines | Where-Object { $skus -contains $_.sku -and [int]$_.qty -gt 0 }).Count -eq @($in.lines).Count)
                if (-not $ok) { $code = Send $ctx 400 @{ error = 'invalid_order'; hint = 'need customer and lines[{sku,qty}] with known SKUs and qty > 0' } }
                else {
                    $lines = @($in.lines | ForEach-Object { New-Line $_.sku ([int]$_.qty) })
                    $total = 0.0; foreach ($l in $lines) { $total += $l.qty * $l.product.price }
                    $id = "ORD-$(2001 + $script:orders.Count)"
                    $o = [ordered]@{ id = $id; status = 'PENDING'; customer = [string]$in.customer; lines = $lines; total = [math]::Round($total, 2) }
                    [void]$script:orders.Add($o)
                    $code = Send $ctx 201 $o @{ Location = "/orders/$id" }
                }
            }
        }
        else { $code = Send $ctx 404 @{ error = 'not_found' } }
    }
    catch { try { $code = Send $ctx 500 @{ error = 'mock_error'; detail = $_.Exception.Message } } catch { } }
    finally {
        if ($path -notin '/_log', '/_reset') {
            [void]$script:log.Add([ordered]@{ n = $script:log.Count + 1; method = $method; path = $path; query = $req.Url.Query; status = $code; bearer = $bearer })
        }
    }
}
