#Requires -Version 5.1
# C07-LAB19 setup: create the lab folder, a lab-only code-signing certificate (CurrentUser\My), three scripts,
# sign two of them, then inject three faults. It never touches LocalMachine stores and needs no administrator rights.
[CmdletBinding()]
param([string]$Root = (Join-Path ([IO.Path]::GetTempPath()) 'c07-lab19'))
$ErrorActionPreference = 'Stop'
New-Item -ItemType Directory -Force -Path $Root, (Join-Path $Root 'transcripts') | Out-Null
foreach ($f in 'Get-BrewHealth.ps1', 'Rotate-Logs.ps1', 'Import-Menu.ps1', 'Find-OwnBlocks.ps1') {
    Copy-Item -LiteralPath (Join-Path $PSScriptRoot "files\$f") -Destination (Join-Path $Root $f) -Force
}
$cert = New-SelfSignedCertificate -Type CodeSigningCert -Subject "CN=BrewOps Lab Signing (lab only) $(Get-Random -Maximum 99999)" `
    -CertStoreLocation Cert:\CurrentUser\My -NotAfter (Get-Date).AddDays(30)
Set-Content -LiteralPath (Join-Path $Root 'lab-cert.txt') -Value $cert.Thumbprint
foreach ($f in 'Get-BrewHealth.ps1', 'Rotate-Logs.ps1') {
    $null = Set-AuthenticodeSignature -FilePath (Join-Path $Root $f) -Certificate $cert
}
# Fault 1: somebody edits a signed file (body, above the signature block).
$p = Join-Path $Root 'Rotate-Logs.ps1'
(Get-Content -LiteralPath $p -Raw).Replace('$KeepDays = 14', '$KeepDays = 7') | Set-Content -LiteralPath $p -NoNewline
# Fault 2: a script that arrived "from the internet" (Mark of the Web, zone 3).
Set-Content -LiteralPath (Join-Path $Root 'Import-Menu.ps1') -Stream Zone.Identifier -Value "[ZoneTransfer]`r`nZoneId=3`r`nHostUrl=https://example.invalid/Import-Menu.ps1"
# Fault 3: nobody trusts the lab certificate yet (it is in CurrentUser\My only).
"Lab folder: $Root"
"Lab certificate: $($cert.Subject) ($($cert.Thumbprint))"
"Next: powershell.exe -NoProfile -File .\check.ps1"
