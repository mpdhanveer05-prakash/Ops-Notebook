#Requires -Version 5.1
# C07-LAB18 check (offline): static checks of the migrated script, then runs it against stand-in Az cmdlets.
# Prints PASS/FAIL lines; exits 1 on any failure. It never contacts Azure.
[CmdletBinding()]
param([string]$Root = (Join-Path ([IO.Path]::GetTempPath()) 'c07-lab18'))
$script:fail = 0
function Test-Check { param([string]$Name, [scriptblock]$Test)
    $ok = $false; $why = ''
    try { $r = & $Test; if ($r -eq $true) { $ok = $true } else { $why = "$r" } } catch { $why = $_.Exception.Message }
    if ($ok) { "PASS $Name" } else { "FAIL $Name $why"; $script:fail++ }
}
$prov = Join-Path $Root 'Provision.ps1'
$rem = Join-Path $Root 'Remove-Lab.ps1'
$sub = '0a1b2c3d-4e5f-4a6b-8c7d-9e0f1a2b3c4d'

$tokens = $null; $errs = $null; $ast = $null
if (Test-Path $prov) { $ast = [Management.Automation.Language.Parser]::ParseFile($prov, [ref]$tokens, [ref]$errs) }
$cmds = if ($ast) { @($ast.FindAll({ param($n) $n -is [Management.Automation.Language.CommandAst] }, $true)) } else { @() }
$names = @($cmds | ForEach-Object { $_.GetCommandName() } | Where-Object { $_ })
$text = if (Test-Path $prov) { Get-Content $prov -Raw } else { '' }

Test-Check 'Provision.ps1 exists and parses' { ($null -ne $ast) -and ($errs.Count -eq 0) }
Test-Check 'no AzureRM cmdlets remain' { $bad = @($names | Where-Object { $_ -match '(?i)AzureRm' }); if ($bad.Count -eq 0) { $true } else { "still uses: $($bad -join ', ')" } }
Test-Check 'no hard-coded subscription GUID' { $text -notmatch '[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}' -or ($text -match '(?s)<#.*?#>' -and (($text -replace '(?s)<#.*?#>', '') -notmatch '[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}')) }
Test-Check 'subscription comes from a mandatory parameter' { $text -match '(?s)\[Parameter\(Mandatory\)\][^\r\n]*\$SubscriptionId' }
Test-Check 'does not sign in itself (no Connect-AzAccount call)' { $names -notcontains 'Connect-AzAccount' }
Test-Check 'checks for an existing group before creating it' { $g = $names.IndexOf('Get-AzResourceGroup'); $n = $names.IndexOf('New-AzResourceGroup'); ($g -ge 0) -and ($n -gt $g) }
Test-Check 'checks for an existing storage account before creating it' { $g = $names.IndexOf('Get-AzStorageAccount'); $n = $names.IndexOf('New-AzStorageAccount'); ($g -ge 0) -and ($n -gt $g) }
Test-Check 'storage uses -SkuName, not -Type' { $c = $cmds | Where-Object { $_.GetCommandName() -eq 'New-AzStorageAccount' }; $p = @($c.CommandElements | Where-Object { $_ -is [Management.Automation.Language.CommandParameterAst] } | ForEach-Object { $_.ParameterName }); ($p -contains 'SkuName') -and ($p -notcontains 'Type') }
Test-Check 'both New-* calls pass -Tag' { $c = @($cmds | Where-Object { $_.GetCommandName() -in 'New-AzResourceGroup', 'New-AzStorageAccount' }); ($c.Count -eq 2) -and (-not ($c | Where-Object { -not (@($_.CommandElements | Where-Object { $_ -is [Management.Automation.Language.CommandParameterAst] } | ForEach-Object { $_.ParameterName }) -contains 'Tag') })) }
Test-Check 'supports -WhatIf (SupportsShouldProcess + ShouldProcess)' { ($text -match 'SupportsShouldProcess') -and ($text -match 'ShouldProcess\(') }

. (Join-Path $Root 'AzMock.ps1')
Reset-AzMock
Test-Check 'run 1 creates the group and the storage account with tags' {
    & $prov -SubscriptionId $sub | Out-Null
    $g = $global:AzMock.Groups['brewbase-lab-rg']; $s = @($global:AzMock.Storage.Values)
    ($g -and $g.Tags.app -eq 'brewbase') -and ($s.Count -eq 1) -and ($s[0].Tags.owner) -and ($s[0].Sku -eq 'Standard_LRS')
}
Test-Check 'run 2 creates nothing (idempotent)' {
    $before = $global:AzMock.Calls.Count
    & $prov -SubscriptionId $sub | Out-Null
    $new = @($global:AzMock.Calls | Select-Object -Skip $before | Where-Object { $_ -like 'New-*' })
    if ($new.Count -eq 0) { $true } else { "created again: $($new -join ', ')" }
}
Reset-AzMock
Test-Check '-WhatIf creates nothing' {
    & $prov -SubscriptionId $sub -WhatIf | Out-Null
    (-not $global:AzMock.Groups.Count) -and (-not $global:AzMock.Storage.Count)
}
Test-Check 'Remove-Lab.ps1 deletes the group and verifies nothing remains' {
    if (-not (Test-Path $rem)) { return 'Remove-Lab.ps1 not found' }
    Reset-AzMock
    & $prov -SubscriptionId $sub | Out-Null
    $out = & $rem 2>&1 | Out-String
    ($global:AzMock.Groups.Count -eq 0) -and ($global:AzMock.Storage.Count -eq 0) -and ($out -match 'Verified')
}
if ($script:fail) { "$script:fail check(s) failed"; exit 1 } else { 'All checks passed'; exit 0 }
