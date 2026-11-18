#Requires -Version 5.1
# C07-LAB16 cleanup: remove the task, stop the stub, delete the lab folder.
[CmdletBinding()]
param([string]$Root = (Join-Path ([IO.Path]::GetTempPath()) 'c07-lab16'))
Unregister-ScheduledTask -TaskPath '\BrewOpsLab\' -TaskName 'BrewOps-NightlyHealth' -Confirm:$false -ErrorAction SilentlyContinue
if (Test-Path -LiteralPath $Root) {
    New-Item -ItemType File -Force -Path "$Root\stub.stop" | Out-Null     # asks the stub to stop
    Start-Sleep -Seconds 2
    $pidFile = "$Root\stub.pid"
    if (Test-Path $pidFile) { Stop-Process -Id ([int](Get-Content $pidFile)) -Force -ErrorAction SilentlyContinue }
    Remove-Item -LiteralPath $Root -Recurse -Force
}
if (-not (Get-ScheduledTask -TaskName 'BrewOps-NightlyHealth' -ErrorAction SilentlyContinue) -and -not (Test-Path $Root)) { 'Cleaned: no task, no lab folder' } else { 'Something remains' }
