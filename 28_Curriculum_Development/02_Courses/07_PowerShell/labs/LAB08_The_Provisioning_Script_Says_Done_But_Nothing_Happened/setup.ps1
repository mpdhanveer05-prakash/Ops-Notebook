# C07-LAB08 setup: injects the faults by installing the BROKEN provisioning script. Windows PowerShell 5.1 or 7 on Windows (validate.cmd needs cmd.exe).
$ErrorActionPreference = 'Stop'
$lab = if ($env:LAB_DIR) { $env:LAB_DIR } else { Join-Path $env:TEMP 'c07-lab08' }
if (-not $lab.EndsWith('c07-lab08')) { throw "LAB_DIR must end in c07-lab08 (cleanup.ps1 relies on it): $lab" }
New-Item -ItemType Directory -Path $lab -Force | Out-Null
Copy-Item (Join-Path $PSScriptRoot 'files\Provision-Brewbase.broken.ps1') (Join-Path $lab 'Provision-Brewbase.ps1') -Force
Copy-Item (Join-Path $PSScriptRoot 'files\validate.cmd') $lab -Force
Copy-Item (Join-Path $PSScriptRoot 'files\config.good.json') (Join-Path $lab 'config.json') -Force
Copy-Item (Join-Path $PSScriptRoot 'files\templates') $lab -Recurse -Force
Write-Output "Lab folder: $lab"
Write-Output 'Broken Provision-Brewbase.ps1 installed. Run it and see what it claims.'
Write-Output 'Setup complete.'
