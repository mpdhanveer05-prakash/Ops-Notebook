# C07-LAB10 reference solution: installs the fixed report script and the test-order script in the lab folder.
$ErrorActionPreference = 'Stop'
$lab = if ($env:LAB_DIR) { $env:LAB_DIR } else { Join-Path $env:TEMP 'c07-lab10' }
Copy-Item (Join-Path $PSScriptRoot 'files\Get-DailyReport.fixed.ps1') (Join-Path $lab 'Get-DailyReport.ps1') -Force
Copy-Item (Join-Path $PSScriptRoot 'files\New-TestOrders.ps1') (Join-Path $lab 'New-TestOrders.ps1') -Force
Write-Output "Installed Get-DailyReport.ps1 and New-TestOrders.ps1 in $lab"
