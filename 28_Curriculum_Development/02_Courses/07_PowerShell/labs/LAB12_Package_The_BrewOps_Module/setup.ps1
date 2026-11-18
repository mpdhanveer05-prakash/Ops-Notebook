# C07-LAB12 setup: loose functions from earlier lessons, as a learner would have them before packaging.
$ErrorActionPreference = 'Stop'
$lab = if ($env:LAB_DIR) { $env:LAB_DIR } else { Join-Path ([IO.Path]::GetTempPath()) 'c07-lab12' }
New-Item -ItemType Directory -Force -Path (Join-Path $lab 'src') | Out-Null
Copy-Item (Join-Path (Join-Path $PSScriptRoot 'files') 'orders.json') (Join-Path $lab 'orders.json') -Force
Set-Content (Join-Path (Join-Path $lab 'src') 'functions.ps1') -Encoding UTF8 -Value @'
function Get-BrewOrderSummary {
    [CmdletBinding()]
    param([Parameter(Mandatory)][string]$Path)
    # Assign first: Windows PowerShell 5.1 emits the JSON array as ONE object when piped straight on.
    $orders = Get-Content -LiteralPath $Path -Raw | ConvertFrom-Json
    $orders | Group-Object status | Sort-Object Name |
        ForEach-Object { [pscustomobject]@{ Status = $_.Name; Count = $_.Count } }
}
function Test-BrewPort {
    [CmdletBinding()]
    param([int]$Port = 3000)
    [pscustomobject]@{ Port = $Port; Valid = ($Port -ge 1 -and $Port -le 65535) }
}
function ConvertTo-BrewSlug { param([string]$Text) ($Text.ToLowerInvariant() -replace '[^a-z0-9]+', '-').Trim('-') }
'@
Write-Host "Lab folder ready: $lab"
Write-Host "Split src\functions.ps1 into BrewOps\Public and BrewOps\Private, add BrewOps.psm1 and BrewOps.psd1 (version 0.1.0), then run check.ps1"
