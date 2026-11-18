# Offline stand-ins for the handful of Az cmdlets the lab scripts use, so the logic can be checked with no Azure account.
# The parameter lists copy the real cmdlets' parameters that matter here: a script that passes -Type to
# New-AzStorageAccount, or that calls an AzureRM cmdlet, fails against these stubs just as it would against Az.
# State lives in $global:AzMock (resource groups, storage accounts, call log). NOT a replacement for the real module.
function Reset-AzMock {
    $global:AzMock = @{ Context = [pscustomobject]@{ Account = 'student@example.invalid'; Subscription = $null }; Groups = @{}; Storage = @{}; Calls = (New-Object System.Collections.Generic.List[string]) }
}
function Get-AzContext { [CmdletBinding()] param() $global:AzMock.Context }
function Set-AzContext { [CmdletBinding()] param([Parameter(Mandatory)][string]$SubscriptionId) $global:AzMock.Calls.Add('Set-AzContext'); $global:AzMock.Context.Subscription = $SubscriptionId; $global:AzMock.Context }
function Get-AzResourceGroup {
    [CmdletBinding()] param([string]$Name)
    if (-not $Name) { return @($global:AzMock.Groups.Values) }
    if ($global:AzMock.Groups.ContainsKey($Name)) { $global:AzMock.Groups[$Name] } else { Write-Error "Provided resource group does not exist." }
}
function New-AzResourceGroup {
    [CmdletBinding()] param([Parameter(Mandatory)][string]$Name, [Parameter(Mandatory)][string]$Location, [hashtable]$Tag)
    $global:AzMock.Calls.Add('New-AzResourceGroup')
    $global:AzMock.Groups[$Name] = [pscustomobject]@{ ResourceGroupName = $Name; Location = $Location; Tags = $Tag }
    $global:AzMock.Groups[$Name]
}
function Get-AzStorageAccount {
    [CmdletBinding()] param([Parameter(Mandatory)][string]$ResourceGroupName, [Parameter(Mandatory)][string]$Name)
    $k = "$ResourceGroupName/$Name"
    if ($global:AzMock.Storage.ContainsKey($k)) { $global:AzMock.Storage[$k] } else { Write-Error "ResourceNotFound: storage account $Name" }
}
function New-AzStorageAccount {
    [CmdletBinding()]
    param([Parameter(Mandatory)][string]$ResourceGroupName, [Parameter(Mandatory)][string]$Name, [Parameter(Mandatory)][string]$Location,
          [Parameter(Mandatory)][ValidateSet('Standard_LRS', 'Standard_GRS', 'Standard_ZRS', 'Premium_LRS')][string]$SkuName, [string]$Kind = 'StorageV2', [hashtable]$Tag)
    if (-not $global:AzMock.Groups.ContainsKey($ResourceGroupName)) { Write-Error "ResourceGroupNotFound"; return }
    $global:AzMock.Calls.Add('New-AzStorageAccount')
    $global:AzMock.Storage["$ResourceGroupName/$Name"] = [pscustomobject]@{ StorageAccountName = $Name; ResourceGroupName = $ResourceGroupName; Sku = $SkuName; Tags = $Tag }
    $global:AzMock.Storage["$ResourceGroupName/$Name"]
}
function Get-AzResource {
    [CmdletBinding()] param([string]$ResourceGroupName)
    $global:AzMock.Storage.Values | Where-Object { $_.ResourceGroupName -eq $ResourceGroupName }
}
function Remove-AzResourceGroup {
    [CmdletBinding()] param([Parameter(Mandatory)][string]$Name, [switch]$Force)
    $global:AzMock.Calls.Add('Remove-AzResourceGroup')
    $global:AzMock.Groups.Remove($Name)
    foreach ($k in @($global:AzMock.Storage.Keys)) { if ($k -like "$Name/*") { $global:AzMock.Storage.Remove($k) } }
    $true
}
