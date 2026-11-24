# LAB01 — A subscription with a budget, a convention and a CLI

**Course:** C18 Microsoft Azure Engineering  
**Lesson:** C18-L01  
**Tier:** cloud-free  
**Estimated time:** 30 minutes

## Objective

Create the three Brewbase resource groups with consistent tags and set a $5/month budget with an 80 % email alert.

## Prerequisites

- Azure subscription (free trial or pay-as-you-go)
- Azure CLI installed and authenticated (`az login`)

## Steps

### 1. Set the active subscription

```bash
az account list --output table
az account set --subscription "<your-subscription-name-or-id>"
az account show --query "{name:name,id:id}"
```

### 2. Create the three resource groups

```bash
az group create --name brewbase-dev-network-rg --location eastus \
  --tags env=dev team=platform project=brewbase
az group create --name brewbase-dev-app-rg     --location eastus \
  --tags env=dev team=backend project=brewbase
az group create --name brewbase-dev-data-rg    --location eastus \
  --tags env=dev team=data project=brewbase
```

### 3. Verify

```bash
az group list --query "[?tags.project=='brewbase'].{name:name,location:location}" -o table
```

Expected: three resource groups, all in `eastus`.

### 4. Set a budget

Navigate to the Azure Portal → Cost Management → Budgets → + Add:
- Name: `brewbase-dev-5usd`
- Budget amount: $5
- Reset period: Monthly
- Alert condition: 80 % of budget → email `<your-email>`

Or via CLI:

```bash
az consumption budget create \
  --budget-name brewbase-dev-5usd \
  --amount 5 \
  --category Cost \
  --time-grain Monthly \
  --start-date $(date +%Y-%m-01) \
  --end-date 2026-12-31 \
  --notification-key alert80 \
  --notification-enabled true \
  --notification-threshold 80 \
  --notification-operator GreaterThan \
  --contact-emails "you@example.com"
```

## Verification

- `az group list --query "[?tags.project=='brewbase']" -o table` returns 3 rows
- Portal → Cost Management → Budgets shows `brewbase-dev-5usd` active

## Clean up

Do **not** delete these resource groups — they are used in all subsequent labs.
