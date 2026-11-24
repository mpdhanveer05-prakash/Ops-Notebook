---
id: C18-L03
title: "Azure RBAC and least privilege"
course: C18
module: C18-M1
lesson_number: 3
status: draft
validated_on: null
level: intermediate
type: hands-on
estimated_minutes: 90
---

## 1. Lesson introduction

Azure Role-Based Access Control (RBAC) is the authorisation layer that sits in front of every Azure resource. A role assignment says who (security principal) can do what (role definition) where (scope). Getting RBAC right means that a developer can deploy to staging without touching production, and an application can read a secret without being able to delete it. This lesson covers built-in roles, custom role definitions, the scope hierarchy, and how to audit and tighten permissions.

## 2. Prerequisites

- Completed L01-L02 (subscription, resource groups, and groups created)
- Owner or User Access Administrator on the subscription

## 3. Learning objectives

By the end of this lesson you will be able to:

1. Explain the three parts of an RBAC role assignment (principal, role, scope)
2. Use the four most common built-in roles appropriately
3. Create a custom role with only the permissions Brewbase needs
4. Assign roles at the right scope to enforce least privilege
5. Audit existing role assignments and identify over-permissions

## 4. Conceptual explanation

### The three parts of a role assignment

```
Who (security principal)  +  What (role definition)  +  Where (scope)
   Group: brewbase-admins        Owner                   Subscription
   SP: brewbase-ci              Contributor             brewbase-dev-app-rg
   MI: orders-api-mi            Key Vault Secrets User  Key Vault resource
```

### Built-in roles to know

| Role | Can do | Cannot do | Use case |
|---|---|---|---|
| **Owner** | Everything including RBAC | — | Subscription admins only |
| **Contributor** | Create/update/delete resources | Grant/revoke RBAC | Developers on a resource group |
| **Reader** | Read resources | Modify anything | Auditors, monitoring tools |
| **User Access Administrator** | Manage RBAC | Create resources | Pipeline that needs to assign MI |

### Role assignment inheritance

Role assignments at a **higher scope** flow down. Owner on a subscription → Owner on all resource groups and resources inside it. This is deliberate: assign at the lowest scope that works.

### Deny assignments

Azure Policy can create implicit deny assignments via **deny effects**. RBAC alone has no explicit Deny — there is no "deny assignment" you can create yourself (Blueprints had them; they are deprecated). If a user has Contributor at the subscription and you want to block access to one resource group, use a lock or a policy, not RBAC.

### Custom roles

Built-in roles are broad. A custom role for the Brewbase worker that only allows it to read from a storage container uses the minimum surface:

```json
{
  "Name": "Brewbase Worker Reader",
  "Actions": ["Microsoft.Storage/storageAccounts/blobServices/containers/read",
               "Microsoft.Storage/storageAccounts/blobServices/generateUserDelegationKey/action"],
  "NotActions": [],
  "DataActions": ["Microsoft.Storage/storageAccounts/blobServices/containers/blobs/read"],
  "AssignableScopes": ["/subscriptions/<sub-id>/resourceGroups/brewbase-dev-data-rg"]
}
```

## 5. Architecture and working principles

```mermaid
%% C18-D03 — Role assignment inheritance across scopes
graph TD
    SUB[Subscription] -->|Owner| AdminG[brewbase-admins group]
    APP_RG[app-rg] -->|Contributor| DevG[brewbase-developers group]
    APP_RG -->|Contributor| CI_SP[brewbase-ci SP]
    DATA_RG[data-rg] -->|Custom: Brewbase Worker Reader| WorkerMI[worker managed identity]
    KV[Key Vault resource] -->|Key Vault Secrets User| OrdersMI[orders-api MI]
    NET_RG[network-rg] -->|Reader| DevG
```

## 6. Real-world engineering examples

**Blast-radius containment:** A cloud engineer accidentally ran `az resource delete --ids $(az resource list -o tsv)` against the wrong subscription. Because the engineer had Contributor (not Owner) on only the dev subscription, the prod subscription was untouched.

**Pipeline RBAC:** A CI pipeline needed to deploy a Container App and assign a managed identity to it. That requires `Microsoft.Authorization/roleAssignments/write` — which is part of Owner but not Contributor. A scoped custom role with only that action on the specific resource was created instead of elevating the pipeline to Owner.

**Brewbase context:** Each microservice's managed identity gets exactly the RBAC roles it needs on exactly the resources it accesses — nothing more. This is audited in L22 (Defender for Cloud).

## 7. Technical demonstration

