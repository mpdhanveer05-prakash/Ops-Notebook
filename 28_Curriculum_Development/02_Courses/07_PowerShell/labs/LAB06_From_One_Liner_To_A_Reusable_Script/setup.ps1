# C07-LAB06 setup. Windows PowerShell 5.1 or PowerShell 7. No admin rights, no network beyond 127.0.0.1.
$ErrorActionPreference = 'Stop'
$lab  = if ($env:LAB_DIR) { $env:LAB_DIR } else { Join-Path $env:TEMP 'c07-lab06' }
$port = if ($env:LAB_PORT) { [int]$env:LAB_PORT } else { 18765 }
if (-not $lab.EndsWith('c07-lab06')) { throw "LAB_DIR must end in c07-lab06 (cleanup.ps1 relies on it): $lab" }
New-Item -ItemType Directory -Path $lab -Force | Out-Null
Copy-Item (Join-Path $PSScriptRoot 'files\oneliner.ps1') $lab -Force
Copy-Item (Join-Path $PSScriptRoot 'files\MockServer.ps1') $lab -Force

$csv = @(
    'name,url'
    "health,http://127.0.0.1:$port/healthz"
    "slow-report,http://127.0.0.1:$port/slow"
    "missing,http://127.0.0.1:$port/missing"
    "overloaded,http://127.0.0.1:$port/boom"
    "nothing-listening,http://127.0.0.1:1/healthz"
)
Set-Content -LiteralPath (Join-Path $lab 'endpoints.csv') -Value $csv -Encoding UTF8

$pidFile = Join-Path $lab 'server.pid'
if (-not (Test-Path $pidFile)) {
    $exe = (Get-Process -Id $PID).Path
    # UseShellExecute keeps the hidden server from inheriting this console's output handles.
    $psi = New-Object System.Diagnostics.ProcessStartInfo
    $psi.FileName = $exe
    $psi.Arguments = "-NoProfile -ExecutionPolicy Bypass -File `"$(Join-Path $lab 'MockServer.ps1')`" -Port $port"
    $psi.UseShellExecute = $true
    $psi.WindowStyle = 'Hidden'
    $p = [System.Diagnostics.Process]::Start($psi)
    Set-Content -LiteralPath $pidFile -Value $p.Id
    for ($i = 0; $i -lt 40; $i++) {
        try { Invoke-WebRequest "http://127.0.0.1:$port/healthz" -UseBasicParsing -TimeoutSec 2 | Out-Null; break } catch { Start-Sleep -Milliseconds 250 }
    }
}
Write-Output "Lab folder: $lab"
Write-Output "Mock server: http://127.0.0.1:$port (pid $(Get-Content $pidFile))"
Write-Output 'Setup complete.'
