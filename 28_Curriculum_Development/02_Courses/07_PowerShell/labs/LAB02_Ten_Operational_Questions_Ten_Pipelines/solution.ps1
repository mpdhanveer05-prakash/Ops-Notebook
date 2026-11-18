# C07-LAB02 reference solution: writes a complete answers.ps1 into the working folder.
$ErrorActionPreference = 'Stop'
$lab = if ($env:LAB_DIR) { $env:LAB_DIR } else { Join-Path ([IO.Path]::GetTempPath()) 'c07-lab02' }
$answers = @'
function Get-Q1 { param([string]$Data)
    Get-ChildItem -Path (Join-Path $Data 'logs') -Recurse -File -Filter *.log |
        Sort-Object -Property Length -Descending | Select-Object -First 3
}
function Get-Q2 { param([string]$Data)
    $h = @{}
    Get-ChildItem -Path (Join-Path $Data 'logs') -Recurse -File -Filter *.log |
        Group-Object -Property { $_.Directory.Name } | ForEach-Object { $h[$_.Name] = $_.Count }
    $h
}
function Get-Q3 { param([string]$Data)
    $sum = Get-ChildItem -Path (Join-Path $Data 'logs') -Recurse -File -Filter *.log | Measure-Object -Property Length -Sum
    [math]::Round($sum.Sum / 1KB, 1)
}
function Get-Q4 { param([string]$Data)
    Import-Csv -Path (Join-Path $Data 'inventory.csv') | Where-Object { [int]$_.Qty -lt 10 } |
        Sort-Object -Property Name | Select-Object -ExpandProperty Name
}
function Get-Q5 { param([string]$Data)
    Import-Csv -Path (Join-Path $Data 'inventory.csv') |
        Select-Object Category, @{ Name = 'Value'; Expression = { [int]$_.Qty * [double]$_.UnitPrice } } |
        Group-Object -Property Category |
        Select-Object Name, @{ Name = 'Total'; Expression = { ($_.Group | Measure-Object -Property Value -Sum).Sum } } |
        Sort-Object -Property Total -Descending | Select-Object -First 1 -ExpandProperty Name
}
function Get-Q6 { param([string]$Data)
    $h = @{}
    Import-Csv -Path (Join-Path $Data 'inventory.csv') | Group-Object -Property Category | ForEach-Object {
        $avg = ($_.Group | ForEach-Object { [double]$_.UnitPrice } | Measure-Object -Average).Average
        $h[$_.Name] = [math]::Round($avg, 2)
    }
    $h
}
function Get-Q7 { param([string]$Data)
    Get-ChildItem -Path (Join-Path $Data 'logs') -Directory | Sort-Object -Property Name | Select-Object -ExpandProperty Name
}
function Get-Q8 { param([string]$Data)
    Get-Process | Sort-Object -Property WorkingSet64 -Descending | Select-Object -First 1 -ExpandProperty Name
}
function Get-Q9 { param([string]$Data)
    (Get-Process | Select-Object -ExpandProperty Name -Unique | Measure-Object).Count
}
function Get-Q10 { param([string]$Data)
    Get-ChildItem Env: | Sort-Object -Property { $_.Value.Length } -Descending | Select-Object -First 3 -ExpandProperty Name
}
'@
Set-Content -Path (Join-Path $lab 'answers.ps1') -Value $answers -Encoding UTF8
Write-Host "Reference answers written to $(Join-Path $lab 'answers.ps1')"
