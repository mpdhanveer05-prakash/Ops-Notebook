---
lesson: C18-L25
type: solution
---

# L25 Solution — Cost management for Brewbase

```bash
RG="brewbase-dev-shared-rg"
SUBSCRIPTION=$(az account show --query id -o tsv)
STORAGE="brewbasecostexports"
ACCT_RG="brewbase-dev-data-rg"

# 1. Create a monthly budget for the subscription
az consumption budget create \
  --budget-name brewbase-dev-monthly \
  --amount 1000 \
  --time-grain Monthly \
  --start-date $(date +%Y-%m-01) \
  --end-date 2027-12-31 \
  --resource-group $RG \
  --notifications '[
    {"enabled":true,"operator":"GreaterThan","threshold":80,
     "contactEmails":["platform@brewbase.example"]},
    {"enabled":true,"operator":"GreaterThan","threshold":100,
     "contactEmails":["platform@brewbase.example"]}
  ]'

# 2. Create daily cost export to storage account
az storage account create \
  --resource-group $ACCT_RG \
  --name $STORAGE \
  --sku Standard_LRS \
  --https-only true

az costmanagement export create \
  --name brewbase-daily-cost-export \
  --scope /subscriptions/$SUBSCRIPTION \
  --type ActualCost \
  --recurrence Daily \
  --recurrence-period start=2026-11-01 end=2027-12-31 \
  --storage-account-id $(az storage account show \
    --resource-group $ACCT_RG --name $STORAGE --query id -o tsv) \
  --storage-container cost-exports \
  --storage-directory brewbase

# 3. Find orphaned public IPs using Resource Graph
az graph query -q "
  Resources
  | where type == 'microsoft.network/publicipaddresses'
  | where isnull(properties.ipConfiguration)
  | project name, resourceGroup, location, sku=sku.name
"

# 4. Delete orphaned public IPs (after verification)
# for each result above:
# az network public-ip delete --resource-group <rg> --name <name>

# 5. Enable Azure Hybrid Benefit on a Windows Server VM
az vm update \
  --resource-group brewbase-dev-app-rg \
  --name brewbase-dev-app-vm01 \
  --license-type Windows_Server

# 6. Tag all Brewbase resources for cost allocation
az resource list \
  --query "[?resourceGroup=='brewbase-dev-app-rg'].id" -o tsv \
  | xargs -I{} az tag update \
    --resource-id {} \
    --operation Merge \
    --tags environment=dev project=brewbase cost-centre=platform
```
