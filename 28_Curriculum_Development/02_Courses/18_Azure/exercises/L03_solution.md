# C18-L03 Practical Assignment Solution

## Task 1

```bash
SUB_ID=$(az account show --query id -o tsv)
ADMIN_GROUP_ID=$(az ad group show --group "brewbase-admins" --query id -o tsv)
az role assignment create \
  --assignee $ADMIN_GROUP_ID \
  --role "Owner" \
  --scope "/subscriptions/$SUB_ID"
az role assignment list --assignee $ADMIN_GROUP_ID --role "Owner" \
  --query "[].{role:roleDefinitionName,scope:scope}" -o table
```

## Task 2

```bash
DEV_GROUP_ID=$(az ad group show --group "brewbase-developers" --query id -o tsv)
# Remove subscription-level Contributor (if any)
az role assignment delete --assignee $DEV_GROUP_ID --role "Contributor" \
  --scope "/subscriptions/$SUB_ID" 2>/dev/null || true
# Create scoped to app-rg only
az role assignment create \
  --assignee $DEV_GROUP_ID \
  --role "Contributor" \
  --scope "/subscriptions/$SUB_ID/resourceGroups/brewbase-dev-app-rg"
```

## Task 3

```bash
az role assignment list --all \
  --query "[?principalType=='ServicePrincipal'].{role:roleDefinitionName,principal:principalName,scope:scope}" \
  -o table
```

Over-privileged flags: `Owner` at subscription scope (`/subscriptions/<id>`), or `Contributor` at management group scope.
