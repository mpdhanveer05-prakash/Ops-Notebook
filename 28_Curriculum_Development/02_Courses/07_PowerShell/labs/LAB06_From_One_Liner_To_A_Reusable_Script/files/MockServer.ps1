# MockServer.ps1 - a tiny local HTTP server for C07-LAB06. Listens on 127.0.0.1 only. Needs no admin rights.
# Routes: /healthz 200, /slow 200 after 800 ms, /missing 404, /boom 503. Stop it with Stop-Process (the lab scripts do this).
param([Parameter(Mandatory)][int]$Port)
$listener = New-Object System.Net.HttpListener
$listener.Prefixes.Add("http://127.0.0.1:$Port/")
$listener.Start()
while ($listener.IsListening) {
    $ctx = $listener.GetContext()
    $path = $ctx.Request.Url.AbsolutePath
    switch ($path) {
        '/healthz' { $code = 200; $body = 'ok' }
        '/slow'    { Start-Sleep -Milliseconds 800; $code = 200; $body = 'ok (slowly)' }
        '/boom'    { $code = 503; $body = 'unavailable' }
        default    { $code = 404; $body = 'not found' }
    }
    $bytes = [Text.Encoding]::UTF8.GetBytes($body)
    $ctx.Response.StatusCode = $code
    $ctx.Response.OutputStream.Write($bytes, 0, $bytes.Length)
    $ctx.Response.Close()
}
