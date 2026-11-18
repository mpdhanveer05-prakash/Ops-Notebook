#Requires -Version 5.1
# C07-LAB19 reference solution. Run setup.ps1 first. Re-signs the reviewed edit, unblocks the reviewed script and records a
# transcript. The one step that needs a human decision, trusting the lab certificate, is opt-in:
#   .\solution.ps1 -TrustLabCertificate     (Windows shows a Security Warning dialog for the Root store; read it)
[CmdletBinding()]
param([string]$Root = (Join-Path ([IO.Path]::GetTempPath()) 'c07-lab19'), [switch]$TrustLabCertificate)
$ErrorActionPreference = 'Stop'
$thumb = (Get-Content -LiteralPath (Join-Path $Root 'lab-cert.txt')).Trim()
$cert = Get-Item "Cert:\CurrentUser\My\$thumb"
# Fault 1: the edit ($KeepDays 14 -> 7) was reviewed and is acceptable, so sign the file as it now is.
$null = Set-AuthenticodeSignature -FilePath (Join-Path $Root 'Rotate-Logs.ps1') -Certificate $cert
# Fault 2: the script was read and is harmless; remove the Mark of the Web.
Unblock-File -LiteralPath (Join-Path $Root 'Import-Menu.ps1')
# Fault 3: trust, only on request.
if ($TrustLabCertificate) {
    $cer = Join-Path $Root 'lab-cert.cer'
    $null = Export-Certificate -Cert $cert -FilePath $cer
    $null = Import-Certificate -FilePath $cer -CertStoreLocation Cert:\CurrentUser\TrustedPublisher
    $null = Import-Certificate -FilePath $cer -CertStoreLocation Cert:\CurrentUser\Root
}
# A transcript of a run (it records what ran; it is not tamper-proof).
$tx = Join-Path $Root ('transcripts\run-{0:yyyyMMdd-HHmmss}.txt' -f (Get-Date))
$null = Start-Transcript -LiteralPath $tx
try { Write-Output 'Running Import-Menu.ps1'; & (Join-Path $Root 'Import-Menu.ps1') } finally { $null = Stop-Transcript }
'Solution applied.' + $(if (-not $TrustLabCertificate) { ' Trust was NOT granted: re-run with -TrustLabCertificate to finish.' })
