#Requires -Version 5.1
# C07-LAB20 setup: create the working repository with the BrewOps 0.9.0 starter (two commands, three tests).
[CmdletBinding()]
param([string]$Root = (Join-Path ([IO.Path]::GetTempPath()) 'c07-lab20'))
$ErrorActionPreference = 'Stop'
$ref = Join-Path $PSScriptRoot 'files\reference'
$starter = Join-Path $PSScriptRoot 'files\starter'
if (Test-Path -LiteralPath $Root) { Remove-Item -LiteralPath $Root -Recurse -Force }
foreach ($d in 'src\BrewOps\Public', 'src\BrewOps\Private', 'src\BrewOps\Config', 'tests', 'tools') {
    New-Item -ItemType Directory -Force -Path (Join-Path $Root $d) | Out-Null
}
Copy-Item (Join-Path $ref 'src\BrewOps\BrewOps.psm1') (Join-Path $Root 'src\BrewOps')
Copy-Item (Join-Path $ref 'src\BrewOps\Private\*') (Join-Path $Root 'src\BrewOps\Private')
Copy-Item (Join-Path $ref 'src\BrewOps\Config\*') (Join-Path $Root 'src\BrewOps\Config')
foreach ($f in 'Get-BrewConfig.ps1', 'Get-BrewHealth.ps1') { Copy-Item (Join-Path $ref "src\BrewOps\Public\$f") (Join-Path $Root 'src\BrewOps\Public') }
Copy-Item (Join-Path $starter 'src\BrewOps\BrewOps.psd1') (Join-Path $Root 'src\BrewOps')
Copy-Item (Join-Path $starter 'tests\BrewOps.Tests.ps1') (Join-Path $Root 'tests')
Copy-Item (Join-Path $ref 'PSScriptAnalyzerSettings.psd1') $Root
Copy-Item (Join-Path $PSScriptRoot 'files\REVIEW_CHECKLIST.md') $Root
Copy-Item (Join-Path $PSScriptRoot 'files\Run-Tests.ps1') (Join-Path $Root 'tools')
Set-Content -LiteralPath (Join-Path $Root 'README.md') -Value "# BrewOps (work in progress)`r`n`r`nSee REVIEW_CHECKLIST.md. Write the real README as part of the lab."
Set-Content -LiteralPath (Join-Path $Root 'CHANGELOG.md') -Value "# Changelog`r`n`r`n## [0.9.0] - 2026-11-09`r`n`r`n- Get-BrewConfig and Get-BrewHealth (disk check)."
"Lab folder: $Root"
"Starter: BrewOps 0.9.0 with Get-BrewConfig and Get-BrewHealth. Next: powershell.exe -NoProfile -File .\check.ps1"
