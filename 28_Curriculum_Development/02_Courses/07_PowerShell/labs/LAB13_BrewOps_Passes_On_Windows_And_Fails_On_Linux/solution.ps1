# C07-LAB13 reference solution: portable versions of the five faulty functions plus the reference Pester 5 tests.
$ErrorActionPreference = 'Stop'
$lab = if ($env:LAB_DIR) { $env:LAB_DIR } else { Join-Path ([IO.Path]::GetTempPath()) 'c07-lab13' }
$pub = Join-Path (Join-Path $lab 'BrewOpsPorts') 'Public'
function Put($name, $body) { Set-Content -Path (Join-Path $pub "$name.ps1") -Value $body -Encoding UTF8 }

Put 'Get-BrewLogFiles' @'
function Get-BrewLogFiles {
    [CmdletBinding()]
    param([Parameter(Mandatory)][string]$Directory)
    Get-ChildItem -Path $Directory -Filter *.log | ForEach-Object Name
}
'@
Put 'Get-BrewLogErrorCount' @'
function Get-BrewLogErrorCount {
    [CmdletBinding()]
    param([Parameter(Mandatory)][string]$Path)
    $text = Get-Content -LiteralPath $Path -Raw
    ([regex]::Matches($text, '(?m)^.*\bERROR\b')).Count
}
'@
Put 'Get-BrewHostInfo' @'
function Get-BrewHostInfo {
    [CmdletBinding()]
    param()
    [pscustomobject]@{
        OS   = [System.Runtime.InteropServices.RuntimeInformation]::OSDescription
        Name = [Environment]::MachineName
    }
}
'@
Put 'Get-BrewConfigPath' @'
function Get-BrewConfigPath {
    [CmdletBinding()]
    param([Parameter(Mandatory)][string]$Root)
    Join-Path (Join-Path $Root 'config') 'brewops.json'
}
'@
Put 'Get-BrewDefault' @'
function Get-BrewDefault {
    [CmdletBinding()]
    param([Parameter(Mandatory)][string]$Name)
    $file = Join-Path (Join-Path $script:ModuleRoot 'Data') 'Defaults.json'
    $defaults = Get-Content -LiteralPath $file -Raw | ConvertFrom-Json
    $defaults.$Name
}
'@
Copy-Item (Join-Path (Join-Path (Join-Path $PSScriptRoot 'files') 'reference_tests') 'BrewOpsPorts.Tests.ps1') (Join-Path $lab 'tests') -Force
Write-Host 'Solution applied.'
