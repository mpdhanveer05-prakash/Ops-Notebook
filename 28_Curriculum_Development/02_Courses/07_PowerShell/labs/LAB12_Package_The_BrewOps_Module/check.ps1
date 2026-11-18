# C07-LAB12 check
$lab = if ($env:LAB_DIR) { $env:LAB_DIR } else { Join-Path ([IO.Path]::GetTempPath()) 'c07-lab12' }
$fail = 0
function Report($ok, $msg) { if ($ok) { "PASS $msg" } else { "FAIL $msg"; $script:fail++ } }
$manifest = Join-Path (Join-Path $lab 'BrewOps') 'BrewOps.psd1'
Report (Test-Path $manifest) 'manifest BrewOps.psd1 exists'
if (Test-Path $manifest) {
    $m = $null; try { $m = Test-ModuleManifest $manifest -ErrorAction Stop } catch { }
    Report ($null -ne $m) 'manifest passes Test-ModuleManifest'
    Report ($m -and $m.Version -eq [version]'0.1.0') 'version is 0.1.0'
    $exp = if ($m) { ($m.ExportedFunctions.Keys | Sort-Object) -join ',' } else { '' }
    Report ($exp -eq 'Get-BrewOrderSummary,Test-BrewPort') "FunctionsToExport lists the two public functions (got: $exp)"
}
Report (Test-Path (Join-Path (Join-Path (Join-Path $lab 'BrewOps') 'Private') 'ConvertTo-BrewSlug.ps1')) 'private helper lives in Private\'
# Import from the installed location in a clean process.
$installed = Join-Path $lab 'modules'
$orders = Join-Path $lab 'orders.json'
$ps = if (Get-Command pwsh -ErrorAction SilentlyContinue) { 'pwsh' } else { 'powershell.exe' }
$cmd = "`$env:PSModulePath='$installed;'+`$env:PSModulePath; Import-Module BrewOps -ErrorAction Stop; " +
       "(Get-BrewOrderSummary -Path '$orders' | ForEach-Object { '{0}={1}' -f `$_.Status,`$_.Count }) -join ';'; " +
       "[bool](Get-Command ConvertTo-BrewSlug -ErrorAction SilentlyContinue)"
$out = & $ps -NoProfile -Command $cmd 2>&1
Report ("$out" -match 'CANCELLED=1;PAID=2;PENDING=1') 'installed module imports in a clean session and returns the summary'
Report ($out[-1] -eq 'False') 'private function is not visible outside the module'
if ($fail) { Write-Host "$fail check(s) failed"; exit 1 }
Write-Host 'All checks passed'
