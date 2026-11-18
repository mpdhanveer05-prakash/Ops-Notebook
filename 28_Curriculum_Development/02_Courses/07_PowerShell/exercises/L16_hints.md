# C07-L16 Scheduling and running unattended: assignment hints

Open one hint at a time, only after a real attempt.

<details>
<summary>Hint 1: start from the lab's reference script</summary>

`BrewOpsHealth.ps1` in the lab's `files` folder already has the pattern: `$ErrorActionPreference = 'Stop'`, a `Write-...Log` function that appends one compact JSON line, an exclusive lock with `[IO.File]::Open(..., 'None')`, `try/catch/finally`, and a single `exit $exitCode` at the end. Copy the pattern; change names, checks and exit codes.
</details>

<details>
<summary>Hint 2: -WhatIf and ShouldProcess</summary>

Add `[CmdletBinding(SupportsShouldProcess)]` above `param(...)` and wrap the one action that changes something (appending to the CSV) in `if ($PSCmdlet.ShouldProcess("order $($o.id)", 'Cancel')) { ... } else { log "Would cancel" }`. Careful: `-WhatIf` also applies to every other cmdlet inside the script that supports it, including `New-Item` for your log folder. If your first `-WhatIf` run exits with code 4, that is why: add `-WhatIf:$false` to the commands that must always run.
</details>

<details>
<summary>Hint 3: the exit code</summary>

Do not call `exit` in the middle of the work (except for the lock case, before anything needs cleaning up). Set `$exitCode` (0 or 1), let the `finally` block release the lock, and put `exit $exitCode` after the `try/catch/finally`. In `catch`, set 4.
</details>

<details>
<summary>Hint 4: testing the overlap</summary>

Add a hidden parameter `-HoldSeconds` that sleeps while the lock is held. Start one copy with `Start-Process powershell.exe -ArgumentList ... -HoldSeconds 10`, wait three seconds, run a second copy in the foreground and read `$LASTEXITCODE`: it should be 3.
</details>

<details>
<summary>Hint 5: registering and checking the task</summary>

Use `New-ScheduledTaskAction -Execute (Get-Command powershell.exe).Source -Argument '-NoProfile -NonInteractive -File "<full path>" -OrdersFile "<full path>" -WorkDir "<full path>"'`, `New-ScheduledTaskTrigger -Daily -At 3:30am`, a principal for the current user with `-LogonType Interactive`, and `New-ScheduledTaskSettingsSet -MultipleInstances IgnoreNew -ExecutionTimeLimit (New-TimeSpan -Minutes 15)`. After `Start-ScheduledTask`, wait 20 to 30 seconds (Windows PowerShell start-up is slow) and read `Get-ScheduledTaskInfo ... | Select-Object LastTaskResult`. If you ran the script by hand first, the sample orders are still "stuck", so the task should again return 1.
</details>

<details>
<summary>Hint 6: log rotation</summary>

`Get-ChildItem $logDir -Filter 'sweep-*.jsonl' | Where-Object LastWriteTime -lt (Get-Date).AddDays(-$KeepLogDays) | Remove-Item`. To test it, create a file named `sweep-20200101.jsonl` and set its `LastWriteTime` to ten days ago, then run the script and check the file is gone.
</details>
