# C18-L02 Practical Assignment Hints

**Task 1 — User-assigned MI:**
- `az identity create --name brewbase-dev-worker-mi --resource-group brewbase-dev-shared-rg --location eastus`
- User-assigned MIs live in a resource group, independent of any compute resource

**Task 2 — SPs starting with "brewbase":**
- `az ad sp list --query "[?starts_with(displayName,'brewbase')]" -o table`

**Task 3 — Client secret expiry:**
- `az ad app credential list --id <appId>` returns `endDateTime` for each credential
- The `endDateTime` field is in ISO 8601 format; filter with JMESPath: `--query "[].{name:displayName,expiry:endDateTime}"`
