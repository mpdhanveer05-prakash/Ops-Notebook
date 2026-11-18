# C07-L16 Scheduling and running unattended: reference solution

Verified on 2026-11-16 on Windows 11 with Windows PowerShell 5.1.26100.9711 as a standard user (PowerShell 7 was not available). The log-rotation line was not exercised in the run.

## `Sweep-StuckOrders.ps1`

```powershell
#Requires -Version 5.1
<#
.SYNOPSIS
    Cancels PENDING orders older than MaxAgeMinutes. Safe for unattended use.
.NOTES
    Exit codes: 0 nothing stuck, 1 stuck orders found (cancelled, or would be with -WhatIf), 3 another run active, 4 error.
#>
[CmdletBinding(SupportsShouldProcess)]
param(
    [Parameter(Mandatory)][string]$OrdersFile,
    [string]$WorkDir = (Join-Path ([IO.Path]::GetTempPath()) 'brewbase-sweep'),
    [ValidateRange(1, 1440)][int]$MaxAgeMinutes = 30,
    [ValidateRange(1, 365)][int]$KeepLogDays = 7,
    [ValidateRange(0, 600)][int]$HoldSeconds = 0
)
$ErrorActionPreference = 'Stop'
$runId = [guid]::NewGuid().ToString('N').Substring(0, 8)
$logDir = Join-Path $WorkDir 'logs'
$logFile = Join-Path $logDir ('sweep-{0:yyyyMMdd}.jsonl' -f (Get-Date))
$cancelCsv = Join-Path $WorkDir 'cancelled.csv'
$exitCode = 0
$lock = $null

function Write-SweepLog {
    param([string]$Level, [string]$Message, [hashtable]$Data = @{})
    $e = [ordered]@{ ts = (Get-Date).ToUniversalTime().ToString('o'); level = $Level; runId = $runId; message = $Message; data = $Data }
    [IO.File]::AppendAllText($logFile, ($e | ConvertTo-Json -Compress -Depth 4) + [Environment]::NewLine)
}

try {
    foreach ($d in $WorkDir, $logDir) { if (-not (Test-Path -LiteralPath $d)) { New-Item -ItemType Directory -Path $d -WhatIf:$false | Out-Null } }
    try { $lock = [IO.File]::Open((Join-Path $WorkDir 'sweep.lock'), 'OpenOrCreate', 'ReadWrite', 'None') }
    catch [IO.IOException] { Write-SweepLog -Level WARN -Message 'Another run holds the lock; exiting'; exit 3 }

    Write-SweepLog -Level INFO -Message 'Run started' -Data @{ maxAgeMinutes = $MaxAgeMinutes; whatIf = [bool]$WhatIfPreference }
    if ($HoldSeconds -gt 0) { Start-Sleep -Seconds $HoldSeconds }

    $orders = Get-Content -LiteralPath $OrdersFile -Raw | ConvertFrom-Json
    $now = Get-Date
    $stuck = @($orders | Where-Object { $_.status -eq 'PENDING' -and ($now - [datetime]$_.created_at).TotalMinutes -ge $MaxAgeMinutes })
    foreach ($o in $stuck) {
        if ($PSCmdlet.ShouldProcess("order $($o.id)", 'Cancel')) {
            Add-Content -LiteralPath $cancelCsv -Value ('{0},{1}' -f $o.id, (Get-Date).ToUniversalTime().ToString('o'))
            Write-SweepLog -Level INFO -Message 'Cancelled order' -Data @{ id = $o.id }
        }
        else {
            Write-SweepLog -Level INFO -Message 'Would cancel order' -Data @{ id = $o.id }
        }
    }
    Get-ChildItem -LiteralPath $logDir -Filter 'sweep-*.jsonl' | Where-Object { $_.LastWriteTime -lt (Get-Date).AddDays(-$KeepLogDays) } | Remove-Item -Force
    $exitCode = if ($stuck.Count -gt 0) { 1 } else { 0 }
    Write-SweepLog -Level INFO -Message 'Run finished' -Data @{ stuck = $stuck.Count; exitCode = $exitCode }
}
catch {
    $exitCode = 4
    try { Write-SweepLog -Level ERROR -Message 'Unexpected error' -Data @{ error = $_.Exception.Message } } catch { }
}
finally { if ($lock) { $lock.Dispose() } }
exit $exitCode
```

## Registration

```powershell
$exe = (Get-Command powershell.exe).Source        # or pwsh.exe where PowerShell 7 is installed
$a  = New-ScheduledTaskAction -Execute $exe -Argument "-NoProfile -NonInteractive -File `"$s`" -OrdersFile `"$o`" -WorkDir `"$w`""
$t  = New-ScheduledTaskTrigger -Daily -At 3:30am
$pr = New-ScheduledTaskPrincipal -UserId ([Security.Principal.WindowsIdentity]::GetCurrent().Name) -LogonType Interactive
$se = New-ScheduledTaskSettingsSet -MultipleInstances IgnoreNew -ExecutionTimeLimit (New-TimeSpan -Minutes 15)
Register-ScheduledTask -TaskName 'Sweep-StuckOrders' -TaskPath '\Brewbase\' -Action $a -Trigger $t -Principal $pr -Settings $se -Force
Start-ScheduledTask -TaskPath '\Brewbase\' -TaskName 'Sweep-StuckOrders'
```

## What the run showed

```text
--- -WhatIf (no CSV written)
What if: Performing the operation "Cancel" on target "order 1001".
What if: Performing the operation "Cancel" on target "order 1002".
exit=1        csv exists: False
--- real run
exit=1        cancelled.csv has 1001 and 1002
--- missing input file
exit=4        log: ERROR ... "Cannot find path '...nope.json' because it does not exist."
--- overlap (first copy with -HoldSeconds 10, second started 4 s later)
second exit=3     first exit=1
log: WARN ... "Another run holds the lock; exiting"
--- scheduled task started once
LastTaskResult : 1
NextRunTime    : 17-11-2026 03:30:00
```

## Marking notes

- **Unattended:** `-NoProfile -NonInteractive -File`, absolute paths (the task arguments carry full paths), no prompts.
- **Logging:** every line has `ts` (UTC ISO 8601), `level`, `runId`, `message`; start and end of run are logged.
- **Lock:** exclusive file handle opened with sharing `None`; exit 3 with a `WARN` for the second copy; released in `finally`.
- **Exit codes:** 0, 1, 3 and 4 as specified; errors are never 0 because `$ErrorActionPreference = 'Stop'` plus `catch` sets 4.
- **`-WhatIf`:** `SupportsShouldProcess` and `$PSCmdlet.ShouldProcess`. The `-WhatIf:$false` on `New-Item` matters: `-WhatIf` is inherited by every cmdlet in the script, and without it the first draft of this solution exited 4 under `-WhatIf` because it tried to "create" its own log folder. Accept any solution that handles this.
- **Task:** folder `\Brewbase\`, daily 03:30, `IgnoreNew`, 15-minute limit.
- **Rotation:** deletion by age of `sweep-*.jsonl`; accept `LastWriteTime` or the date in the name.
- **Known limitation to discuss:** the sample orders file is never updated, so every run "cancels" the same two orders again. A real sweeper calls the API (idempotently) and would find nothing on the second run; ask learners how they would make the CSV append idempotent.
