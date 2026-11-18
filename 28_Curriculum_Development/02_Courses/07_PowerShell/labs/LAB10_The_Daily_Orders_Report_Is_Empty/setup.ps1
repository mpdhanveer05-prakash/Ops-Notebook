# C07-LAB10 setup: starts a local mock orders-api and installs the broken report script. Windows PowerShell 5.1 or 7.
# Offline: the mock listens on 127.0.0.1 only (default port 18780, LAB_PORT moves it). No admin rights, no network.
$ErrorActionPreference = 'Stop'
$lab  = if ($env:LAB_DIR) { $env:LAB_DIR } else { Join-Path $env:TEMP 'c07-lab10' }
$port = if ($env:LAB_PORT) { [int]$env:LAB_PORT } else { 18780 }
if (-not $lab.EndsWith('c07-lab10')) { throw "LAB_DIR must end in c07-lab10 (cleanup.ps1 relies on it): $lab" }
New-Item -ItemType Directory -Path $lab -Force | Out-Null
Copy-Item (Join-Path $PSScriptRoot 'files\MockOrdersApi.ps1') $lab -Force
Copy-Item (Join-Path $PSScriptRoot 'files\Get-DailyReport.broken.ps1') (Join-Path $lab 'Get-DailyReport.ps1') -Force

$pidFile = Join-Path $lab 'mock.pid'
if (-not (Test-Path $pidFile)) {
    $psi = New-Object System.Diagnostics.ProcessStartInfo
    $psi.FileName = (Get-Process -Id $PID).Path
    $psi.Arguments = "-NoProfile -ExecutionPolicy Bypass -File `"$(Join-Path $lab 'MockOrdersApi.ps1')`" -Port $port"
    $psi.UseShellExecute = $true      # keeps the hidden server from inheriting this console's handles
    $psi.WindowStyle = 'Hidden'
    $proc = [System.Diagnostics.Process]::Start($psi)
    Set-Content -LiteralPath $pidFile -Value $proc.Id
}
$up = $false
for ($i = 0; $i -lt 60 -and -not $up; $i++) {
    try { Invoke-RestMethod "http://127.0.0.1:$port/_log" -TimeoutSec 2 | Out-Null; $up = $true } catch { Start-Sleep -Milliseconds 250 }
}
if (-not $up) { throw "The mock orders-api did not start on port $port." }
Write-Output "Lab folder: $lab"
Write-Output "Mock orders-api on http://127.0.0.1:$port (token: lab-token-not-a-secret)"
Write-Output 'Broken script installed as Get-DailyReport.ps1. Setup complete.'
