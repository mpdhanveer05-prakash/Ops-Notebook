#Requires -Version 5.1
# C07-LAB16 setup: create the lab folder, copy the files, start the stub orders-api on port 3000.
[CmdletBinding()]
param([string]$Root = (Join-Path ([IO.Path]::GetTempPath()) 'c07-lab16'), [int]$Port = 3000)
$ErrorActionPreference = 'Stop'
New-Item -ItemType Directory -Force -Path $Root, "$Root\bin" | Out-Null
foreach ($f in 'BrewOpsHealth.ps1', 'Invoke-BrewOpsScheduled.ps1', 'Start-StubApi.ps1') {
    Copy-Item -LiteralPath (Join-Path $PSScriptRoot "files\$f") -Destination "$Root\bin\$f" -Force
}
$stop = "$Root\stub.stop"
Remove-Item -LiteralPath $stop -ErrorAction SilentlyContinue
$exe = (Get-Command powershell.exe).Source
$p = Start-Process $exe -ArgumentList '-NoProfile', '-NonInteractive', '-File', "`"$Root\bin\Start-StubApi.ps1`"", '-Port', $Port, '-StopFile', "`"$stop`"" -WindowStyle Hidden -PassThru
$p.Id | Set-Content "$Root\stub.pid"
$r = $null
for ($i = 0; $i -lt 15 -and -not $r; $i++) {
    Start-Sleep -Seconds 1
    try { $r = Invoke-WebRequest "http://localhost:$Port/healthz" -UseBasicParsing -TimeoutSec 5 } catch { }
}
if (-not $r) { throw "Stub orders-api did not start on port $Port (is the port in use?)" }
"Stub orders-api answers HTTP $($r.StatusCode) on port $Port"
"Lab folder: $Root"

# Assignment starter: the sweeper script and a sample orders file (two stuck, one recent, one done)
New-Item -ItemType Directory -Force -Path "$Root\assignment" | Out-Null
Copy-Item -LiteralPath (Join-Path $PSScriptRoot 'files\assignment\Sweep-StuckOrders.ps1') -Destination "$Root\assignment\Sweep-StuckOrders.ps1" -Force
$now = Get-Date
@(
    @{ id = 1001; status = 'PENDING';   created_at = $now.AddMinutes(-95).ToString('o') },
    @{ id = 1002; status = 'PENDING';   created_at = $now.AddMinutes(-31).ToString('o') },
    @{ id = 1003; status = 'PENDING';   created_at = $now.AddMinutes(-5).ToString('o') },
    @{ id = 1004; status = 'CONFIRMED'; created_at = $now.AddMinutes(-200).ToString('o') }
) | ConvertTo-Json | Set-Content -Path "$Root\assignment\orders.json" -Encoding UTF8
"Assignment files in $Root\assignment"
