# C18-L02 Practical Assignment Solution

## Task 1

```bash
az identity create \
  --name brewbase-dev-worker-mi \
  --resource-group brewbase-dev-shared-rg \
  --location eastus \
  --tags env=dev team=backend project=brewbase
az identity show --name brewbase-dev-worker-mi \
  --resource-group brewbase-dev-shared-rg \
  --query "{name:name,clientId:clientId,principalId:principalId}"
```

## Task 2

```bash
az ad sp list --query "[?starts_with(displayName,'brewbase')].{name:displayName,appId:appId}" -o table
```

## Task 3

```bash
APP_ID=$(az ad app list --display-name brewbase-ci --query "[0].appId" -o tsv)
az ad app credential list --id $APP_ID \
  --query "[].{keyId:keyId,expiry:endDateTime,hint:hint}" -o table
```

If the secret was created in this session and no expiry was specified, `endDateTime` will show 1 year from creation.
