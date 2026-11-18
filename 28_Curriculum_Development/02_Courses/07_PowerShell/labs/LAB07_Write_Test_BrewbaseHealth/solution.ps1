# C07-LAB07 reference solution: installs the finished tools file into the lab folder.
$ErrorActionPreference = 'Stop'
$lab = if ($env:LAB_DIR) { $env:LAB_DIR } else { Join-Path $env:TEMP 'c07-lab07' }
Copy-Item (Join-Path $PSScriptRoot 'files\BrewbaseTools.ps1') (Join-Path $lab 'BrewbaseTools.ps1') -Force
Write-Output "Installed $lab\BrewbaseTools.ps1"
