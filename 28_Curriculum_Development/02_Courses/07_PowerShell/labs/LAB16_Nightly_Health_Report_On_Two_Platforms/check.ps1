#Requires -Version 5.1
# C07-LAB16 check: prints PASS/FAIL lines, exits 1 if any check fails.
[CmdletBinding()]
param([string]$Root = (Join-Path ([IO.Path]::GetTempPath()) 'c07-lab16'))
$taskPath = '\BrewOpsLab\'; $taskName = 'BrewOps-NightlyHealth'
$script:fail = 0
function Test-Check { param([string]$Name, [scriptblock]$Test)
    $ok = $false; $why = ''
    try { $r = & $Test; if ($r -eq $true) { $ok = $true } else { $why = "$r" } } catch { $why = $_.Exception.Message }
    if ($ok) { "PASS $Name" } else { "FAIL $Name $why"; $script:fail++ }
}
$task = Get-ScheduledTask -TaskPath $taskPath -TaskName $taskName -ErrorAction SilentlyContinue
Test-Check 'task exists' { $null -ne $task }
Test-Check 'action uses -NoProfile -NonInteractive -File' { $a = $task.Actions[0].Arguments; ($a -match '-NoProfile') -and ($a -match '-NonInteractive') -and ($a -match '-File') }
Test-Check 'daily trigger at 02:00' { $t = $task.Triggers[0]; ($t.CimClass.CimClassName -eq 'MSFT_TaskDailyTrigger') -and ($t.StartBoundary -match 'T02:00:00') }
Test-Check 'overlap policy is IgnoreNew' { $task.Settings.MultipleInstances -eq 'IgnoreNew' }
Test-Check 'task has an execution time limit' { $task.Settings.ExecutionTimeLimit -match '^PT\d+M$' }
Test-Check 'last task result is 0' { $i = Get-ScheduledTaskInfo -TaskPath $taskPath -TaskName $taskName; if ($i.LastTaskResult -eq 0) { $true } else { "result $($i.LastTaskResult)" } }
$reports = @(Get-ChildItem "$Root\work\reports" -Filter 'health-*.json' -ErrorAction SilentlyContinue)
Test-Check 'a JSON report exists with status OK' { $reports.Count -ge 1 -and ((Get-Content $reports[0].FullName -Raw | ConvertFrom-Json).status -eq 'OK') }
$logs = @(Get-ChildItem "$Root\work\logs" -Filter 'brewops-*.jsonl' -ErrorAction SilentlyContinue)
Test-Check 'log file is valid JSON lines with runId' { $lines = Get-Content $logs[0].FullName; $lines.Count -ge 3 -and (-not ($lines | ForEach-Object { ($_ | ConvertFrom-Json).runId } | Where-Object { -not $_ })) }
Test-Check 'a transcript was written' { @(Get-ChildItem "$Root\work\transcripts" -Filter 'run-*.txt' -ErrorAction SilentlyContinue).Count -ge 1 }
Test-Check 'overlap run exited with 3 and logged it' {
    $o = Get-Content "$Root\overlap-result.txt" -ErrorAction Stop
    ($o -contains 'second-run-exit=3') -and ((Get-Content $logs[0].FullName | Out-String) -match 'Another run holds the lock')
}
Test-Check 'lock is released afterwards' { $s = [IO.File]::Open("$Root\work\health.lock", 'Open', 'ReadWrite', 'None'); $s.Dispose(); $true }
if ($script:fail) { "$script:fail check(s) failed"; exit 1 } else { 'All checks passed'; exit 0 }
