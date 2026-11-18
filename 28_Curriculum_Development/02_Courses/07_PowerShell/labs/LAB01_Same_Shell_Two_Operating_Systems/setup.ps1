# C07-LAB01 setup. Runs on Windows PowerShell 5.1 and PowerShell 7. Creates the working folder only.
$ErrorActionPreference = 'Stop'
$lab = if ($env:LAB_DIR) { $env:LAB_DIR } else { Join-Path ([IO.Path]::GetTempPath()) 'c07-lab01' }
if ((Split-Path $lab -Leaf) -notlike '*c07-lab01') { throw "LAB_DIR must end in c07-lab01 (cleanup safety): $lab" }
New-Item -ItemType Directory -Path $lab -Force | Out-Null
Copy-Item -Path (Join-Path $PSScriptRoot 'files\Get-ShellReport.ps1') -Destination $lab -Force
Write-Host "Lab folder ready: $lab"
Write-Host "Run Get-ShellReport.ps1 in each shell and save report-5.1.json, report-7.json (and optionally report-7-linux.json) here, then write choice.md."
