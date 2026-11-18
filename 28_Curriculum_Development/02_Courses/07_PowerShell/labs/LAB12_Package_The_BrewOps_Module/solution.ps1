# C07-LAB12 reference solution (Part A: build, install to a module path, import). Part B (PSResourceGet publish/install) is in the README.
$ErrorActionPreference = 'Stop'
$lab = if ($env:LAB_DIR) { $env:LAB_DIR } else { Join-Path ([IO.Path]::GetTempPath()) 'c07-lab12' }
$mod = Join-Path $lab 'BrewOps'
New-Item -ItemType Directory -Force -Path (Join-Path $mod 'Public'), (Join-Path $mod 'Private') | Out-Null

Set-Content (Join-Path (Join-Path $mod 'Public') 'Get-BrewOrderSummary.ps1') -Encoding UTF8 -Value @'
function Get-BrewOrderSummary {
    [CmdletBinding()]
    param([Parameter(Mandatory)][string]$Path)
    # Assign first: Windows PowerShell 5.1 emits the JSON array as ONE object when piped straight on.
    $orders = Get-Content -LiteralPath $Path -Raw | ConvertFrom-Json
    $orders | Group-Object status | Sort-Object Name |
        ForEach-Object { [pscustomobject]@{ Status = $_.Name; Count = $_.Count } }
}
'@
Set-Content (Join-Path (Join-Path $mod 'Public') 'Test-BrewPort.ps1') -Encoding UTF8 -Value @'
function Test-BrewPort {
    [CmdletBinding()]
    param([int]$Port = 3000)
    [pscustomobject]@{ Port = $Port; Valid = ($Port -ge 1 -and $Port -le 65535) }
}
'@
Set-Content (Join-Path (Join-Path $mod 'Private') 'ConvertTo-BrewSlug.ps1') -Encoding UTF8 -Value @'
function ConvertTo-BrewSlug { param([string]$Text) ($Text.ToLowerInvariant() -replace '[^a-z0-9]+', '-').Trim('-') }
'@
Set-Content (Join-Path $mod 'BrewOps.psm1') -Encoding UTF8 -Value @'
$public  = @(Get-ChildItem -Path (Join-Path $PSScriptRoot 'Public')  -Filter *.ps1 -ErrorAction SilentlyContinue)
$private = @(Get-ChildItem -Path (Join-Path $PSScriptRoot 'Private') -Filter *.ps1 -ErrorAction SilentlyContinue)
foreach ($file in $public + $private) { . $file.FullName }
Export-ModuleMember -Function $public.BaseName
'@
$manifest = Join-Path $mod 'BrewOps.psd1'
if (-not (Test-Path $manifest)) {
    New-ModuleManifest -Path $manifest -RootModule 'BrewOps.psm1' -ModuleVersion '0.1.0' -Guid ([guid]::NewGuid()) `
        -Author 'Brewbase Ops' -Description 'Brewbase operations toolkit' -PowerShellVersion '5.1' `
        -CompatiblePSEditions 'Desktop', 'Core' -FunctionsToExport 'Get-BrewOrderSummary', 'Test-BrewPort' `
        -CmdletsToExport @() -VariablesToExport @() -AliasesToExport @()
}
Test-ModuleManifest $manifest | Out-Null

# "Install": copy to <PSModulePath entry>\BrewOps\0.1.0, which is the layout Install-PSResource produces.
$modulePath = Join-Path $lab 'modules'
$dest = Join-Path (Join-Path $modulePath 'BrewOps') '0.1.0'
New-Item -ItemType Directory -Force -Path $dest | Out-Null
Copy-Item (Join-Path $mod '*') $dest -Recurse -Force
Write-Host "Installed to $dest"
