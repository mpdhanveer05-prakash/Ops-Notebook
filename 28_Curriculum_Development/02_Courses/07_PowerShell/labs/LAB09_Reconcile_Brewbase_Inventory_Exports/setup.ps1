# C07-LAB09 setup: copies the four input files into the lab folder. Windows PowerShell 5.1 or PowerShell 7. Offline.
$ErrorActionPreference = 'Stop'
$lab = if ($env:LAB_DIR) { $env:LAB_DIR } else { Join-Path $env:TEMP 'c07-lab09' }
if (-not $lab.EndsWith('c07-lab09')) { throw "LAB_DIR must end in c07-lab09 (cleanup.ps1 relies on it): $lab" }
New-Item -ItemType Directory -Path "$lab\data" -Force | Out-Null
foreach ($f in 'stock.csv', 'api.json', 'supplier.xml', 'reservations.log') {
    Copy-Item (Join-Path $PSScriptRoot "files\$f") "$lab\data\$f" -Force
}
Write-Output "Lab folder: $lab"
Write-Output 'Inputs in data\: stock.csv, api.json, supplier.xml, reservations.log'
Write-Output 'Setup complete.'
