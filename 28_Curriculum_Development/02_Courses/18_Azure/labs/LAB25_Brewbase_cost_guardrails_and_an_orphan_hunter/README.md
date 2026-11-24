# LAB25 — Brewbase cost guardrails and an orphan hunter

**Course:** C18 Microsoft Azure Engineering  
**Lesson:** C18-L25  
**Tier:** cloud-free  
**Estimated time:** 60 minutes

## Objective

Create a monthly subscription budget with 80% and 100% alert thresholds, set up a daily cost export, run Resource Graph queries to find orphaned public IPs and unattached disks, and tag all Brewbase resources with `cost-centre=platform`.

## Prerequisites

- An Azure subscription with Brewbase resources from previous labs

## Steps

### 1. Create a subscription budget

```bash
SUBSCRIPTION=$(az account show --query id -o tsv)
az consumption budget create \
  --budget-name brewbase-dev-monthly \
  --amount 100 \
  --time-grain Monthly \
  --start-date $(date +%Y-%m-01) \
  --end-date 2027-12-31 \
  --notifications '[
    {"enabled":true,"operator":"GreaterThan","threshold":80,
     "contactEmails":["your-email@example.com"]},
    {"enabled":true,"operator":"GreaterThan","threshold":100,
     "contactEmails":["your-email@example.com"]}
  ]'
```

### 2. Set up a daily cost export

```bash
RG="brewbase-dev-data-rg"
STORAGE="brewbasecostexport$(openssl rand -hex 4)"
az storage account create \
  --resource-group $RG --name $STORAGE --sku Standard_LRS --https-only true

az costmanagement export create \
  --name brewbase-daily-export \
  --scope /subscriptions/$SUBSCRIPTION \
  --type ActualCost --recurrence Daily \
  --recurrence-period start=$(date +%Y-%m-01) end=2027-12-31 \
  --storage-account-id $(az storage account show \
    --resource-group $RG --name $STORAGE --query id -o tsv) \
  --storage-container cost-exports --storage-directory brewbase
```

### 3. Find orphaned public IPs

```bash
az graph query -q "
  Resources
  | where type == 'microsoft.network/publicipaddresses'
  | where isnull(properties.ipConfiguration)
  | project name, resourceGroup, location, sku=sku.name
"
# Delete any found:
# az network public-ip delete --resource-group <rg> --name <name>
```

### 4. Find unattached managed disks

```bash
az graph query -q "
  Resources
  | where type == 'microsoft.compute/disks'
  | where properties.diskState == 'Unattached'
  | project name, resourceGroup, sizeGB=properties.diskSizeGB
"
```

### 5. Tag all Brewbase resources

```bash
for RG_NAME in brewbase-dev-app-rg brewbase-dev-data-rg brewbase-dev-network-rg brewbase-dev-shared-rg; do
  az resource list --resource-group $RG_NAME --query "[].id" -o tsv \
    | xargs -I{} az tag update --resource-id {} \
      --operation Merge \
      --tags environment=dev project=brewbase cost-centre=platform
done
```

### 6. Verify budget created

```bash
az consumption budget list --query "[?name=='brewbase-dev-monthly'].{name:name,amount:amount}" -o table
# Expected: budget with amount 100
```

## Verification

- Budget created with 80% and 100% thresholds
- Daily cost export configured
- Resource Graph orphan queries return 0 results after cleanup
- Tags applied to all Brewbase resources

## Clean up

No separate clean up — resources shared with subsequent labs.
