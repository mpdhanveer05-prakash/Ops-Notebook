# C07-LAB02 setup. Windows PowerShell 5.1 and PowerShell 7, Windows or Linux.
# Creates the working folder with a fixed fixture (log files and inventory.csv) and a starter answers.ps1.
$ErrorActionPreference = 'Stop'
$lab = if ($env:LAB_DIR) { $env:LAB_DIR } else { Join-Path ([IO.Path]::GetTempPath()) 'c07-lab02' }
if ((Split-Path $lab -Leaf) -notlike '*c07-lab02') { throw "LAB_DIR must end in c07-lab02 (cleanup safety): $lab" }
$data = Join-Path $lab 'data'
if (Test-Path $data) { Remove-Item -LiteralPath $data -Recurse -Force }
New-Item -ItemType Directory -Path (Join-Path $data 'logs') -Force | Out-Null

# service folder, file name, size in bytes (the content is the letter x repeated)
$files = @(
    'orders-api,app-2026-11-01.log,4096', 'orders-api,app-2026-11-02.log,8192', 'orders-api,error-2026-11-02.log,1024',
    'inventory-api,app-2026-11-01.log,2048', 'inventory-api,app-2026-11-02.log,16384',
    'worker,worker-2026-11-01.log,512', 'worker,worker-2026-11-02.log,30720',
    'web,access-2026-11-01.log,65536', 'web,access-2026-11-02.log,40960', 'web,readme.txt,100'
)
foreach ($line in $files) {
    $svc, $name, $size = $line.Split(',')
    $dir = Join-Path (Join-Path $data 'logs') $svc
    New-Item -ItemType Directory -Path $dir -Force | Out-Null
    [IO.File]::WriteAllText((Join-Path $dir $name), ('x' * [int]$size))
}

$csv = @'
Sku,Name,Category,Qty,UnitPrice
B-001,Espresso Beans 1kg,Beans,42,18.50
B-002,Decaf Beans 1kg,Beans,6,19.00
B-003,Single Origin 500g,Beans,15,14.25
M-001,Whole Milk 2L,Dairy,30,1.90
M-002,Oat Milk 1L,Dairy,8,2.40
M-003,Cream 1L,Dairy,5,3.10
C-001,Paper Cup 8oz,Supplies,500,0.06
C-002,Paper Cup 12oz,Supplies,320,0.08
C-003,Lid 12oz,Supplies,9,0.05
S-001,Vanilla Syrup,Syrups,12,6.80
S-002,Caramel Syrup,Syrups,4,6.80
S-003,Hazelnut Syrup,Syrups,10,7.20
'@
Set-Content -Path (Join-Path $data 'inventory.csv') -Value $csv -Encoding UTF8
Copy-Item -Path (Join-Path $PSScriptRoot 'files\answers-template.ps1') -Destination (Join-Path $lab 'answers.ps1') -Force
Write-Host "Lab folder ready: $lab"
Write-Host "Edit $(Join-Path $lab 'answers.ps1'), then run check.ps1"
