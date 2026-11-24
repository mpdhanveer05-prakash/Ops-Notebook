# LAB03 — Least-privilege access for the Brewbase team

**Course:** C18 Microsoft Azure Engineering  
**Lesson:** C18-L03  
**Tier:** cloud-free  
**Estimated time:** 45 minutes

## Objective

Assign scoped RBAC roles to the Brewbase groups and CI service principal, create the custom Worker Reader role, and verify that a developer cannot modify `network-rg`.

## Prerequisites

- Completed LAB01-LAB02
- Owner or User Access Administrator on the subscription

## Steps

### 1. Assign roles to groups

```bash
SUB_ID=$(az account show --query id -o tsv)
DEV_GROUP_ID=$(az ad group show --group "brewbase-developers" --query id -o tsv)
ADMIN_GROUP_ID=$(az ad group show --group "brewbase-admins" --query id -o tsv)
READER_GROUP_ID=$(az ad group show --group "brewbase-readers" --query id -o tsv)

# Admins: Owner on subscription
az role assignment create --assignee $ADMIN_GROUP_ID --role "Owner" \
  --scope "/subscriptions/$SUB_ID"

# Developers: Contributor on app-rg and data-rg; Reader on network-rg
az role assignment create --assignee $DEV_GROUP_ID --role "Contributor" \
  --scope "/subscriptions/$SUB_ID/resourceGroups/brewbase-dev-app-rg"
az role assignment create --assignee $DEV_GROUP_ID --role "Contributor" \
  --scope "/subscriptions/$SUB_ID/resourceGroups/brewbase-dev-data-rg"
az role assignment create --assignee $DEV_GROUP_ID --role "Reader" \
  --scope "/subscriptions/$SUB_ID/resourceGroups/brewbase-dev-network-rg"

# Readers: Reader on all RGs
az role assignment create --assignee $READER_GROUP_ID --role "Reader" \
  --scope "/subscriptions/$SUB_ID"
```

### 2. Assign Contributor to CI service principal on app-rg

```bash
APP_ID=$(az ad app list --display-name "brewbase-ci" --query "[0].appId" -o tsv)
SP_ID=$(az ad sp show --id $APP_ID --query id -o tsv)
az role assignment create --assignee $SP_ID --role "Contributor" \
  --scope "/subscriptions/$SUB_ID/resourceGroups/brewbase-dev-app-rg"
```

### 3. Create custom Worker Reader role

```bash
cat > /tmp/brewbase-worker-reader.json << EOF
{
  "Name": "Brewbase Worker Reader",
  "Description": "Read blobs in brewbase-dev-data-rg storage accounts",
  "Actions": [],
  "NotActions": [],
  "DataActions": ["Microsoft.Storage/storageAccounts/blobServices/containers/blobs/read"],
  "NotDataActions": [],
  "AssignableScopes": ["/subscriptions/$SUB_ID/resourceGroups/brewbase-dev-data-rg"]
}
EOF
az role definition create --role-definition @/tmp/brewbase-worker-reader.json
```

### 4. Verify assignments

```bash
az role assignment list --resource-group brewbase-dev-app-rg \
  --query "[].{principal:principalName,role:roleDefinitionName}" -o table
az role definition list --name "Brewbase Worker Reader" --query "[].name" -o table
```

## Verification

- Developers group appears as Contributor on app-rg
- Custom role `Brewbase Worker Reader` exists in the subscription
- A test user with Reader-only access cannot delete the app-rg

## Clean up

Keep all role assignments — they are used throughout the course.
