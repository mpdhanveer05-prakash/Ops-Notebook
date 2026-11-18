# C07-LAB09 reference solution: installs the finished script in the lab folder.
$ErrorActionPreference = 'Stop'
$lab = if ($env:LAB_DIR) { $env:LAB_DIR } else { Join-Path $env:TEMP 'c07-lab09' }
Copy-Item (Join-Path $PSScriptRoot 'files\Reconcile-Inventory.ps1') (Join-Path $lab 'Reconcile-Inventory.ps1') -Force
Write-Output "Installed $lab\Reconcile-Inventory.ps1"
