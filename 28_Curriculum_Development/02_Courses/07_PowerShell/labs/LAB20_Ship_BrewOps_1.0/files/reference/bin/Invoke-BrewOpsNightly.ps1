#Requires -Version 5.1
<#
.SYNOPSIS
    Entry script: nightly health report. Thin on purpose; all logic lives in the BrewOps module.
.DESCRIPTION
    Exit codes: 0 healthy, 1 warning, 2 critical, 4 unexpected error.
#>
[CmdletBinding()]
param(
    [string]$Url,
    [string]$OutputDir,
    [string]$ModulePath = (Join-Path (Split-Path -Parent $PSScriptRoot) 'src/BrewOps/BrewOps.psd1')
)
$ErrorActionPreference = 'Stop'
try {
    Import-Module -Name $ModulePath -Force
    $reportArgs = @{}
    if ($OutputDir) { $reportArgs['OutputDir'] = $OutputDir }
    $healthArgs = @{}
    if ($Url) { $healthArgs['Url'] = $Url }
    $result = Get-BrewHealth @healthArgs | New-BrewReport @reportArgs
    Write-Output $result
    switch ($result.Overall) { 'Critical' { exit 2 } 'Warning' { exit 1 } default { exit 0 } }
}
catch {
    Write-Error $_
    exit 4
}
