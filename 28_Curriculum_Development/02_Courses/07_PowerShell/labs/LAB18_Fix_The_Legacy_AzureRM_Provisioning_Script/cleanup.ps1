#Requires -Version 5.1
# C07-LAB18 cleanup of the LOCAL files only. Azure resources are removed with Remove-Lab.ps1 (see the README).
[CmdletBinding()]
param([string]$Root = (Join-Path ([IO.Path]::GetTempPath()) 'c07-lab18'))
if (Test-Path -LiteralPath $Root) { Remove-Item -LiteralPath $Root -Recurse -Force }
if (-not (Test-Path $Root)) { 'Cleaned: local lab folder removed (this does not touch Azure)' } else { 'Something remains' }
