# C07-LAB04 setup. Windows PowerShell 5.1 and PowerShell 7. Copies the data dump and the starter script.
$ErrorActionPreference = 'Stop'
$lab = if ($env:LAB_DIR) { $env:LAB_DIR } else { Join-Path ([IO.Path]::GetTempPath()) 'c07-lab04' }
if ((Split-Path $lab -Leaf) -notlike '*c07-lab04') { throw "LAB_DIR must end in c07-lab04 (cleanup safety): $lab" }
New-Item -ItemType Directory -Path $lab -Force | Out-Null
Copy-Item -Path (Join-Path $PSScriptRoot 'files\servers.txt') -Destination (Join-Path $lab 'servers.txt') -Force
Copy-Item -Path (Join-Path $PSScriptRoot 'files\inventory-template.ps1') -Destination (Join-Path $lab 'inventory.ps1') -Force
Write-Host "Lab folder ready: $lab"
Write-Host "Edit $(Join-Path $lab 'inventory.ps1'), then run check.ps1"
