#Requires -Version 5.1
# C07-LAB18 setup: copy the legacy script (the broken starting point) and the offline Az stand-ins.
[CmdletBinding()]
param([string]$Root = (Join-Path ([IO.Path]::GetTempPath()) 'c07-lab18'))
New-Item -ItemType Directory -Force -Path $Root | Out-Null
Copy-Item -LiteralPath (Join-Path $PSScriptRoot 'files\Provision-Legacy.ps1') -Destination (Join-Path $Root 'Provision.ps1') -Force
Copy-Item -LiteralPath (Join-Path $PSScriptRoot 'files\AzMock.ps1') -Destination (Join-Path $Root 'AzMock.ps1') -Force
Remove-Item -LiteralPath (Join-Path $Root 'Remove-Lab.ps1') -ErrorAction SilentlyContinue
"Lab folder: $Root"
"Edit $Root\Provision.ps1 (legacy AzureRM) into an Az script, and write $Root\Remove-Lab.ps1"
