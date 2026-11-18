# C07-LAB03 setup. Windows PowerShell 5.1 and PowerShell 7. Creates the log fixture and the starter rotate.ps1.
$ErrorActionPreference = 'Stop'
$lab = if ($env:LAB_DIR) { $env:LAB_DIR } else { Join-Path ([IO.Path]::GetTempPath()) 'c07-lab03' }
if ((Split-Path $lab -Leaf) -notlike '*c07-lab03') { throw "LAB_DIR must end in c07-lab03 (cleanup safety): $lab" }
New-Item -ItemType Directory -Path $lab -Force | Out-Null
. (Join-Path $PSScriptRoot 'files\New-LogFixture.ps1')
New-LogFixture -Path (Join-Path $lab 'logs')
$archive = Join-Path $lab 'archive'
if (Test-Path $archive) { Remove-Item -LiteralPath $archive -Recurse -Force }
Copy-Item -Path (Join-Path $PSScriptRoot 'files\rotate-template.ps1') -Destination (Join-Path $lab 'rotate.ps1') -Force
$n = @(Get-ChildItem (Join-Path $lab 'logs') -File).Count
Write-Host "Lab folder ready: $lab"
Write-Host "Fixture: $n files in logs (24 JSON logs from the last 12 days plus README.txt)."
Write-Host "Complete $(Join-Path $lab 'rotate.ps1'), run it with -WhatIf first, then for real, then run check.ps1"
