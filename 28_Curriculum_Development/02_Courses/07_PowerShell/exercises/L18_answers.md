# C07-L18 Automating Azure with the Az module: knowledge check answers

1. **c) `Connect-AzAccount -ServicePrincipal -FederatedToken $token`.** Workload identity federation lets the pipeline present a short-lived token from GitHub's OIDC provider that the app registration has been configured to trust, so no password or secret is stored anywhere. (a) needs a person to answer an MFA prompt; (b) needs a person to enter a device code; (d) stores a password, which is exactly what the question rules out.

2. **Az versus Graph.** The Az module manages *Azure resources* through Azure Resource Manager: resource groups, storage accounts, VMs, networks, role assignments. Microsoft Graph PowerShell (`Connect-MgGraph`, `Mg*` cmdlets) manages *directory and Microsoft 365 objects* in Microsoft Entra ID: users, groups, applications, sign-in settings. They use different modules, different sign-ins and different permissions. Microsoft Graph PowerShell (or Microsoft Entra PowerShell) replaced the retired **AzureAD** and **MSOnline** modules; Azure AD itself was renamed Microsoft Entra ID.

3. **Name already taken.** Storage account names are unique across all of Azure, not just your subscription. A hard-coded name worked last month because nobody else had it (or you owned it and it had been deleted); now another tenant registered it. Make the name safe by deriving it deterministically from something unique to you, for example a prefix plus a hash of the subscription ID (as the lab does), validate that it is 3 to 24 lowercase letters and digits, and look the account up in *your* resource group first so a rerun finds your own account instead of trying to create it again.

4. **Idempotent create.**

   ```powershell
   $rg = Get-AzResourceGroup -Name $name -ErrorAction SilentlyContinue
   if (-not $rg) {
       if ($PSCmdlet.ShouldProcess($name, 'Create resource group')) {
           $rg = New-AzResourceGroup -Name $name -Location $location -Tag $tags
       }
   }
   ```

   `-ErrorAction SilentlyContinue` is on the *Get* only, to turn "does not exist" into `$null`. The create stays strict so real failures stop the script. `ShouldProcess` makes `-WhatIf` print the plan.

5. **Conversion.**

   ```powershell
   # Sign in outside the script: Connect-AzAccount (or device code, managed identity, federation)
   if (-not (Get-AzContext)) { throw 'Run Connect-AzAccount first' }
   $sa = Get-AzStorageAccount -ResourceGroupName rg1 -Name acct1 -ErrorAction SilentlyContinue
   if (-not $sa) {
       New-AzStorageAccount -ResourceGroupName rg1 -Name acct1 -Location westeurope -SkuName Standard_LRS -Kind StorageV2 -Tag @{ owner = 'platform-team'; env = 'lab' }
   }
   ```

   Changes: AzureRm to Az in the cmdlet name; `-Type` to `-SkuName`; no login inside the script; get-then-create; tags added (and `-Kind StorageV2` stated explicitly instead of relying on defaults). The resource group `rg1` must exist, which is created with the same pattern.

6. **Authorisation.** The error text `AuthorizationFailed ... does not have authorization to perform action ...` means the identity *was* authenticated (a valid token was issued) but has no role that allows that action on that scope. Check: which identity is the pipeline using (`Get-AzContext`), which roles it has on the subscription or on the scope in the message (`Get-AzRoleAssignment -ObjectId <id>`), and whether the role includes `Microsoft.Resources/subscriptions/resourcegroups/write` (Contributor does; Reader does not). Grant the least role at the narrowest scope, and wait a minute or two for it to take effect. An authentication problem would say that no token could be obtained or the tenant or credential was invalid.

7. **Decision.** (a) **Bicep** (or Terraform): declarative, long-lived infrastructure with a built-in preview (`what-if`). (b) **Az PowerShell**: `Get-AzVM` returns objects, so `Where-Object { -not $_.Tags['owner'] } | Export-Csv` is natural. (c) **Azure CLI**: `az account show --query name -o tsv` is a one-liner that fits a Bash script. (Any argument based on the team's existing tools is acceptable if it is reasoned.)

8. **Proof of cleanup.** `Get-AzResource -ResourceGroupName brewbase-lab-rg` should return nothing (or an error that the group does not exist), and `Get-AzResourceGroup -Name brewbase-lab-rg -ErrorAction SilentlyContinue` should return `$null`. Look at cost analysis the next day because billing data is reported with a delay of hours, and because resources can exist outside that group (another group, another subscription); a tag query across the subscription (`Get-AzResource -Tag @{ app = 'brewbase' }`) catches strays. Remember that a budget alert tells you spending happened; it does not stop it.
