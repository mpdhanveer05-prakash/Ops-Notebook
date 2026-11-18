#Requires -Version 5.1
# C07-LAB17 cleanup: remove the lab folder and the demo registry key.
[CmdletBinding()]
param([string]$Root = (Join-Path ([IO.Path]::GetTempPath()) 'c07-lab17'))
if (Test-Path 'HKCU:\Software\C07Lab') { Remove-Item 'HKCU:\Software\C07Lab' -Recurse }
if (Test-Path -LiteralPath $Root) { Remove-Item -LiteralPath $Root -Recurse -Force }
if (-not (Test-Path $Root) -and -not (Test-Path 'HKCU:\Software\C07Lab')) { 'Cleaned: no lab folder, no registry key' } else { 'Something remains' }
