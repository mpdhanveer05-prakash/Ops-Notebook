#Requires -Version 5.1
<#
.SYNOPSIS
    Builds a versioned BrewOps release: gate, copy, stamp, optionally sign, zip, checksum, optionally publish.
.DESCRIPTION
    Works on Windows PowerShell 5.1 and PowerShell 7 (signing is Windows only). Publishing here copies to a folder that
    plays the role of a private repository; a real feed would use Publish-PSResource or Publish-Module (not run in this lab).
.PARAMETER Version
    The release version, for example 1.0.0. CHANGELOG.md must contain a heading '## [1.0.0]'.
.PARAMETER CertificateThumbprint
    Optional. Thumbprint of a code-signing certificate in Cert:\CurrentUser\My; every .ps1/.psm1/.psd1 is signed.
.PARAMETER RepositoryPath
    Optional. A folder that acts as the private repository. A version that already exists there is never overwritten.
#>
[CmdletBinding()]
param(
    [Parameter(Mandatory)][version]$Version,
    [string]$CertificateThumbprint,
    [string]$RepositoryPath,
    [string]$ArtifactDir = (Join-Path $PSScriptRoot 'artifacts')
)
$ErrorActionPreference = 'Stop'
$src = Join-Path $PSScriptRoot 'src/BrewOps'

# 1. Gate: the changelog must describe this version.
$changelog = Get-Content -LiteralPath (Join-Path $PSScriptRoot 'CHANGELOG.md') -Raw
if ($changelog -notmatch [regex]::Escape("## [$Version]")) { throw "CHANGELOG.md has no heading '## [$Version]'" }

# 2. Build: a clean versioned folder, version stamped in the manifest.
$stage = Join-Path (Join-Path $ArtifactDir 'BrewOps') $Version.ToString()
if (Test-Path -LiteralPath $stage) { Remove-Item -LiteralPath $stage -Recurse -Force }
New-Item -ItemType Directory -Path $stage -Force | Out-Null
Copy-Item -Path (Join-Path $src '*') -Destination $stage -Recurse -Force
$manifest = Join-Path $stage 'BrewOps.psd1'
$text = Get-Content -LiteralPath $manifest -Raw
$text = [regex]::Replace($text, "ModuleVersion\s*=\s*'[^']*'", "ModuleVersion         = '$Version'")
Set-Content -LiteralPath $manifest -Value $text -Encoding UTF8
$null = Test-ModuleManifest -Path $manifest -ErrorAction Stop

# 3. Sign (optional).
if ($CertificateThumbprint) {
    $cert = Get-Item -LiteralPath "Cert:\CurrentUser\My\$CertificateThumbprint"
    Get-ChildItem -LiteralPath $stage -Recurse -Include *.ps1, *.psm1, *.psd1 | ForEach-Object {
        $r = Set-AuthenticodeSignature -FilePath $_.FullName -Certificate $cert
        if ($r.Status -notin 'Valid', 'UnknownError') { throw "Signing failed for $($_.Name): $($r.StatusMessage)" }
    }
    Write-Verbose 'Signed all script files'
}

# 4. Package and checksum.
$zip = Join-Path $ArtifactDir "BrewOps-$Version.zip"
if (Test-Path -LiteralPath $zip) { Remove-Item -LiteralPath $zip -Force }
Compress-Archive -Path $stage -DestinationPath $zip
$hash = (Get-FileHash -LiteralPath $zip -Algorithm SHA256).Hash
Set-Content -LiteralPath "$zip.sha256" -Value "$hash  $(Split-Path -Leaf $zip)"

# 5. Publish (optional): versions are immutable.
if ($RepositoryPath) {
    $dest = Join-Path (Join-Path $RepositoryPath 'BrewOps') $Version.ToString()
    if (Test-Path -LiteralPath $dest) { throw "Version $Version already exists in the repository; bump the version instead of overwriting" }
    New-Item -ItemType Directory -Path $dest -Force | Out-Null
    Copy-Item -Path (Join-Path $stage '*') -Destination $dest -Recurse
    Copy-Item -LiteralPath $zip, "$zip.sha256" -Destination (Join-Path $RepositoryPath 'BrewOps')
}
[pscustomobject]@{ Version = $Version.ToString(); Zip = $zip; Sha256 = $hash; Signed = [bool]$CertificateThumbprint; Published = [bool]$RepositoryPath }
