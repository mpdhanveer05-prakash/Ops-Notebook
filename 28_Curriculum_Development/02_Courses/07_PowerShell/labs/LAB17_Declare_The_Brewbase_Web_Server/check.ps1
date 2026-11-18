#Requires -Version 5.1
# C07-LAB17 check: PASS/FAIL lines; exits 1 on any failure.
[CmdletBinding()]
param([string]$Root = (Join-Path ([IO.Path]::GetTempPath()) 'c07-lab17'))
$script:fail = 0
function Test-Check { param([string]$Name, [scriptblock]$Test)
    $ok = $false; $why = ''
    try { $r = & $Test; if ($r -eq $true) { $ok = $true } else { $why = "$r" } } catch { $why = $_.Exception.Message }
    if ($ok) { "PASS $Name" } else { "FAIL $Name $why"; $script:fail++ }
}
$mof = Join-Path $Root 'mof\localhost.mof'
Test-Check 'MOF exists' { Test-Path $mof }
$text = if (Test-Path $mof) { Get-Content $mof -Raw } else { '' }
Test-Check 'MOF declares IIS, folder, page and site' { ($text -match '\[WindowsFeature\]IIS') -and ($text -match '\[File\]SiteFolder') -and ($text -match '\[File\]IndexPage') -and ($text -match '\[Script\]BrewbaseSite') }
Test-Check 'MOF orders the page after the folder (DependsOn)' { $text -match '(?s)\[File\]IndexPage.*?DependsOn.*?\[File\]SiteFolder' }
$conv = Join-Path $Root 'convergence.txt'
Test-Check 'convergence log exists' { Test-Path $conv }
$c = if (Test-Path $conv) { Get-Content $conv } else { @() }
Test-Check 'drift is detected then repaired (False, True, True, False, True)' {
    $v = @($c | ForEach-Object { ($_ -split 'Test = ')[1] })
    ($v -join ',') -eq 'False,True,True,False,True'
}
Test-Check 'demo left no registry key behind' { -not (Test-Path 'HKCU:\Software\C07Lab') }
if ($script:fail) { "$script:fail check(s) failed"; exit 1 } else { 'All checks passed'; exit 0 }
