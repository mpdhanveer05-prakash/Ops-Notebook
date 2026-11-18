#Requires -Version 5.1
<#
.SYNOPSIS
    Deletes the Brewbase lab resource group and proves that nothing billable remains.
#>
[CmdletBinding(SupportsShouldProcess)]
param(
    [string]$ResourceGroupName = 'brewbase-lab-rg'
)
$ErrorActionPreference = 'Stop'
if (-not (Get-AzContext)) { throw 'Not signed in. Run Connect-AzAccount first.' }

$rg = Get-AzResourceGroup -Name $ResourceGroupName -ErrorAction SilentlyContinue
if ($rg) {
    if ($PSCmdlet.ShouldProcess($ResourceGroupName, 'Delete resource group and everything in it')) {
        Remove-AzResourceGroup -Name $ResourceGroupName -Force | Out-Null
    }
}
$left = @(Get-AzResource -ResourceGroupName $ResourceGroupName -ErrorAction SilentlyContinue)
$stillThere = Get-AzResourceGroup -Name $ResourceGroupName -ErrorAction SilentlyContinue
if ($left.Count -eq 0 -and -not $stillThere) { Write-Output "Verified: $ResourceGroupName and its resources are gone" }
else { Write-Output "NOT CLEAN: $($left.Count) resource(s) or the group remain in $ResourceGroupName"; exit 1 }
