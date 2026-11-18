#Requires -Version 5.1
# Runs the real in-box DSC Registry resource implementation (Get/Test/Set functions) without the LCM, so it needs
# no administrator rights. It writes one value under HKCU:\Software\C07Lab and prints the sequence of Test results.
[CmdletBinding()]
param([switch]$KeepKey)
$ErrorActionPreference = 'Stop'
$base = (Get-Module -ListAvailable PSDesiredStateConfiguration | Select-Object -First 1).ModuleBase
$mod = Join-Path $base 'DSCResources\MSFT_RegistryResource\MSFT_RegistryResource.psm1'
Import-Module $mod -Force -Prefix Reg
$p = @{ Key = 'HKEY_CURRENT_USER\Software\C07Lab'; ValueName = 'Role'; ValueData = 'web'; ValueType = 'String'; Ensure = 'Present' }
$seq = [ordered]@{}
try {
    $seq['1 start (nothing exists)'] = Test-RegTargetResource @p
    Set-RegTargetResource @p
    $seq['2 after first Set'] = Test-RegTargetResource @p
    $seq['3 second Test, no change'] = Test-RegTargetResource @p
    Set-ItemProperty -Path 'HKCU:\Software\C07Lab' -Name Role -Value 'db'
    $seq['4 after manual drift'] = Test-RegTargetResource @p
    Set-RegTargetResource @p
    $seq['5 after reapply'] = Test-RegTargetResource @p
}
finally {
    if (-not $KeepKey -and (Test-Path 'HKCU:\Software\C07Lab')) { Remove-Item -Path 'HKCU:\Software\C07Lab' -Recurse }
}
$seq.GetEnumerator() | ForEach-Object { '{0,-28} Test = {1}' -f $_.Key, $_.Value }
