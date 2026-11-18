# C07-LAB06 reference solution: installs the finished script into the lab folder.
$ErrorActionPreference = 'Stop'
$lab = if ($env:LAB_DIR) { $env:LAB_DIR } else { Join-Path $env:TEMP 'c07-lab06' }
Copy-Item (Join-Path $PSScriptRoot 'files\Get-EndpointStatus.ps1') (Join-Path $lab 'Get-EndpointStatus.ps1') -Force
Write-Output "Installed $lab\Get-EndpointStatus.ps1"
