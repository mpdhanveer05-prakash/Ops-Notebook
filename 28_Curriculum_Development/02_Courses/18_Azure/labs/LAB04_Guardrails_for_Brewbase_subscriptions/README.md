# LAB04 — Guardrails for Brewbase subscriptions

**Course:** C18 Microsoft Azure Engineering  
**Lesson:** C18-L04  
**Tier:** cloud-free  
**Estimated time:** 45 minutes

## Objective

Assign the tag and location policies, apply CanNotDelete locks to `network-rg` and `data-rg`, and verify that a resource without an `env` tag is denied.

## Prerequisites

- Completed LAB01-LAB03
- Owner or Policy Contributor on the subscription

## Steps

### 1. Create the env-tag Deny policy

```bash
SUB_ID=$(az account show --query id -o tsv)
cat > /tmp/require-env-tag.json << 'EOF'
{
  "mode": "All",
  "policyRule": {
    "if": {"field": "tags['env']", "exists": "false"},
    "then": {"effect": "Deny"}
  }
}
EOF
az policy definition create \
  --name "brewbase-require-env-tag" \
  --display-name "Require env tag on all resources" \
  --rules /tmp/require-env-tag.json --mode All
az policy assignment create \
  --name "require-env-tag-brewbase" \
  --policy "brewbase-require-env-tag" \
  --scope "/subscriptions/$SUB_ID"
```

### 2. Assign allowed-locations policy (built-in)

```bash
az policy assignment create \
  --name "allowed-locations-brewbase" \
  --policy "e56962a6-4747-49cd-b67b-bf8b01975c4f" \
  --scope "/subscriptions/$SUB_ID" \
  --params '{"listOfAllowedLocations":{"value":["eastus","eastus2"]}}'
```

### 3. Apply CanNotDelete locks

```bash
az lock create --name brewbase-network-nodelete \
  --resource-group brewbase-dev-network-rg --lock-type CanNotDelete
az lock create --name brewbase-data-nodelete \
  --resource-group brewbase-dev-data-rg --lock-type CanNotDelete
az lock list --resource-group brewbase-dev-network-rg -o table
az lock list --resource-group brewbase-dev-data-rg    -o table
```

### 4. Test the env-tag policy

```bash
# Wait 5-10 minutes for policy propagation, then:
az storage account create \
  --name brewbasepolicytest$RANDOM \
  --resource-group brewbase-dev-app-rg \
  --location eastus --sku Standard_LRS
# Expected: RequestDisallowedByPolicy (missing env tag)

# With tag — should succeed:
az storage account create \
  --name brewbasepolicytag$RANDOM \
  --resource-group brewbase-dev-app-rg \
  --location eastus --sku Standard_LRS \
  --tags env=dev team=backend project=brewbase
```

## Verification

- `az lock list --resource-group brewbase-dev-data-rg` shows the lock
- Creating a resource without `env` tag returns `RequestDisallowedByPolicy`
- Creating a resource in `westus` returns `RequestDisallowedByPolicy`

## Clean up

Keep the locks and policies — they are part of the Brewbase governance baseline for all subsequent labs. Delete the test storage account after verification.
