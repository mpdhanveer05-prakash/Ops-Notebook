#Requires -Version 5.1
# C07-LAB18 reference solution: put the migrated script and the cleanup script in place.
[CmdletBinding()]
param([string]$Root = (Join-Path ([IO.Path]::GetTempPath()) 'c07-lab18'))
Copy-Item -LiteralPath (Join-Path $PSScriptRoot 'files\Provision-Az.reference.ps1') -Destination (Join-Path $Root 'Provision.ps1') -Force
Copy-Item -LiteralPath (Join-Path $PSScriptRoot 'files\Remove-Lab.reference.ps1') -Destination (Join-Path $Root 'Remove-Lab.ps1') -Force
"Reference solution copied to $Root"
