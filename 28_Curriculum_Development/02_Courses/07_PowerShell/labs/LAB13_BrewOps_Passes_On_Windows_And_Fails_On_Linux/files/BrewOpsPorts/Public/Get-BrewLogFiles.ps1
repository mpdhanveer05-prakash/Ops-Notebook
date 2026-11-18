function Get-BrewLogFiles {
    [CmdletBinding()]
    param([Parameter(Mandatory)][string]$Directory)
    # FAULT: 'ls' is an alias on Windows only
    ls $Directory -Filter *.log | ForEach-Object Name
}
