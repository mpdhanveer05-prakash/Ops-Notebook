# C07-LAB05 setup. Creates the working folder, the 20-endpoint CSV, and starts the local test server in the background.
$ErrorActionPreference = 'Stop'
$lab = if ($env:LAB_DIR) { $env:LAB_DIR } else { Join-Path ([IO.Path]::GetTempPath()) 'c07-lab05' }
if ((Split-Path $lab -Leaf) -notlike '*c07-lab05') { throw "LAB_DIR must end in c07-lab05 (cleanup safety): $lab" }
$port = if ($env:C07_LAB05_PORT) { [int]$env:C07_LAB05_PORT } else { 18080 }
New-Item -ItemType Directory -Path $lab -Force | Out-Null

# 20 endpoints: 11 healthy, 5 slow (1500 ms), 2 returning 503, 2 on closed ports. The name says what is expected.
$rows = New-Object System.Collections.ArrayList
foreach ($i in 1..11) { [void]$rows.Add([pscustomobject]@{ Name = ('ok-{0:00}' -f $i);   Url = "http://127.0.0.1:$port/ok?n=$i" }) }
foreach ($i in 1..5)  { [void]$rows.Add([pscustomobject]@{ Name = ('slow-{0:00}' -f $i); Url = "http://127.0.0.1:$port/slow?n=$i" }) }
foreach ($i in 1..2)  { [void]$rows.Add([pscustomobject]@{ Name = ('fail-{0:00}' -f $i); Url = "http://127.0.0.1:$port/fail?n=$i" }) }
foreach ($i in 1..2)  { [void]$rows.Add([pscustomobject]@{ Name = ('down-{0:00}' -f $i); Url = ('http://127.0.0.1:{0}/healthz' -f ($port + 10 + $i)) }) }
$rows | Export-Csv -Path (Join-Path $lab 'endpoints.csv') -NoTypeInformation -Encoding UTF8
Copy-Item -Path (Join-Path $PSScriptRoot 'files\check-endpoints-template.ps1') -Destination (Join-Path $lab 'check-endpoints.ps1') -Force

# start the server (same PowerShell edition as this script) and wait until it answers
$pidFile = Join-Path $lab 'server.pid'
$server = Join-Path $PSScriptRoot 'files\Start-FakeBrewbase.ps1'
$exe = (Get-Process -Id $PID).Path
$serverArgs = @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', $server, '-Port', $port, '-PidFile', $pidFile)
Start-Process -FilePath $exe -ArgumentList $serverArgs -WindowStyle Hidden | Out-Null
$up = $false
foreach ($try in 1..40) {
    try { Invoke-WebRequest -Uri "http://127.0.0.1:$port/ok" -UseBasicParsing -TimeoutSec 2 | Out-Null; $up = $true; break } catch { Start-Sleep -Milliseconds 250 }
}
if (-not $up) { throw "The test server did not start on port $port. Set C07_LAB05_PORT to a free port and run setup again." }
Write-Host "Lab folder ready: $lab"
Write-Host "Test server running on http://127.0.0.1:$port/ (pid $(Get-Content $pidFile)); 20 endpoints in endpoints.csv"
Write-Host "Complete $(Join-Path $lab 'check-endpoints.ps1'), run it in each mode, then run check.ps1"
