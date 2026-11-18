# C07-LAB05 reference solution: writes check-endpoints.ps1 and runs it (Sequential; Parallel too when this is PowerShell 7).
$ErrorActionPreference = 'Stop'
$lab = if ($env:LAB_DIR) { $env:LAB_DIR } else { Join-Path ([IO.Path]::GetTempPath()) 'c07-lab05' }
$code = @'
[CmdletBinding()]
param(
    [ValidateSet('Sequential', 'Parallel')][string]$Mode = 'Sequential',
    [string]$Path,
    [int]$ThrottleLimit = 10
)
$ErrorActionPreference = 'Stop'
# $PSScriptRoot is empty inside a param() default in Windows PowerShell 5.1, so set the default here
if (-not $Path) { $Path = Join-Path $PSScriptRoot 'endpoints.csv' }

# One check, as a script block so that both modes use exactly the same code.
$checkOne = {
    param($row)
    Add-Type -AssemblyName System.Net.Http      # needed in Windows PowerShell 5.1; harmless in PowerShell 7
    $client = New-Object System.Net.Http.HttpClient
    $client.Timeout = [TimeSpan]::FromSeconds(5)
    $watch = [Diagnostics.Stopwatch]::StartNew()
    $status = 0
    try { $status = [int]$client.GetAsync($row.Url).Result.StatusCode }
    catch { $status = 0 }          # nothing answered: connection refused or timeout
    finally { $client.Dispose() }
    $watch.Stop()
    $ms = [int]$watch.ElapsedMilliseconds
    $class = switch ($status) {
        200     { if ($ms -ge 1000) { 'slow' } else { 'healthy' } }
        default { 'failed' }
    }
    [pscustomobject]@{ Name = $row.Name; Url = $row.Url; StatusCode = $status; ElapsedMs = $ms; Class = $class }
}

$rows = @(Import-Csv -Path $Path)
$clock = [Diagnostics.Stopwatch]::StartNew()
if ($Mode -eq 'Parallel') {
    if ($PSVersionTable.PSVersion.Major -lt 7) { throw 'ForEach-Object -Parallel needs PowerShell 7 or later.' }
    # Parallel runspaces do not share variables: pass the script block text in with $using:
    $text = $checkOne.ToString()
    $results = $rows | ForEach-Object -ThrottleLimit $ThrottleLimit -Parallel {
        $block = [scriptblock]::Create($using:text)
        & $block $_
    }
    # -Parallel returns results as they finish: restore the input order
    $order = @{}; $n = 0; foreach ($r in $rows) { $order[$r.Name] = $n++ }
    $results = @($results | Sort-Object { $order[$_.Name] })
}
else {
    $results = foreach ($row in $rows) { & $checkOne $row }
}
$clock.Stop()

$results | Export-Csv -Path (Join-Path $PSScriptRoot "results-$Mode.csv") -NoTypeInformation -Encoding UTF8
$summary = [pscustomobject]@{
    Mode         = $Mode
    Total        = @($results).Count
    Healthy      = @($results | Where-Object Class -eq 'healthy').Count
    Slow         = @($results | Where-Object Class -eq 'slow').Count
    Failed       = @($results | Where-Object Class -eq 'failed').Count
    TotalSeconds = [math]::Round($clock.Elapsed.TotalSeconds, 2)
}
$summary | ConvertTo-Json | Set-Content -Path (Join-Path $PSScriptRoot "summary-$Mode.json") -Encoding UTF8
$summary | Format-List
'@
Set-Content -Path (Join-Path $lab 'check-endpoints.ps1') -Value $code -Encoding UTF8
$exe = (Get-Process -Id $PID).Path
& $exe -NoProfile -ExecutionPolicy Bypass -File (Join-Path $lab 'check-endpoints.ps1') -Mode Sequential
if ($PSVersionTable.PSVersion.Major -ge 7) {
    & $exe -NoProfile -ExecutionPolicy Bypass -File (Join-Path $lab 'check-endpoints.ps1') -Mode Parallel
} else {
    Write-Host 'SKIP Parallel mode: this is Windows PowerShell 5.1 (ForEach-Object -Parallel needs PowerShell 7).'
}
