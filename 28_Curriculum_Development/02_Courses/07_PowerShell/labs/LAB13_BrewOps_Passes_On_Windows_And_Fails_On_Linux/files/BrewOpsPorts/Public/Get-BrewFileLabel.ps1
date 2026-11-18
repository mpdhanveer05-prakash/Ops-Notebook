function Get-BrewFileLabel {
    [CmdletBinding()]
    param([Parameter(Mandatory)][string]$Path)
    ConvertTo-BrewSlug -Text ([IO.Path]::GetFileNameWithoutExtension((Split-Path -Path $Path -Leaf)))
}
