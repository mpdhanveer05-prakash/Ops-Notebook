function Get-BrewLogErrorCount {
    [CmdletBinding()]
    param([Parameter(Mandatory)][string]$Path)
    # FAULT: 'cat' is an alias on Windows only
    $text = cat $Path -Raw
    ([regex]::Matches($text, '(?m)^.*\bERROR\b')).Count
}
