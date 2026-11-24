---
id: C18-L05
title: "Troubleshooting: authorization and policy failures"
course: C18
module: C18-M1
lesson_number: 5
status: draft
validated_on: null
level: intermediate
type: hands-on
estimated_minutes: 90
---

## 1. Lesson introduction

A new Brewbase team member can't deploy. The CI pipeline gets a 403. A resource group refuses to delete. Each is a different identity or policy problem — and each has a systematic diagnosis path. This lesson teaches how to read Azure error messages, trace RBAC inheritance, interpret Policy denial reasons, and unlock stuck resources. Five real failure scenarios are reproduced and resolved.

## 2. Prerequisites

- Completed L01-L04 (subscription, groups, RBAC, and policies configured)
- Contributor on the subscription to introduce and fix faults

## 3. Learning objectives

By the end of this lesson you will be able to:

1. Interpret `AuthorizationFailed` and `RequestDisallowedByPolicy` error messages
2. Use the Azure Portal Activity Log and Azure CLI to trace who attempted what and why it failed
3. Check effective permissions for a user or service principal
4. Identify whether a failure is RBAC, Policy, or lock-related
5. Resolve five common Brewbase identity and policy failures

## 4. Conceptual explanation

### Error taxonomy

| Error code | Root cause |
|---|---|
| `AuthorizationFailed` | RBAC: principal lacks the required action on the scope |
| `RequestDisallowedByPolicy` | Azure Policy: Deny effect triggered |
| `ScopeLocked` | Resource lock prevents modification or deletion |
| `InsufficientAccountPermissions` | Entra ID operation requires a directory role (not RBAC) |
| `RoleAssignmentLimitExceeded` | 2,000 role assignments per subscription reached |

### Diagnosis sequence

```
1. Read the error message: note the error code, failed action, and scope
2. Check RBAC: az role assignment list + az role assignment check-access
3. Check Policy: az policy state list --filter "policyAssignmentId ne null"
4. Check locks: az lock list --resource-group <name>
5. Check Activity Log: Portal → Monitor → Activity Log, filter by time + status=Failed
```

### Effective access check

The Portal has a built-in "Check access" blade on any resource. The CLI equivalent:

```bash
az role assignment list --assignee <principal-id> --all \
  --query "[].{role:roleDefinitionName,scope:scope}" -o table
```

This shows inherited role assignments — scope `/subscriptions/...` applies everywhere below it.

## 5. Architecture and working principles

```mermaid
flowchart TD
    Request[ARM request] --> RBAC{RBAC check}
    RBAC -- Denied --> AuthFailed[AuthorizationFailed]
    RBAC -- Allowed --> Lock{Resource lock?}
    Lock -- Locked --> ScopeLocked[ScopeLocked]
    Lock -- No lock --> Policy{Policy evaluation}
    Policy -- Deny effect --> PolicyDenied[RequestDisallowedByPolicy]
    Policy -- Allowed --> Action[Action executed]
```

## 6. Real-world engineering examples

**Scenario 1 — wrong scope:** A developer was assigned Contributor on `brewbase-dev-app-rg` but tried to create a VNet in `brewbase-dev-network-rg`. The `AuthorizationFailed` error named the resource group: the fix was a Reader assignment on `network-rg`.

**Scenario 2 — policy propagation lag:** A team assigned a `Deny` policy for missing tags and immediately tried to create a resource with correct tags. The deployment failed with `RequestDisallowedByPolicy`. Investigation revealed the policy assignment hadn't propagated (up to 30 minutes). Waiting 10 minutes resolved it.

**Scenario 3 — Brewbase context:** The CI service principal was given Contributor on `app-rg` but the Container App deployment also creates a managed identity, which requires `Microsoft.Authorization/roleAssignments/write`. The pipeline failed until a targeted custom role with that action was added.

## 7. Technical demonstration

```bash
# Scenario A: reproduce AuthorizationFailed
# (run as a user with Reader on app-rg only)
az group delete --name brewbase-dev-app-rg
# Expected: AuthorizationFailed

# Scenario B: check effective access for a service principal
SP_ID=$(az ad sp show --id $(az ad app list --display-name brewbase-ci --query "[0].appId" -o tsv) --query id -o tsv)
az role assignment list --assignee $SP_ID --all \
  --query "[].{role:roleDefinitionName,scope:scope}" -o table

# Scenario C: reproduce RequestDisallowedByPolicy
# (create a resource without required env tag)
az storage account create \
  --name brewbasetest$RANDOM \
  --resource-group brewbase-dev-app-rg \
  --location eastus \
  --sku Standard_LRS
# Expected: RequestDisallowedByPolicy (missing env tag)

# Scenario D: reproduce ScopeLocked
az group delete --name brewbase-dev-data-rg
# Expected: ScopeLocked (CanNotDelete lock in place)

# Unlock, delete a child resource, re-lock
az lock delete --name brewbase-data-nodelete --resource-group brewbase-dev-data-rg
# ... make changes ...
az lock create --name brewbase-data-nodelete --resource-group brewbase-dev-data-rg \
  --lock-type CanNotDelete

# Scenario E: check Activity Log for failed operations
az monitor activity-log list \
  --resource-group brewbase-dev-app-rg \
  --start-time $(date -u -d "1 hour ago" +%Y-%m-%dT%H:%M:%SZ) \
  --query "[?status.value=='Failed'].{time:eventTimestamp,caller:caller,operation:operationName.value,error:properties.statusMessage}" \
  -o table
```

