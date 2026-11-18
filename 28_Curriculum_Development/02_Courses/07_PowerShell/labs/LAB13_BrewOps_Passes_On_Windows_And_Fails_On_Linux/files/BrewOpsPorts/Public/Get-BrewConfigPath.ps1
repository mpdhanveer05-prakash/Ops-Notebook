function Get-BrewConfigPath {
    [CmdletBinding()]
    param([Parameter(Mandatory)][string]$Root)
    # FAULT: hard-coded backslash separator
    "$Root\config\brewops.json"
}