```bash
# 1. Assign Contributor to developers group on app-rg
DEV_GROUP_ID=$(az ad group show --group "brewbase-developers" --query id -o tsv)
az role assignment create \
  --assignee $DEV_GROUP_ID \
  --role "Contributor" \
  --scope "/subscriptions/$(az account show --query id -o tsv)/resourceGroups/brewbase-dev-app-rg"

# 2. Assign Reader to developers group on network-rg
az role assignment create \
  --assignee $DEV_GROUP_ID \
  --role "Reader" \
  --scope "/subscriptions/$(az account show --query id -o tsv)/resourceGroups/brewbase-dev-network-rg"

# 3. List all role assignments on a resource group
az role assignment list \
  --resource-group brewbase-dev-app-rg \
  --query "[].{principal:principalName,role:roleDefinitionName,scope:scope}" \
  -o table

# 4. Create a custom role (save to file first)
cat > /tmp/brewbase-worker-reader.json << 'EOF'
{
  "Name": "Brewbase Worker Reader",
  "Description": "Read blobs in the brewbase-dev-data-rg storage accounts",
  "Actions": [],
  "NotActions": [],
  "DataActions": [
    "Microsoft.Storage/storageAccounts/blobServices/containers/blobs/read"
  ],
  "NotDataActions": [],
  "AssignableScopes": [
    "/subscriptions/SUBSCRIPTION_ID/resourceGroups/brewbase-dev-data-rg"
  ]
}
EOF
SUB_ID=$(az account show --query id -o tsv)
sed -i "s/SUBSCRIPTION_ID/$SUB_ID/" /tmp/brewbase-worker-reader.json
az role definition create --role-definition @/tmp/brewbase-worker-reader.json

# 5. Audit: who has Owner on the subscription?
az role assignment list --role "Owner" \
  --scope "/subscriptions/$SUB_ID" \
  --query "[].{principal:principalName,type:principalType}" -o table
```

## 8. Hands-on lab

See [labs/LAB03_Least-privilege_access_for_the_Brewbase_team/README.md](../labs/LAB03_Least-privilege_access_for_the_Brewbase_team/README.md).

**Goal:** Assign scoped roles to the Brewbase groups and the CI service principal, create the custom Worker Reader role, and verify that a developer cannot modify `network-rg`.

**Success criteria:**
- `az role assignment list --resource-group brewbase-dev-app-rg` shows the developers group as Contributor
- Developer cannot `az group delete --name brewbase-dev-network-rg`
- Custom role exists: `az role definition list --name "Brewbase Worker Reader"`

## 9. Common mistakes and troubleshooting

| Mistake | Symptom | Fix |
|---|---|---|
| Assigning role to user object ID instead of group object ID | Individual permission, not inherited by new group members | Use `az ad group show --group <name> --query id` |
| Using too broad a scope | Developers can modify production | Scope to the specific resource group, not the subscription |
| Custom role not in `AssignableScopes` | "RoleDefinitionDoesNotExistInScope" on assignment | Add the target scope to `AssignableScopes` |
| Propagation delay | Role assignment shows but `az` commands still fail | RBAC changes take up to 10 minutes to propagate globally |
| Owner assigned to pipeline | Pipeline can grant itself any permission | Use scoped Contributor + specific `roleAssignments/write` only |

## 10. Best practices

1. **Assign at the lowest effective scope** — resource-group level, not subscription level, for most team assignments.
2. **Use groups, not individuals** — a team member's departure requires removing them from one group, not hunting down 20 role assignments.
3. **Audit quarterly** — `az role assignment list --all` and review for stale assignments (ex-employees, deleted resources).
4. **Custom roles for workloads** — built-in Contributor is too broad for a managed identity; custom roles enforce the principle of least privilege.
5. **Avoid Owner for automation** — if a pipeline needs to assign roles, give it `User Access Administrator` scoped to one resource group, not Owner everywhere.

## 11. Knowledge check

1. A role assignment that grants Contributor on a subscription applies to:
   a) Only the subscription  b) All resource groups and resources inside it  c) Only existing resources  d) The management group above it

2. The minimum built-in role that allows creating resources but not changing RBAC is:
   a) Owner  b) Reader  c) Contributor  d) User Access Administrator

3. Azure RBAC has no built-in "Deny" assignment. To block a user from accessing one resource group they have inherited access to, you should:
   a) Remove their subscription-level role  b) Use an Azure Policy deny effect  c) Set the resource group to private  d) Delete the resource group

4. Where should RBAC roles be assigned for scalable access management?
   a) Individual users  b) Groups  c) Management groups only  d) Resources directly

**Answers:** 1-b, 2-c, 3-b, 4-b

## 12. Practical assignment

1. Assign the `brewbase-admins` group as Owner on the subscription and verify with `az role assignment list`.
2. Remove the Contributor assignment you created for the developers group on `app-rg` and re-create it scoped to only the `brewbase-dev-app-rg`.
3. Use `az role assignment list --all --query "[?principalType=='ServicePrincipal']"` to list all service principal role assignments and identify any that look over-privileged.

## 13. Lesson summary

Azure RBAC uses three elements: principal, role, and scope. Role assignments inherit downward through the scope hierarchy. Use the four key built-in roles appropriately, create custom roles for workload identities, and always assign at the lowest effective scope. Groups are the unit of RBAC management — never assign roles to individuals. Audit assignments regularly to remove stale access.

## 14. Further learning

- [Azure RBAC documentation](https://learn.microsoft.com/en-us/azure/role-based-access-control/)
- [Azure built-in roles](https://learn.microsoft.com/en-us/azure/role-based-access-control/built-in-roles)
- [Custom roles in Azure](https://learn.microsoft.com/en-us/azure/role-based-access-control/custom-roles)
- [Best practices for Azure RBAC](https://learn.microsoft.com/en-us/azure/role-based-access-control/best-practices)
