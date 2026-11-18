# BrewOps root module: dot-sources every function file, then exports the Public ones.
$script:ModuleRoot = $PSScriptRoot
$script:CorrelationId = [guid]::NewGuid().ToString('N').Substring(0, 8)

$private = @(Get-ChildItem -Path (Join-Path $PSScriptRoot 'Private') -Filter '*.ps1' -ErrorAction SilentlyContinue)
$public = @(Get-ChildItem -Path (Join-Path $PSScriptRoot 'Public') -Filter '*.ps1' -ErrorAction SilentlyContinue)
foreach ($file in @($private) + @($public)) {
    . $file.FullName
}
Export-ModuleMember -Function $public.BaseName
