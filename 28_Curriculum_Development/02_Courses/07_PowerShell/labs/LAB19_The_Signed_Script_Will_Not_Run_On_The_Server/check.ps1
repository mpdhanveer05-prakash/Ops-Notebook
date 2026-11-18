#Requires -Version 5.1
# C07-LAB19 check: prints PASS/FAIL lines, exits 1 on any failure. Needs no administrator rights and changes nothing.
[CmdletBinding()]
param([string]$Root = (Join-Path ([IO.Path]::GetTempPath()) 'c07-lab19'))
$script:fail = 0
function Test-Check { param([string]$Name, [scriptblock]$Test)
    $ok = $false; $why = ''
    try { $r = & $Test; if ($r -eq $true) { $ok = $true } else { $why = "$r" } } catch { $why = $_.Exception.Message }
    if ($ok) { "PASS $Name" } else { "FAIL $Name $why"; $script:fail++ }
}
function Get-Sig([string]$n) { Get-AuthenticodeSignature -LiteralPath (Join-Path $Root $n) }
function Test-Run([string]$n, [string]$policy) {
    $null = & powershell.exe -NoProfile -ExecutionPolicy $policy -File (Join-Path $Root $n) 2>&1
    if ($LASTEXITCODE -eq 0) { $true } else { "exit $LASTEXITCODE under $policy" }
}
if (-not (Test-Path -LiteralPath (Join-Path $Root 'lab-cert.txt'))) { 'FAIL lab folder missing (run setup.ps1)'; exit 1 }
$thumb = (Get-Content -LiteralPath (Join-Path $Root 'lab-cert.txt')).Trim()

Test-Check 'Get-BrewHealth.ps1 signature is intact' { $s = (Get-Sig 'Get-BrewHealth.ps1').Status; if ($s -in 'Valid', 'UnknownError') { $true } else { "status $s" } }
Test-Check 'Rotate-Logs.ps1 signature is intact (re-signed after review)' { $s = (Get-Sig 'Rotate-Logs.ps1').Status; if ($s -in 'Valid', 'UnknownError') { $true } else { "status $s" } }
Test-Check 'Import-Menu.ps1 has no Mark of the Web' { -not (Get-Item -LiteralPath (Join-Path $Root 'Import-Menu.ps1') -Stream * | Where-Object Stream -eq 'Zone.Identifier') }
Test-Check 'no machine-wide or user-wide Bypass/Unrestricted policy' {
    $bad = @(Get-ExecutionPolicy -List | Where-Object { $_.Scope -in 'LocalMachine', 'CurrentUser', 'MachinePolicy', 'UserPolicy' -and $_.ExecutionPolicy -in 'Bypass', 'Unrestricted' })
    if ($bad.Count -eq 0) { $true } else { "found $($bad[0].Scope)=$($bad[0].ExecutionPolicy)" }
}
Test-Check 'lab certificate is trusted (CurrentUser TrustedPublisher and Root)' {
    $tp = Test-Path "Cert:\CurrentUser\TrustedPublisher\$thumb"; $rt = Test-Path "Cert:\CurrentUser\Root\$thumb"
    if ($tp -and $rt) { $true } else { "TrustedPublisher=$tp Root=$rt (README step 7: needs your explicit consent in a Windows dialog)" }
}
Test-Check 'Get-BrewHealth.ps1 runs under AllSigned' { Test-Run 'Get-BrewHealth.ps1' 'AllSigned' }
Test-Check 'Rotate-Logs.ps1 runs under AllSigned' { Test-Run 'Rotate-Logs.ps1' 'AllSigned' }
Test-Check 'Import-Menu.ps1 runs under RemoteSigned' { Test-Run 'Import-Menu.ps1' 'RemoteSigned' }
Test-Check 'a transcript of a successful run exists' {
    $t = @(Get-ChildItem -LiteralPath (Join-Path $Root 'transcripts') -Filter *.txt -ErrorAction SilentlyContinue | Where-Object { (Get-Content -LiteralPath $_.FullName -Raw) -match 'Import-Menu|Get-BrewHealth' })
    if ($t.Count -gt 0) { $true } else { 'no transcript under transcripts\ mentions a lab script' }
}
if ($script:fail -gt 0) { "$script:fail check(s) failed"; exit 1 } else { 'All checks passed'; exit 0 }
