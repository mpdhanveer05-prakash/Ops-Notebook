# C07-LAB11 reference solution: the token comes from the environment (CI, scheduled task) or from a SecretManagement vault (interactive).
$ErrorActionPreference = 'Stop'
$lab = if ($env:LAB_DIR) { $env:LAB_DIR } else { Join-Path ([IO.Path]::GetTempPath()) 'c07-lab11' }
$script = @'
# Get-BrewReport.ps1 - FIXED VERSION (no secret in the file)
param([string]$OrdersFile = (Join-Path $PSScriptRoot 'orders.json'))

function Get-BrewToken {
    # 1. Pipeline / scheduled task: the platform injects BREWOPS_TOKEN.
    if ($env:BREWOPS_TOKEN) { return $env:BREWOPS_TOKEN }
    # 2. Interactive: ask the SecretManagement vault, if the module is installed.
    if (Get-Command Get-Secret -ErrorAction SilentlyContinue) {
        $secret = Get-Secret -Name BrewOpsToken -AsPlainText -ErrorAction SilentlyContinue
        if ($secret) { return $secret }
    }
    throw 'No token: set BREWOPS_TOKEN or store BrewOpsToken in a SecretManagement vault.'
}

$token = Get-BrewToken
$headers = @{ Authorization = "Bearer $token" }   # never write $headers or $token to a log
$orders = Get-Content $OrdersFile -Raw | ConvertFrom-Json
$orders | Group-Object status | Sort-Object Name |
    ForEach-Object { '{0,-10} {1}' -f $_.Name, $_.Count }
'@
Set-Content -Path (Join-Path $lab 'Get-BrewReport.ps1') -Value $script -Encoding UTF8
Write-Host 'Solution written. To store the token for interactive use (needs the SecretManagement and SecretStore modules):'
Write-Host '  Register-SecretVault -Name BrewVault -ModuleName Microsoft.PowerShell.SecretStore -DefaultVault'
Write-Host '  Set-Secret -Name BrewOpsToken -Secret (Read-Host -AsSecureString)'
