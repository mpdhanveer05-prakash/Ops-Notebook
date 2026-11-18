# BrewOpsPorts - provided version for C07-LAB13. It works on Windows PowerShell 5.1; it is NOT portable yet.
$script:ModuleRoot = $PSScriptRoot
$public = @(Get-ChildItem -Path (Join-Path $PSScriptRoot 'Public') -Filter *.ps1)
$private = @(Get-ChildItem -Path (Join-Path $PSScriptRoot 'Private') -Filter *.ps1)
foreach ($file in $public + $private) { . $file.FullName }
Export-ModuleMember -Function $public.BaseName
