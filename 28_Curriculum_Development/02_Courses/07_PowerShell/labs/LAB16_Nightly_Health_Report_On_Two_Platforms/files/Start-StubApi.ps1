#Requires -Version 5.1
# Tiny stand-in for the Brewbase orders-api: answers GET /healthz with 200 until the stop file appears.
param(
    [int]$Port = 3000,
    [Parameter(Mandatory)][string]$StopFile
)
$listener = New-Object System.Net.HttpListener
$listener.Prefixes.Add("http://localhost:$Port/")
$listener.Start()
try {
    while (-not (Test-Path -LiteralPath $StopFile)) {
        $task = $listener.GetContextAsync()
        while (-not $task.AsyncWaitHandle.WaitOne(500)) {
            if (Test-Path -LiteralPath $StopFile) { return }
        }
        $ctx = $task.Result
        $body = [Text.Encoding]::UTF8.GetBytes('{"status":"ok"}')
        $ctx.Response.StatusCode = 200
        $ctx.Response.ContentType = 'application/json'
        $ctx.Response.OutputStream.Write($body, 0, $body.Length)
        $ctx.Response.Close()
    }
}
finally { $listener.Stop() }
