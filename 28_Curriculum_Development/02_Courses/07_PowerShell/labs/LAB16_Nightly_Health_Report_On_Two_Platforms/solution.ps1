#Requires -Version 5.1
# C07-LAB16 reference solution (Windows half): register the task, run it, simulate an overlap.
[CmdletBinding()]
param([string]$Root = (Join-Path ([IO.Path]::GetTempPath()) 'c07-lab16'), [int]$Port = 3000)
$ErrorActionPreference = 'Stop'
$taskPath = '\BrewOpsLab\'
$taskName = 'BrewOps-NightlyHealth'
$exe = (Get-Command pwsh -ErrorAction SilentlyContinue).Source
if (-not $exe) { $exe = (Get-Command powershell.exe).Source }
$workDir = "$Root\work"
$arg = '-NoProfile -NonInteractive -File "{0}\bin\Invoke-BrewOpsScheduled.ps1" -ScriptPath "{0}\bin\BrewOpsHealth.ps1" -WorkDir "{1}" -HealthUrl "http://localhost:{2}/healthz"' -f $Root, $workDir, $Port

$action    = New-ScheduledTaskAction -Execute $exe -Argument $arg
$trigger   = New-ScheduledTaskTrigger -Daily -At 2:00am
$me        = [Security.Principal.WindowsIdentity]::GetCurrent().Name
$principal = New-ScheduledTaskPrincipal -UserId $me -LogonType Interactive -RunLevel Limited
$settings  = New-ScheduledTaskSettingsSet -MultipleInstances IgnoreNew -ExecutionTimeLimit (New-TimeSpan -Minutes 30) -StartWhenAvailable

Register-ScheduledTask -TaskName $taskName -TaskPath $taskPath -Action $action -Trigger $trigger `
    -Principal $principal -Settings $settings -Description 'C07-LAB16 nightly health report' -Force | Out-Null

# Trigger once by hand and wait for it to finish
Start-ScheduledTask -TaskPath $taskPath -TaskName $taskName
$deadline = (Get-Date).AddSeconds(60)
do { Start-Sleep -Seconds 2; $t = Get-ScheduledTask -TaskPath $taskPath -TaskName $taskName } while ($t.State -eq 'Running' -and (Get-Date) -lt $deadline)

# Overlap: hold the lock for 12 seconds in the background, run a second copy meanwhile
$script = "$Root\bin\BrewOpsHealth.ps1"
$ps = (Get-Command powershell.exe).Source
$first = Start-Process $ps -ArgumentList '-NoProfile', '-NonInteractive', '-File', "`"$script`"", '-WorkDir', "`"$workDir`"", '-HealthUrl', "http://localhost:$Port/healthz", '-HoldSeconds', 12 -PassThru -WindowStyle Hidden
Start-Sleep -Seconds 4
& $ps -NoProfile -NonInteractive -File $script -WorkDir $workDir -HealthUrl "http://localhost:$Port/healthz"
$second = $LASTEXITCODE
$first.WaitForExit()
"second-run-exit=$second`nfirst-run-exit=$($first.ExitCode)" | Set-Content "$Root\overlap-result.txt"
"Overlap test: second run exit code $second (expected 3), first run exit code $($first.ExitCode)"
