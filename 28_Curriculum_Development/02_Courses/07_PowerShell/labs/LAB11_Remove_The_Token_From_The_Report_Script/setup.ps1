# C07-LAB11 setup: creates the starting state (a report script with a hard-coded FAKE token).
# Works on Windows PowerShell 5.1 and PowerShell 7. Set LAB_DIR to use another folder.
$ErrorActionPreference = 'Stop'
$lab = if ($env:LAB_DIR) { $env:LAB_DIR } else { Join-Path ([IO.Path]::GetTempPath()) 'c07-lab11' }
New-Item -ItemType Directory -Force -Path $lab | Out-Null
Copy-Item (Join-Path (Join-Path $PSScriptRoot 'files') 'orders.json') (Join-Path $lab 'orders.json') -Force
$script = @'
# Get-BrewReport.ps1 - STARTING VERSION (contains a secret on purpose)
param([string]$OrdersFile = (Join-Path $PSScriptRoot 'orders.json'))
$token = 'brew-FAKE-0000-1111-2222-3333'   # fake lab value, never a real token
$headers = @{ Authorization = "Bearer $token" }
# A real script would call: Invoke-RestMethod http://localhost:3000/orders -Headers $headers
# The lab reads a local fixture instead so it runs offline.
$orders = Get-Content $OrdersFile -Raw | ConvertFrom-Json
$orders | Group-Object status | Sort-Object Name |
    ForEach-Object { '{0,-10} {1}' -f $_.Name, $_.Count }
'@
Set-Content -Path (Join-Path $lab 'Get-BrewReport.ps1') -Value $script -Encoding UTF8
Write-Host "Lab folder ready: $lab"
Write-Host "Edit $lab\Get-BrewReport.ps1 to remove the token, then run check.ps1"
