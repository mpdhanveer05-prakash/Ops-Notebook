# C18-L06 Practical Assignment Solution

## Task 1

```bash
RG="brewbase-dev-network-rg"
# Create ASG
az network asg create --resource-group $RG --name asg-app --location eastus
# Update data-nsg rule to use ASG instead of CIDR
az network nsg rule update --resource-group $RG --nsg-name data-nsg \
  --name AllowPostgresFromApp \
  --source-address-prefixes "" \
  --source-asgs asg-app
```

## Task 2

```bash
# Create storage account for flow logs
az storage account create \
  --name brewbaseflowlogs$RANDOM \
  --resource-group brewbase-dev-network-rg \
  --location eastus --sku Standard_LRS --tags env=dev
SA_ID=$(az storage account list --resource-group brewbase-dev-network-rg \
  --query "[0].id" -o tsv)
# Enable flow logs (Network Watcher must exist in eastus)
NSG_ID=$(az network nsg show --resource-group brewbase-dev-network-rg \
  --name data-nsg --query id -o tsv)
az network watcher flow-log create \
  --resource-group NetworkWatcherRG \
  --name data-nsg-flowlog \
  --nsg $NSG_ID \
  --storage-account $SA_ID \
  --retention 7 \
  --enabled true
```

## Task 3

```bash
# (Requires a VM in app-subnet; substitute real IDs)
az network watcher test-ip-flow \
  --resource-group brewbase-dev-app-rg \
  --vm brewbase-dev-app-vm01 \
  --direction Outbound \
  --protocol TCP \
  --local 10.10.2.4:1234 \
  --remote 10.10.3.4:5432
# Expected: Allow (app → data-subnet port 5432)

az network watcher test-ip-flow \
  --resource-group brewbase-dev-app-rg \
  --vm brewbase-dev-web-vm01 \
  --direction Outbound \
  --protocol TCP \
  --local 10.10.1.4:1234 \
  --remote 10.10.3.4:5432
# Expected: Deny (web-subnet → data-subnet blocked by data-nsg)
```
