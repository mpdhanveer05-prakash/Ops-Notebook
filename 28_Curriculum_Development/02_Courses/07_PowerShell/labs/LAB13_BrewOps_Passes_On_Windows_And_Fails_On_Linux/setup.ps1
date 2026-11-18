# C07-LAB13 setup: copies the provided (faulty) module and an empty tests folder. Run on Windows and on the Ubuntu VM (pwsh).
$ErrorActionPreference = 'Stop'
$tmp = [IO.Path]::GetTempPath()
$lab = if ($env:LAB_DIR) { $env:LAB_DIR } else { Join-Path $tmp 'c07-lab13' }
New-Item -ItemType Directory -Force -Path (Join-Path $lab 'tests') | Out-Null
Copy-Item -Path (Join-Path (Join-Path $PSScriptRoot 'files') 'BrewOpsPorts') -Destination $lab -Recurse -Force
Write-Host "Lab folder ready: $lab"
Write-Host 'Write tests in tests\BrewOpsPorts.Tests.ps1, run them on both platforms, fix the module, then run check.ps1'
