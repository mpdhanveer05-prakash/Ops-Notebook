# C07-LAB06 check. Prints PASS or FAIL per check and exits 1 if any FAIL. Run:  powershell -File check.ps1
$lab    = if ($env:LAB_DIR) { $env:LAB_DIR } else { Join-Path $env:TEMP 'c07-lab06' }
$script = Join-Path $lab 'Get-EndpointStatus.ps1'
$csv    = Join-Path $lab 'endpoints.csv'
$failed = 0
function Test-Check([string]$Name, [scriptblock]$Test) {
    $ok = $false
    try { $ok = [bool](& $Test) } catch { $ok = $false }
    if ($ok) { Write-Output "PASS $Name" } else { Write-Output "FAIL $Name"; $script:failed++ }
}

Test-Check 'script file exists' { Test-Path $script }
if (-not (Test-Path $script)) { Write-Output 'FAIL cannot continue without the script'; exit 1 }

$res = @(& $script -Path $csv)
Test-Check 'returns 5 objects' { $res.Count -eq 5 }
Test-Check 'objects, not formatted text' { ($res | Where-Object { $_ -isnot [string] -and $_.GetType().Namespace -notlike 'Microsoft.PowerShell.Commands.Internal.Format*' }).Count -eq 5 }
Test-Check 'objects have Name, StatusCode, ElapsedMs, State' { $p = $res[0].PSObject.Properties.Name; ('Name','StatusCode','ElapsedMs','State' | Where-Object { $p -notcontains $_ }).Count -eq 0 }
Test-Check 'health is Healthy with 200' { $r = $res | Where-Object Name -eq 'health'; $r.State -eq 'Healthy' -and $r.StatusCode -eq 200 }
Test-Check 'slow-report is Slow with 200' { $r = $res | Where-Object Name -eq 'slow-report'; $r.State -eq 'Slow' -and $r.StatusCode -eq 200 }
Test-Check 'missing is Failed with 404' { $r = $res | Where-Object Name -eq 'missing'; $r.State -eq 'Failed' -and $r.StatusCode -eq 404 }
Test-Check 'overloaded is Failed with 503' { $r = $res | Where-Object Name -eq 'overloaded'; $r.State -eq 'Failed' -and $r.StatusCode -eq 503 }
Test-Check 'refused connection is Failed with no status' { $r = $res | Where-Object Name -eq 'nothing-listening'; $r.State -eq 'Failed' -and $null -eq $r.StatusCode }
Test-Check '-FailedOnly returns 3' { @(& $script -Path $csv -FailedOnly).Count -eq 3 }
Test-Check '-SlowMs 3000 makes slow-report Healthy' { (@(& $script -Path $csv -SlowMs 3000) | Where-Object Name -eq 'slow-report').State -eq 'Healthy' }
Test-Check 'Get-Help shows at least 2 examples' { @((Get-Help $script -Full).examples.example).Count -ge 2 }
Test-Check 'help describes every parameter' { @((Get-Help $script -Full).parameters.parameter | Where-Object { -not $_.description }).Count -eq 0 }
Test-Check '-Verbose writes to the verbose stream' { $v = & $script -Path $csv -Verbose 4>&1 | Where-Object { $_ -is [System.Management.Automation.VerboseRecord] }; @($v).Count -ge 5 }
Test-Check 'missing file is rejected by validation' { $threw = $false; try { & $script -Path (Join-Path $lab 'nope.csv') } catch { $threw = $true }; $threw }

if ($failed -gt 0) { Write-Output "$failed check(s) failed."; exit 1 }
Write-Output 'All checks passed.'
