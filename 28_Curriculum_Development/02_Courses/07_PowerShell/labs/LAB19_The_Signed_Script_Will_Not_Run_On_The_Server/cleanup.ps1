#Requires -Version 5.1
# C07-LAB19 cleanup: removes the lab folder and the lab certificate from CurrentUser\My and CurrentUser\TrustedPublisher.
# Removing it from CurrentUser\Root shows a Windows dialog (or use certmgr.msc); this script only reminds you.
[CmdletBinding()]
param([string]$Root = (Join-Path ([IO.Path]::GetTempPath()) 'c07-lab19'))
$thumbFile = Join-Path $Root 'lab-cert.txt'
if (Test-Path -LiteralPath $thumbFile) {
    $thumb = (Get-Content -LiteralPath $thumbFile).Trim()
    foreach ($s in 'My', 'TrustedPublisher') { Remove-Item "Cert:\CurrentUser\$s\$thumb" -ErrorAction SilentlyContinue }
    if (Test-Path "Cert:\CurrentUser\Root\$thumb") { "REMINDER: remove certificate $thumb from Trusted Root Certification Authorities (certmgr.msc); it can sign code for this account." }
}
if (Test-Path -LiteralPath $Root) { Remove-Item -LiteralPath $Root -Recurse -Force }
if (-not (Test-Path -LiteralPath $Root)) { 'Cleaned: lab folder and certificate removed' } else { 'Something remains' }
