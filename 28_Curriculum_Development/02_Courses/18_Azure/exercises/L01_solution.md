# C18-L01 Practical Assignment Solution

## Task 1

```bash
az group create \
  --name brewbase-dev-shared-rg \
  --location eastus \
  --tags env=dev team=platform project=brewbase
az group show --name brewbase-dev-shared-rg --query "{name:name,state:properties.provisioningState}"
```

## Task 2

Use the Portal to add a second alert (100 %) to the existing budget, or delete and recreate:

```bash
# Delete existing budget
az consumption budget delete --budget-name brewbase-dev-5usd

# Recreate with two notification conditions (Portal is easier for multi-condition budgets)
# CLI creates one condition at a time; use Portal for the second threshold
```

## Task 3

```bash
az group list --query "[?tags.project=='brewbase'].{name:name,location:location}" -o table
```

Expected output:

```
Name                          Location
----------------------------  ----------
brewbase-dev-network-rg       eastus
brewbase-dev-app-rg           eastus
brewbase-dev-data-rg          eastus
brewbase-dev-shared-rg        eastus
```
