# Provision-Brewbase.ps1 - writes one config file per Brewbase service from a template.
# Usage: .\Provision-Brewbase.ps1 -ConfigPath .\config.json -TemplateDir .\templates -OutDir .\out
param($ConfigPath, $TemplateDir, $OutDir, $Validator = (Join-Path $PSScriptRoot 'validate.cmd'))

$config = Get-Content $ConfigPath -Raw | ConvertFrom-Json
New-Item $OutDir -ItemType Directory -Force | Out-Null
$failedCount = 0

foreach ($svc in $config.services) {
    try {
        $tpl  = Join-Path $TemplateDir $svc.template
        $dest = Join-Path $OutDir "$($svc.name).cfg"
        Copy-Item $tpl $dest
        if (Test-Path $dest) {
            (Get-Content $dest) -replace '\{\{NAME\}\}', $svc.name `
                                -replace '\{\{PORT\}\}', $svc.port `
                                -replace '\{\{REGION\}\}', $config.region | Set-Content $dest
            & $Validator $dest
            Write-Output "OK   $($svc.name)"
        }
    }
    catch {
        Write-Warning "FAILED $($svc.name): $($_.Exception.Message)"
        $failedCout++
    }
}

$summary = Get-ChildItem $OutDir -Filter *.conf | ForEach-Object { $_.BaseName }
Set-Content (Join-Path $OutDir 'summary.txt') $summary

if ($failedCount -gt 0) { exit 1 }
Write-Output 'Provisioning complete.'
