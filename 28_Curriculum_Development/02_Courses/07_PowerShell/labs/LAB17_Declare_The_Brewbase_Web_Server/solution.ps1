#Requires -Version 5.1
# C07-LAB17 reference solution (scripted half): compile the configuration and run the convergence demo.
[CmdletBinding()]
param([string]$Root = (Join-Path ([IO.Path]::GetTempPath()) 'c07-lab17'))
$ErrorActionPreference = 'Stop'
. (Join-Path $Root 'BrewbaseWeb.ps1')
$null = BrewbaseWeb -OutputPath (Join-Path $Root 'mof')
"MOF compiled: $(Join-Path $Root 'mof\localhost.mof')"
& (Join-Path $Root 'Invoke-ConvergenceDemo.ps1') | Set-Content (Join-Path $Root 'convergence.txt')
Get-Content (Join-Path $Root 'convergence.txt')
