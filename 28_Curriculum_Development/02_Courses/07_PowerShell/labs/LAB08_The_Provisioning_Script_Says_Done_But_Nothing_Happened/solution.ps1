# C07-LAB08 reference solution: replaces the broken script with the fixed one.
$ErrorActionPreference = 'Stop'
$lab = if ($env:LAB_DIR) { $env:LAB_DIR } else { Join-Path $env:TEMP 'c07-lab08' }
Copy-Item (Join-Path $PSScriptRoot 'files\Provision-Brewbase.fixed.ps1') (Join-Path $lab 'Provision-Brewbase.ps1') -Force
Write-Output "Installed the fixed script in $lab"
