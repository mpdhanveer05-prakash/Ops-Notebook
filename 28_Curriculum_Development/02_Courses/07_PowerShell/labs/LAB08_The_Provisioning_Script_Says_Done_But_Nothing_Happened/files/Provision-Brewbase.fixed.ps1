# Provision-Brewbase.ps1 - writes one config file per Brewbase service from a template. FIXED version.
# Usage: .\Provision-Brewbase.ps1 -ConfigPath .\config.json -TemplateDir .\templates -OutDir .\out
[CmdletBinding()]
param(
    [Parameter(Mandatory)][string]$ConfigPath,
    [Parameter(Mandatory)][string]$TemplateDir,
    [Parameter(Mandatory)][string]$OutDir,
    [string]$Validator
)
if (-not $Validator) { $Validator = Join-Path $PSScriptRoot 'validate.cmd' }   # not in the param default: $PSScriptRoot is empty there in 5.1 with CmdletBinding
Set-StrictMode -Version Latest          # typos in variable and property names now stop the script
$ErrorActionPreference = 'Stop'         # non-terminating errors become terminating, so catch sees them

$config = Get-Content -LiteralPath $ConfigPath -Raw | ConvertFrom-Json
$services = @($config.services)
if ($services.Count -eq 0) { throw "No services in ${ConfigPath}: nothing to provision." }
New-Item $OutDir -ItemType Directory -Force | Out-Null
$failed = New-Object System.Collections.Generic.List[string]

foreach ($svc in $services) {
    try {
        $tpl  = Join-Path $TemplateDir $svc.template
        $dest = Join-Path $OutDir "$($svc.name).cfg"
        Copy-Item -LiteralPath $tpl -Destination $dest
        (Get-Content -LiteralPath $dest) -replace '\{\{NAME\}\}', $svc.name `
                                         -replace '\{\{PORT\}\}', $svc.port `
                                         -replace '\{\{REGION\}\}', $config.region | Set-Content -LiteralPath $dest
        & $Validator $dest
        if ($LASTEXITCODE -ne 0) { throw "validator exited with code $LASTEXITCODE for $dest" }
        Write-Output "OK   $($svc.name)"
    }
    catch {
        Write-Warning "FAILED $($svc.name): $($_.Exception.Message)"
        $failed.Add($svc.name)
    }
}

$provisioned = @(Get-ChildItem -LiteralPath $OutDir -Filter *.cfg | Where-Object { $failed -notcontains $_.BaseName })
Set-Content -LiteralPath (Join-Path $OutDir 'summary.txt') -Value ($provisioned | ForEach-Object { $_.BaseName })

if ($failed.Count -gt 0) { throw "Provisioning failed for: $($failed -join ', ')" }
if ($provisioned.Count -eq 0) { throw 'Nothing was provisioned.' }
Write-Output 'Provisioning complete.'
