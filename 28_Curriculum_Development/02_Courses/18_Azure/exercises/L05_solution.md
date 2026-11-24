# C18-L05 Practical Assignment Solution

## Task 1

```bash
# Create Reader user (replace <domain> with your tenant domain)
az ad user create --display-name "Test Reader" \
  --user-principal-name "testreader@<domain>" \
  --password "TestRead1!" --force-change-password-next-sign-in false
USER_ID=$(az ad user show --id "testreader@<domain>" --query id -o tsv)
az role assignment create --assignee $USER_ID --role "Reader" \
  --scope "/subscriptions/$(az account show --query id -o tsv)/resourceGroups/brewbase-dev-app-rg"
# Operations to test (as the Reader user via az login --user):
# PASS: az resource list --resource-group brewbase-dev-app-rg
# PASS: az group show --name brewbase-dev-app-rg
# FAIL: az group delete --name brewbase-dev-app-rg → AuthorizationFailed
# FAIL: az storage account create ... → AuthorizationFailed
# FAIL: az role assignment create ... → AuthorizationFailed
```

## Task 2

```bash
# Find HTTPS-only policy
POL_ID=$(az policy definition list \
  --query "[?contains(displayName,'Secure transfer to storage accounts should be enabled')].id|[0]" -o tsv)
az policy assignment create \
  --name "audit-https-only" \
  --policy $POL_ID \
  --scope "/subscriptions/$(az account show --query id -o tsv)" \
  --enforcement-mode DoNotEnforce
# After 15 min:
az policy state summarize \
  --query "policyAssignments[?contains(policyAssignmentId,'audit-https-only')].results"
```

## Task 3

```bash
#!/bin/bash
set -euo pipefail
RG="brewbase-dev-data-rg"
LOCK="brewbase-data-nodelete"

reapply_lock() {
  az lock create --name "$LOCK" --resource-group "$RG" --lock-type CanNotDelete \
    --notes "Protect production data" 2>/dev/null && echo "Lock re-applied" || echo "WARNING: lock re-application failed!"
}
trap reapply_lock EXIT

echo "Removing lock..."
az lock delete --name "$LOCK" --resource-group "$RG"

echo "Performing update..."
# az storage account update ... (your actual update here)
sleep 2  # simulate work

echo "Lock will be re-applied by trap on exit."
```
