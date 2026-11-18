function Get-BrewConfig {
    <#
    .SYNOPSIS
        Returns BrewOps settings: built-in defaults, overridden by the config file.
    .DESCRIPTION
        Precedence used across the module: an explicit parameter, then this configuration file, then the built-in default.
        The file is a PowerShell data file (.psd1); it can hold no code and must hold no secrets.
    .PARAMETER Path
        A configuration file to read instead of the one shipped in the module's Config folder.
    .EXAMPLE
        (Get-BrewConfig).MinFreePercent
    #>
    [CmdletBinding()]
    param([string]$Path)
    $settings = @{
        MinFreePercent = 10
        KeepDays       = 14
        ReportDir      = (Join-Path ([IO.Path]::GetTempPath()) 'brewops-reports')
    }
    if (-not $Path) { $Path = Join-Path (Join-Path $script:ModuleRoot 'Config') 'brewops.psd1' }
    if (Test-Path -LiteralPath $Path) {
        $fromFile = Import-PowerShellDataFile -LiteralPath $Path
        foreach ($key in $fromFile.Keys) { $settings[$key] = $fromFile[$key] }
    }
    [pscustomobject]$settings
}
