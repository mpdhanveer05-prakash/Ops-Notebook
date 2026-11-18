# C07-LAB05 local test server. Listens ONLY on 127.0.0.1 and serves fake health endpoints:
#   /ok   200 immediately      /slow  200 after 1500 ms      /fail  503 immediately
#   /__stop stops the server.
# Requests are handled concurrently (a runspace pool), so parallel clients are not serialised.
# No accounts, no secrets, no internet. Works in Windows PowerShell 5.1 and PowerShell 7.
param(
    [int]$Port = 18080,
    [string]$PidFile
)
$ErrorActionPreference = 'Stop'
$listener = New-Object System.Net.HttpListener
$listener.Prefixes.Add("http://127.0.0.1:$Port/")
$listener.Start()
if ($PidFile) { Set-Content -Path $PidFile -Value $PID }

$pool = [runspacefactory]::CreateRunspacePool(1, 16)
$pool.Open()
$handler = {
    param($context)
    $code = 200
    switch ($context.Request.Url.AbsolutePath) {
        '/slow' { Start-Sleep -Milliseconds 1500 }
        '/fail' { $code = 503 }
    }
    $status = if ($code -eq 200) { 'ok' } else { 'error' }
    $bytes = [Text.Encoding]::UTF8.GetBytes('{"status":"' + $status + '"}')
    $context.Response.StatusCode = $code
    $context.Response.ContentType = 'application/json'
    $context.Response.OutputStream.Write($bytes, 0, $bytes.Length)
    $context.Response.Close()
}

while ($listener.IsListening) {
    $context = $listener.GetContext()
    if ($context.Request.Url.AbsolutePath -eq '/__stop') {
        $context.Response.StatusCode = 200
        $context.Response.Close()
        break
    }
    $ps = [powershell]::Create()
    $ps.RunspacePool = $pool
    [void]$ps.AddScript($handler).AddArgument($context)
    [void]$ps.BeginInvoke()
}
$listener.Stop()
$pool.Close()
