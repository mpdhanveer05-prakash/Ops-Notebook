# C07-LAB05 cleanup. Stops the test server (if running) and removes the working folder.
$lab = if ($env:LAB_DIR) { $env:LAB_DIR } else { Join-Path ([IO.Path]::GetTempPath()) 'c07-lab05' }
if ((Split-Path $lab -Leaf) -notlike '*c07-lab05') { throw "Refusing to delete $lab" }
$port = if ($env:C07_LAB05_PORT) { [int]$env:C07_LAB05_PORT } else { 18080 }
$pidFile = Join-Path $lab 'server.pid'
try { Invoke-WebRequest -Uri "http://127.0.0.1:$port/__stop" -UseBasicParsing -TimeoutSec 3 | Out-Null } catch { }
Start-Sleep -Milliseconds 500
if (Test-Path $pidFile) {
    $serverPid = [int](Get-Content $pidFile)
    $p = Get-Process -Id $serverPid -ErrorAction SilentlyContinue
    if ($p -and $p.ProcessName -match 'powershell|pwsh') { Stop-Process -Id $serverPid -Force; Write-Host "Stopped test server (pid $serverPid)" }
}
if (Test-Path $lab) { Remove-Item -LiteralPath $lab -Recurse -Force; Write-Host "Removed $lab" } else { Write-Host 'Nothing to clean' }
