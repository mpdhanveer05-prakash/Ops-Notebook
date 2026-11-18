#Requires -Version 5.1
<#
.SYNOPSIS
    Nightly BrewOps health report. Safe to run unattended on Windows and Linux.
.DESCRIPTION
    Checks free disk space and the Brewbase orders-api /healthz endpoint, writes one JSON
    report and one JSON-lines log file, refuses to run twice at once, and ends with an exit
    code a scheduler can act on:
      0 healthy   1 warning   2 critical   3 another run is active   4 unexpected error
#>
[CmdletBinding()]
param(
    [string]$HealthUrl = 'http://localhost:3000/healthz',
    [string]$WorkDir = (Join-Path ([IO.Path]::GetTempPath()) 'brewops'),
    [ValidateRange(1, 90)][int]$MinFreePercent = 10,
    [ValidateRange(1, 365)][int]$KeepLogDays = 14,
    [ValidateRange(0, 600)][int]$HoldSeconds = 0   # lab hook: pretend the run is slow
)

$ErrorActionPreference = 'Stop'
$runId = [guid]::NewGuid().ToString('N').Substring(0, 8)
$logDir = Join-Path $WorkDir 'logs'
$reportDir = Join-Path $WorkDir 'reports'
$lockPath = Join-Path $WorkDir 'health.lock'
$logFile = Join-Path $logDir ('brewops-{0:yyyyMMdd}.jsonl' -f (Get-Date))
$exitCode = 0
$lock = $null

function Write-BrewLog {
    param([string]$Level, [string]$Message, [hashtable]$Data = @{})
    $entry = [ordered]@{
        ts      = (Get-Date).ToUniversalTime().ToString('o')
        level   = $Level
        runId   = $runId
        host    = [Environment]::MachineName
        message = $Message
        data    = $Data
    }
    $line = $entry | ConvertTo-Json -Compress -Depth 4
    [IO.File]::AppendAllText($logFile, $line + [Environment]::NewLine)
}

try {
    foreach ($d in $WorkDir, $logDir, $reportDir) {
        if (-not (Test-Path -LiteralPath $d)) { New-Item -ItemType Directory -Path $d | Out-Null }
    }

    # Exclusive lock: a second instance fails to open the file and exits with 3.
    try {
        $lock = [IO.File]::Open($lockPath, 'OpenOrCreate', 'ReadWrite', 'None')
    }
    catch [IO.IOException] {
        Write-BrewLog -Level 'WARN' -Message 'Another run holds the lock; exiting' -Data @{ lock = $lockPath }
        exit 3
    }

    Write-BrewLog -Level 'INFO' -Message 'Run started' -Data @{ psVersion = $PSVersionTable.PSVersion.ToString(); minFreePercent = $MinFreePercent }
    if ($HoldSeconds -gt 0) { Start-Sleep -Seconds $HoldSeconds }

    $checks = New-Object System.Collections.Generic.List[object]

    foreach ($drive in [IO.DriveInfo]::GetDrives() | Where-Object { $_.IsReady -and $_.DriveType -eq 'Fixed' }) {
        $freePct = [math]::Round(100 * $drive.AvailableFreeSpace / $drive.TotalSize, 1)
        $state = if ($freePct -lt $MinFreePercent) { 'Critical' } elseif ($freePct -lt (2 * $MinFreePercent)) { 'Warning' } else { 'OK' }
        $checks.Add([pscustomobject]@{ name = "disk:$($drive.Name)"; state = $state; detail = "$freePct percent free" })
    }

    try {
        $resp = Invoke-WebRequest -Uri $HealthUrl -UseBasicParsing -TimeoutSec 5
        $state = if ($resp.StatusCode -eq 200) { 'OK' } else { 'Critical' }
        $checks.Add([pscustomobject]@{ name = 'orders-api'; state = $state; detail = "HTTP $($resp.StatusCode)" })
    }
    catch {
        $checks.Add([pscustomobject]@{ name = 'orders-api'; state = 'Critical'; detail = $_.Exception.Message })
    }

    $overall = if ($checks.state -contains 'Critical') { 'Critical' } elseif ($checks.state -contains 'Warning') { 'Warning' } else { 'OK' }
    $report = [ordered]@{
        schemaVersion = 1
        runId         = $runId
        host          = [Environment]::MachineName
        generatedUtc  = (Get-Date).ToUniversalTime().ToString('o')
        status        = $overall
        checks        = $checks
    }
    $reportPath = Join-Path $reportDir ('health-{0:yyyyMMdd-HHmmss}-{1}.json' -f (Get-Date), $runId)
    $report | ConvertTo-Json -Depth 4 | Set-Content -LiteralPath $reportPath -Encoding UTF8
    Write-BrewLog -Level 'INFO' -Message 'Report written' -Data @{ path = $reportPath; status = $overall }

    # Rotation: delete log files older than KeepLogDays.
    Get-ChildItem -LiteralPath $logDir -Filter 'brewops-*.jsonl' |
        Where-Object { $_.LastWriteTime -lt (Get-Date).AddDays(-$KeepLogDays) } |
        ForEach-Object { Remove-Item -LiteralPath $_.FullName; Write-BrewLog -Level 'INFO' -Message 'Rotated log' -Data @{ file = $_.Name } }

    $exitCode = switch ($overall) { 'OK' { 0 } 'Warning' { 1 } default { 2 } }
    Write-BrewLog -Level 'INFO' -Message 'Run finished' -Data @{ status = $overall; exitCode = $exitCode }
}
catch {
    $exitCode = 4
    try { Write-BrewLog -Level 'ERROR' -Message 'Unexpected error' -Data @{ error = $_.Exception.Message } } catch { }
}
finally {
    if ($lock) { $lock.Dispose() }
}
exit $exitCode
