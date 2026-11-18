# C07-LAB07 check. Prints PASS or FAIL per check and exits 1 if any FAIL.
# Run from the lab folder:  powershell -NoProfile -ExecutionPolicy Bypass -File .\check.ps1
$lab   = if ($env:LAB_DIR) { $env:LAB_DIR } else { Join-Path $env:TEMP 'c07-lab07' }
$port  = if ($env:LAB_PORT) { [int]$env:LAB_PORT } else { 18770 }
$tools = Join-Path $lab 'BrewbaseTools.ps1'
$script:failed = 0
function Test-Check([string]$Name, [scriptblock]$Test) {
    $ok = $false
    try { $ok = [bool](& $Test) } catch { $ok = $false }
    if ($ok) { Write-Output "PASS $Name" } else { Write-Output "FAIL $Name"; $script:failed++ }
}

Test-Check 'BrewbaseTools.ps1 exists' { Test-Path $tools }
if (-not (Test-Path $tools)) { Write-Output 'FAIL cannot continue without the tools file'; exit 1 }
. $tools
. (Join-Path $lab 'lab-config.ps1')

Test-Check 'Test-BrewbaseHealth and Restart-BrewbaseService exist' { (Get-Command Test-BrewbaseHealth, Restart-BrewbaseService -ErrorAction Stop).Count -eq 2 }

# Parameter design
$cmd = Get-Command Test-BrewbaseHealth
Test-Check 'two parameter sets ByName and ByUrl, ByName is the default' { (($cmd.ParameterSets.Name | Sort-Object) -join ',') -eq 'ByName,ByUrl' -and $cmd.DefaultParameterSet -eq 'ByName' }
Test-Check '-Name accepts pipeline input' { $cmd.Parameters['Name'].Attributes.Where({ $_ -is [System.Management.Automation.ParameterAttribute] }).ValueFromPipeline -contains $true }
Test-Check '-Url accepts pipeline input by property name and alias Uri' { $a = $cmd.Parameters['Url']; ($a.Attributes.Where({ $_ -is [System.Management.Automation.ParameterAttribute] }).ValueFromPipelineByPropertyName -contains $true) -and ($a.Aliases -contains 'Uri') }
Test-Check '-TimeoutSec has a ValidateRange' { [bool]$cmd.Parameters['TimeoutSec'].Attributes.Where({ $_ -is [System.Management.Automation.ValidateRangeAttribute] }) }
Test-Check '-TimeoutSec 0 is rejected' { $t = $false; try { Test-BrewbaseHealth -Name orders-api -TimeoutSec 0 } catch { $t = $true }; $t }
Test-Check '-Url ftp://x is rejected' { $t = $false; try { Test-BrewbaseHealth -Url 'ftp://x' } catch { $t = $true }; $t }
Test-Check 'OutputType is declared' { [bool]$cmd.OutputType }

# Behaviour
$one = @(Test-BrewbaseHealth -Name orders-api)
Test-Check 'orders-api is Healthy with 200 and 200' { $one.Count -eq 1 -and $one[0].Healthy -and $one[0].LiveCode -eq 200 -and $one[0].ReadyCode -eq 200 }
Test-Check 'result type name is Brewbase.HealthResult' { $one[0].PSObject.TypeNames -contains 'Brewbase.HealthResult' }
Test-Check 'result has Service, Url, LiveCode, ReadyCode, Healthy, ElapsedMs' { $p = $one[0].PSObject.Properties.Name; ('Service', 'Url', 'LiveCode', 'ReadyCode', 'Healthy', 'ElapsedMs' | Where-Object { $p -notcontains $_ }).Count -eq 0 }
$many = @('orders-api', 'payments', 'ghost' | Test-BrewbaseHealth)
Test-Check 'pipeline of three names gives three results' { $many.Count -eq 3 }
Test-Check 'payments is live (200) but not ready (503), so not Healthy' { $r = $many | Where-Object Service -eq 'payments'; $r.LiveCode -eq 200 -and $r.ReadyCode -eq 503 -and -not $r.Healthy }
Test-Check 'ghost has null codes and is not Healthy' { $r = $many | Where-Object Service -eq 'ghost'; $null -eq $r.LiveCode -and $null -eq $r.ReadyCode -and -not $r.Healthy }
Test-Check 'objects with a Url property bind by property name' { $r = @([pscustomobject]@{ Url = "http://127.0.0.1:$port" } | Test-BrewbaseHealth); $r.Count -eq 1 -and $r[0].Healthy }
Test-Check 'an unknown service name is a terminating error' { $t = $false; try { Test-BrewbaseHealth -Name nope -ErrorAction Stop } catch { $t = $true }; $t }
Test-Check '-Verbose writes verbose records' { @(Test-BrewbaseHealth -Name orders-api -Verbose 4>&1 | Where-Object { $_ -is [System.Management.Automation.VerboseRecord] }).Count -ge 1 }

# ShouldProcess
$rc = Get-Command Restart-BrewbaseService
Test-Check 'Restart-BrewbaseService supports -WhatIf and -Confirm' { $rc.Parameters.ContainsKey('WhatIf') -and $rc.Parameters.ContainsKey('Confirm') }
Test-Check 'ConfirmImpact is High' { $rc.ScriptBlock.Attributes.Where({ $_ -is [System.Management.Automation.CmdletBindingAttribute] }).ConfirmImpact -eq 'High' }
$before = (Invoke-RestMethod "http://127.0.0.1:$port/admin/stats").restarts
$what = @(Restart-BrewbaseService -Name orders-api -WhatIf)
$mid = (Invoke-RestMethod "http://127.0.0.1:$port/admin/stats").restarts
Test-Check '-WhatIf changes nothing and returns nothing' { $what.Count -eq 0 -and $mid -eq $before }
$done = @(Restart-BrewbaseService -Name orders-api -Confirm:$false)
$after = (Invoke-RestMethod "http://127.0.0.1:$port/admin/stats").restarts
Test-Check '-Confirm:$false restarts exactly once and returns a result' { $done.Count -eq 1 -and $done[0].Restarted -and $after -eq ($before + 1) }

if ($script:failed -gt 0) { Write-Output "$($script:failed) check(s) failed."; exit 1 }
Write-Output 'All checks passed.'