## 8. Hands-on lab

See [labs/LAB05_Five_Brewbase_deployments_that_fail/README.md](../labs/LAB05_Five_Brewbase_deployments_that_fail/README.md).

**Goal:** Work through five pre-configured failure scenarios, identify the root cause for each, and apply the correct fix.

**Success criteria:**
- Each of the five scenarios produces the expected error, then succeeds after the fix
- A `diagnosis_log.md` file documents: error code, root cause, and fix for each scenario

## 9. Common mistakes and troubleshooting

| Mistake | Symptom | Fix |
|---|---|---|
| Confusing RBAC scope with Policy scope | Fix RBAC but Policy still denies | Check both: role list and policy state list |
| Policy propagation lag | Resource denied even with correct tags | Wait 10-30 min; use `az policy state trigger-scan` |
| Removing lock then forgetting to re-add | Data-rg unprotected after maintenance | Script lock removal and re-addition together |
| Activity log retention | Events older than 90 days not visible | Export to Log Analytics for longer retention |
| `InsufficientAccountPermissions` on `az ad` commands | Cannot create users/groups from CLI | Use an account with User Administrator or Global Administrator role |

## 10. Best practices

1. **Always read the full error message** — `RequestDisallowedByPolicy` includes the policy name, the denied action, and the reason. All the information needed to fix it is in that message.
2. **Use Activity Log as first stop for 403s** — the log shows the caller, the action, and the policy or RBAC reason.
3. **Script lock removal with its re-addition** — treat lock management as an atomic operation so the resource is never accidentally left unlocked.
4. **Test RBAC with a low-privilege test account** — assign a Reader account and verify it cannot do what a Contributor can.
5. **Keep policy in Audit mode in staging** — catch policy violations before they become blocking failures in production.

## 11. Knowledge check

1. A pipeline gets `AuthorizationFailed` on `Microsoft.Authorization/roleAssignments/write`. It already has Contributor. The fix is:
   a) Upgrade to Owner  b) Add a custom role with that specific action  c) Remove the policy  d) Remove the resource lock

2. `RequestDisallowedByPolicy` means:
   a) The user has no RBAC role  b) An Azure Policy Deny effect blocked the request  c) The resource group is locked  d) The subscription is suspended

3. Which command shows whether a specific user has access to a resource group?
   a) `az group show`  b) `az role assignment list --assignee <id>`  c) `az policy state list`  d) `az monitor activity-log list`

4. A resource group with a CanNotDelete lock:
   a) Cannot be modified or deleted  b) Cannot be deleted, but resources inside can be modified  c) Can only be accessed by Owners  d) Is read-only

**Answers:** 1-b, 2-b, 3-b, 4-b

## 12. Practical assignment

1. Create a user with Reader access to `brewbase-dev-app-rg` only. Attempt five different operations as that user and document which succeed and which fail.
2. Assign a policy in `Audit` mode that flags any storage account without HTTPS-only enabled. Run `az policy state summarize` and report the compliance percentage.
3. Write a Bash script that: (a) removes the CanNotDelete lock from `data-rg`, (b) performs a hypothetical update, (c) re-applies the lock — with error handling so the lock is always re-added even if the update fails.

## 13. Lesson summary

Azure access denials fall into three categories: RBAC (missing role), Policy (Deny effect), and Lock (CanNotDelete or ReadOnly). The diagnosis sequence is: read the error code, check RBAC, check Policy state, check locks, and review the Activity Log. Each category has a distinct fix path. For Brewbase, the five failure scenarios demonstrate that the governance layer from L01-L04 is both necessary and diagnosable.

## 14. Further learning

- [Troubleshoot Azure RBAC](https://learn.microsoft.com/en-us/azure/role-based-access-control/troubleshooting)
- [Understanding Azure Policy effects](https://learn.microsoft.com/en-us/azure/governance/policy/concepts/effects)
- [Azure Activity Log](https://learn.microsoft.com/en-us/azure/azure-monitor/essentials/activity-log)
- [Resource Manager error codes](https://learn.microsoft.com/en-us/azure/azure-resource-manager/troubleshooting/error-codes)
