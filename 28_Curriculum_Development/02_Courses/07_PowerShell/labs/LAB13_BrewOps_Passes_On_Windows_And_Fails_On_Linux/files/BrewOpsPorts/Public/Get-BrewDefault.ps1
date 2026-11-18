function Get-BrewDefault {
    [CmdletBinding()]
    param([Parameter(Mandatory)][string]$Name)
    # FAULT: the folder is 'Data' and the file is 'Defaults.json'; Windows ignores the case, Linux does not
    $file = Join-Path (Join-Path $script:ModuleRoot 'data') 'defaults.json'
    $defaults = Get-Content -LiteralPath $file -Raw | ConvertFrom-Json
    $defaults.$Name
}
