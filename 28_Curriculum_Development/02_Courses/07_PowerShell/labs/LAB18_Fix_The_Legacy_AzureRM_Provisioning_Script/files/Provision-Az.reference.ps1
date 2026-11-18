#Requires -Version 5.1
<#
.SYNOPSIS
    Creates the Brewbase lab resource group and storage account with the Az module, idempotently and tagged.
.DESCRIPTION
    Sign in BEFORE running this script (it never signs in itself, so it works the same interactively and in automation):
      interactive:        Connect-AzAccount
      no browser:         Connect-AzAccount -UseDeviceAuthentication
      Azure-hosted job:   Connect-AzAccount -Identity
      CI with federation: Connect-AzAccount -ServicePrincipal -Tenant <tenant> -ApplicationId <app> -FederatedToken <token>
    Run with -WhatIf first.
#>
[CmdletBinding(SupportsShouldProcess)]
param(
    [Parameter(Mandatory)][ValidatePattern('^[0-9a-fA-F]{8}(-[0-9a-fA-F]{4}){3}-[0-9a-fA-F]{12}$')][string]$SubscriptionId,
    [string]$Location = 'westeurope',
    [string]$ResourceGroupName = 'brewbase-lab-rg',
    [ValidatePattern('^[a-z0-9]{3,12}$')][string]$NamePrefix = 'brewlab',
    [string]$Owner = 'platform-team'
)
$ErrorActionPreference = 'Stop'

if (-not (Get-AzContext)) { throw 'Not signed in. Run Connect-AzAccount first (see the script help).' }
$null = Set-AzContext -SubscriptionId $SubscriptionId

# A stable, globally unique storage account name derived from the subscription id (3-24 lowercase letters and digits).
$sha = [Security.Cryptography.SHA1]::Create()
$hash = ($sha.ComputeHash([Text.Encoding]::UTF8.GetBytes($SubscriptionId)) | ForEach-Object { $_.ToString('x2') }) -join ''
$storageName = ($NamePrefix + $hash.Substring(0, 8))

$tags = @{ app = 'brewbase'; env = 'lab'; owner = $Owner; 'delete-by' = (Get-Date).AddDays(1).ToString('yyyy-MM-dd') }

$rg = Get-AzResourceGroup -Name $ResourceGroupName -ErrorAction SilentlyContinue
if (-not $rg) {
    if ($PSCmdlet.ShouldProcess($ResourceGroupName, 'Create resource group')) {
        $rg = New-AzResourceGroup -Name $ResourceGroupName -Location $Location -Tag $tags
        Write-Output "Created resource group $ResourceGroupName"
    }
}
else { Write-Output "Resource group $ResourceGroupName already exists" }

$sa = Get-AzStorageAccount -ResourceGroupName $ResourceGroupName -Name $storageName -ErrorAction SilentlyContinue
if (-not $sa) {
    if ($PSCmdlet.ShouldProcess($storageName, 'Create storage account')) {
        $sa = New-AzStorageAccount -ResourceGroupName $ResourceGroupName -Name $storageName -Location $Location -SkuName 'Standard_LRS' -Kind 'StorageV2' -Tag $tags
        Write-Output "Created storage account $storageName"
    }
}
else { Write-Output "Storage account $storageName already exists" }
