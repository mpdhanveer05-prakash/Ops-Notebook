# C18-L04 Practical Assignment Solution

## Task 1

```bash
# Get policy definition IDs
ENV_POL=$(az policy definition show --name "brewbase-require-env-tag" --query id -o tsv)
LOC_POL=$(az policy assignment show --name "allowed-locations-brewbase" --query policyDefinitionId -o tsv)

# Create initiative
az policy set-definition create \
  --name "brewbase-baseline" \
  --display-name "Brewbase Governance Baseline" \
  --definitions "[{\"policyDefinitionId\":\"$ENV_POL\"},{\"policyDefinitionId\":\"$LOC_POL\"}]"

# Assign initiative
SUB_ID=$(az account show --query id -o tsv)
az policy assignment create \
  --name "brewbase-baseline-assignment" \
  --policy-set-definition "brewbase-baseline" \
  --scope "/subscriptions/$SUB_ID"
```

## Task 2

```bash
# Create test resource group and apply ReadOnly lock
az group create --name brewbase-lock-test-rg --location eastus --tags env=dev
az lock create --name test-readonly --resource-group brewbase-lock-test-rg --lock-type ReadOnly
# Attempt to create a resource — expect ScopeLocked
az storage account create --name brewlocktest --resource-group brewbase-lock-test-rg \
  --location eastus --sku Standard_LRS --tags env=dev
# Clean up
az lock delete --name test-readonly --resource-group brewbase-lock-test-rg
az group delete --name brewbase-lock-test-rg --yes
```

## Task 3

```bash
az policy state summarize --subscription $(az account show --query id -o tsv) \
  --query "{compliant:results.resourceDetails[?complianceState=='Compliant'].count|[0],noncompliant:results.resourceDetails[?complianceState=='NonCompliant'].count|[0]}"
```
