# LAB02 — Brewbase identities in Entra ID

**Course:** C18 Microsoft Azure Engineering  
**Lesson:** C18-L02  
**Tier:** cloud-free  
**Estimated time:** 30 minutes

## Objective

Create the three Brewbase Entra ID groups, register the `brewbase-ci` application, inspect its service principal, and document which identity each Brewbase service will use.

## Prerequisites

- Completed LAB01
- User Administrator or Global Administrator role in the Entra tenant

## Steps

### 1. Create Entra groups

```bash
az ad group create --display-name "brewbase-admins"     --mail-nickname "brewbase-admins"
az ad group create --display-name "brewbase-developers" --mail-nickname "brewbase-developers"
az ad group create --display-name "brewbase-readers"    --mail-nickname "brewbase-readers"
az ad group list --query "[?contains(displayName,'brewbase')].{name:displayName}" -o table
```

### 2. Register the CI application

```bash
az ad app create --display-name "brewbase-ci"
APP_ID=$(az ad app list --display-name "brewbase-ci" --query "[0].appId" -o tsv)
echo "App ID: $APP_ID"
```

### 3. Create the service principal

```bash
az ad sp create --id $APP_ID
az ad sp show --id $APP_ID --query "{displayName:displayName,id:id,appId:appId}" -o table
```

### 4. Create a user-assigned managed identity

```bash
az identity create \
  --name brewbase-dev-worker-mi \
  --resource-group brewbase-dev-shared-rg \
  --location eastus \
  --tags env=dev team=backend project=brewbase
```

### 5. Document identity plan

Create `identity_plan.md` in your working directory:

```markdown
| Service         | Identity type        | Identity name           |
|-----------------|----------------------|-------------------------|
| orders-api      | System-assigned MI   | (created with the app)  |
| inventory-api   | System-assigned MI   | (created with the app)  |
| worker          | User-assigned MI     | brewbase-dev-worker-mi  |
| CI/CD pipeline  | Service principal    | brewbase-ci             |
```

## Verification

- `az ad group list --query "[?contains(displayName,'brewbase')]"` returns 3 groups
- `az ad sp show --id $APP_ID` returns the service principal
- `az identity show --name brewbase-dev-worker-mi --resource-group brewbase-dev-shared-rg` returns the MI

## Clean up

Keep all identities — they are used in subsequent labs. The `brewbase-ci` service principal will be assigned RBAC in LAB03.
