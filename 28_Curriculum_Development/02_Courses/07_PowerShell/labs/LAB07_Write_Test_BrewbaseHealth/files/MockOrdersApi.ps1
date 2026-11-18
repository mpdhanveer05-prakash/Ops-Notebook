# MockOrdersApi.ps1 - a stand-in for the Brewbase orders-api health endpoints, for C07-LAB07.
# Listens on 127.0.0.1 only and needs no admin rights. The real service comes from the Compose file in C12;
# this mock lets the lab run with no Docker and no network.
#   GET  /healthz       200 {"status":"ok","restarts":N}   (liveness)
#   GET  /readyz        200 {"status":"ready"}  or, with -NotReady, 503 {"status":"not-ready","reason":"database"}
#   POST /admin/restart counts a restart and returns 202    (stands in for 'docker compose restart')
#   GET  /admin/stats   200 {"restarts":N}
param(
    [Parameter(Mandatory)][int]$Port,
    [switch]$NotReady
)
$restarts = 0
$listener = New-Object System.Net.HttpListener
$listener.Prefixes.Add("http://127.0.0.1:$Port/")
$listener.Start()
while ($listener.IsListening) {
    $ctx = $listener.GetContext()
    $req = $ctx.Request
    $code = 404; $body = '{"error":"not found"}'
    switch ("$($req.HttpMethod) $($req.Url.AbsolutePath)") {
        'GET /healthz'        { $code = 200; $body = "{`"status`":`"ok`",`"restarts`":$restarts}" }
        'GET /readyz'         {
            if ($NotReady) { $code = 503; $body = '{"status":"not-ready","reason":"database"}' }
            else           { $code = 200; $body = '{"status":"ready"}' }
        }
        'POST /admin/restart' { $restarts++; $code = 202; $body = "{`"restarts`":$restarts}" }
        'GET /admin/stats'    { $code = 200; $body = "{`"restarts`":$restarts}" }
    }
    $bytes = [Text.Encoding]::UTF8.GetBytes($body)
    $ctx.Response.StatusCode = $code
    $ctx.Response.ContentType = 'application/json'
    $ctx.Response.OutputStream.Write($bytes, 0, $bytes.Length)
    $ctx.Response.Close()
}
