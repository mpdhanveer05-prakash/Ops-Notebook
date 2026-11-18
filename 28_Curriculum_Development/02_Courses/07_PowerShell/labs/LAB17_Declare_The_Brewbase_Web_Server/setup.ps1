#Requires -Version 5.1
# C07-LAB17 setup: create the lab folder and copy the starter files.
[CmdletBinding()]
param([string]$Root = (Join-Path ([IO.Path]::GetTempPath()) 'c07-lab17'))
New-Item -ItemType Directory -Force -Path $Root | Out-Null
Copy-Item -Path (Join-Path $PSScriptRoot 'files\*') -Destination $Root -Force
"Lab folder: $Root"
