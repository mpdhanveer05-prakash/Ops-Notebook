# LEGACY provisioning script from the AzureRM era (2018). Do not run it against a real subscription.
# It fails today: the AzureRM module is retired, the subscription id is hard-coded, nothing is tagged,
# and a second run fails because the resource group already exists.
Login-AzureRmAccount
Select-AzureRmSubscription -SubscriptionId '11111111-2222-3333-4444-555555555555'

$rg = 'brewbase-lab-rg'
New-AzureRmResourceGroup -Name $rg -Location 'westeurope'
New-AzureRmStorageAccount -ResourceGroupName $rg -Name 'brewbaselabstore001' -Location 'westeurope' -Type 'Standard_LRS'
Write-Output 'Done'
