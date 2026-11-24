# LAB05 — Five Brewbase deployments that fail

**Course:** C18 Microsoft Azure Engineering  
**Lesson:** C18-L05  
**Tier:** cloud-free  
**Estimated time:** 60 minutes

## Objective

Work through five pre-configured failure scenarios, identify the root cause for each, and apply the correct fix. Document findings in `diagnosis_log.md`.

## Prerequisites

- Completed LAB01-LAB04 (governance baseline in place)

## Scenario Setup

Before starting, run this script to introduce the five failures:

```bash
# (Run as Owner — these create intentional misconfiguration)
SUB_ID=$(az account show --query id -o tsv)

# Scenario 1: Reader-only user tries to deploy
az ad group create --display-name "brewbase-readonly-test" --mail-nickname "brewbase-readonly-test"
# (Add yourself as a test user with Reader only — see step 1 below)

# Scenario 2: Policy blocks deployment (already set up from LAB04)

# Scenario 3: Lock blocks deletion
# (data-rg lock already in place from LAB04)

# Scenario 4: CI service principal lacks roleAssignment permission
# (Already configured from LAB03 — Contributor only, no roleAssignments/write)

# Scenario 5: Wrong region
echo "Setup complete. Scenarios 2, 3, 4, 5 use existing configuration."
```

## Scenarios

### Scenario 1 — AuthorizationFailed (RBAC)

**Setup:** You have Reader on `brewbase-dev-app-rg` only.  
**Action:** `az group delete --name brewbase-dev-app-rg`  
**Expected error:** `AuthorizationFailed`  
**Diagnosis:** `az role assignment list --assignee <your-id> --all`  
**Fix:** Add Contributor assignment scoped to `app-rg`.

### Scenario 2 — RequestDisallowedByPolicy (missing tag)

**Setup:** env-tag Deny policy from LAB04.  
**Action:** `az storage account create --name brewtest --resource-group brewbase-dev-app-rg --location eastus --sku Standard_LRS`  
**Expected error:** `RequestDisallowedByPolicy`  
**Diagnosis:** Error message names the policy assignment.  
**Fix:** Add `--tags env=dev team=backend project=brewbase`.

### Scenario 3 — ScopeLocked (CanNotDelete)

**Setup:** CanNotDelete lock on `data-rg`.  
**Action:** `az group delete --name brewbase-dev-data-rg`  
**Expected error:** `ScopeLocked`  
**Diagnosis:** `az lock list --resource-group brewbase-dev-data-rg`  
**Fix:** Remove lock, make change, re-add lock.

### Scenario 4 — AuthorizationFailed (missing roleAssignments/write)

**Setup:** CI SP has Contributor on app-rg (from LAB03).  
**Action:** As the CI SP: `az role assignment create --assignee <id> --role "Reader" --scope ...`  
**Expected error:** `AuthorizationFailed` on `Microsoft.Authorization/roleAssignments/write`  
**Fix:** Create a custom role adding that specific action, scoped to app-rg.

### Scenario 5 — RequestDisallowedByPolicy (wrong region)

**Setup:** Allowed-locations policy from LAB04.  
**Action:** `az group create --name test-rg --location westus`  
**Expected error:** `RequestDisallowedByPolicy`  
**Fix:** Change `--location` to `eastus` or `eastus2`.

## Verification

Create `diagnosis_log.md` with this table:

| Scenario | Error code | Root cause | Fix applied |
|---|---|---|---|
| 1 | AuthorizationFailed | Missing Contributor on app-rg | Added Contributor at app-rg scope |
| 2 | RequestDisallowedByPolicy | Missing env tag | Added env tag to resource creation |
| 3 | ScopeLocked | CanNotDelete lock on data-rg | Removed lock, made change, re-added lock |
| 4 | AuthorizationFailed | Missing roleAssignments/write | Added custom role with that action |
| 5 | RequestDisallowedByPolicy | Region westus not in allowed list | Changed region to eastus |
