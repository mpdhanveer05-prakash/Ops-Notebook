function New-BrewReport {
    <#
    .SYNOPSIS
        Writes a JSON health report from BrewOps.Health objects and returns the report's path and overall status.
    .DESCRIPTION
        One report file per day (health-yyyyMMdd.json); running it again the same day replaces that file, so the
        command is idempotent. Supports -WhatIf.
    .PARAMETER InputObject
        Health objects from Get-BrewHealth (pipeline).
    .PARAMETER OutputDir
        Folder for the report. Default: ReportDir from the configuration.
    .EXAMPLE
        Get-BrewHealth | New-BrewReport -OutputDir C:\Reports
    #>
    [CmdletBinding(SupportsShouldProcess)]
    param(
        [Parameter(Mandatory, ValueFromPipeline)][psobject]$InputObject,
        [string]$OutputDir
    )
    begin { $items = New-Object System.Collections.Generic.List[object] }
    process { $items.Add($InputObject) }
    end {
        if (-not $OutputDir) { $OutputDir = (Get-BrewConfig).ReportDir }
        $file = Join-Path $OutputDir ('health-{0:yyyyMMdd}.json' -f (Get-Date))
        $overall = 'OK'
        if (@($items | Where-Object Status -eq 'Warning').Count -gt 0) { $overall = 'Warning' }
        if (@($items | Where-Object Status -eq 'Critical').Count -gt 0) { $overall = 'Critical' }
        if ($PSCmdlet.ShouldProcess($file, 'Write health report')) {
            New-Item -ItemType Directory -Force -Path $OutputDir | Out-Null
            $report = [ordered]@{
                generatedUtc  = (Get-Date).ToUniversalTime().ToString('o')
                correlationId = $script:CorrelationId
                overall       = $overall
                checks        = $items.ToArray()
            }
            $report | ConvertTo-Json -Depth 5 | Set-Content -LiteralPath $file -Encoding UTF8
            Write-BrewLog -Message 'Report written' -Data @{ path = $file; overall = $overall }
        }
        [pscustomobject]@{ Path = $file; Overall = $overall; Checks = $items.Count }
    }
}
