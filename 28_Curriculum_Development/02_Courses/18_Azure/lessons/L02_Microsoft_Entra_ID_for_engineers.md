---
id: C18-L02
title: "Microsoft Entra ID for engineers"
course: C18
module: C18-M1
lesson_number: 2
status: draft
validated_on: null
level: beginner
type: hands-on
estimated_minutes: 75
---

## 1. Lesson introduction

Microsoft Entra ID (formerly Azure Active Directory) is the identity backbone of every Azure deployment. Engineers who understand the difference between a user, a group, a service principal, and a managed identity — and know when to use each — avoid the two most common Azure security mistakes: shared credentials and over-permissioned service accounts. This lesson maps Entra ID concepts to Brewbase team identities and workload identities.

## 2. Prerequisites

- Completed L01 (subscription and resource groups exist)
- Global Administrator or User Administrator role in the Entra tenant
- Azure CLI authenticated

## 3. Learning objectives

By the end of this lesson you will be able to:

1. Distinguish users, groups, service principals, and managed identities
2. Register an application and inspect its service principal
3. Enable a system-assigned managed identity on an Azure resource
4. Add Brewbase team members to Entra groups
5. Explain why managed identities are preferred over service principal secrets for workloads

## 4. Conceptual explanation

### Identity types

| Identity | Who/what it represents | Credentials |
|---|---|---|
| **User** | A human (employee, contractor, guest) | Password + MFA |
| **Group** | A collection of users (or other groups) | None — RBAC assigned to the group |
| **Service principal** | An application registered in Entra | Client secret or certificate |
| **Managed identity** | An Azure resource that needs to call other Azure services | None — platform manages the credential |

### App registration vs. service principal

An **app registration** is a global definition (a blueprint). When an app registration is created in a tenant, an associated **service principal** is created in that tenant. The service principal is the local instance the RBAC and consent system works with. Think of the app registration as the class and the service principal as the object.

### Managed identities

**System-assigned** managed identities are tied to the lifecycle of a single resource — when the resource is deleted, the identity is deleted. **User-assigned** managed identities exist independently and can be attached to multiple resources, which is useful for a fleet of VMs that all need the same access.

For Brewbase:
- The orders-api Container App gets a **system-assigned** identity to read from Key Vault
- The CI/CD pipeline service account uses a **service principal** (federated credential) because it lives outside Azure

### Entra groups for Brewbase

```
brewbase-admins        → subscription Owner
brewbase-developers    → Contributor on app-rg and data-rg
brewbase-readers       → Reader on all resource groups
brewbase-ci-sp         → service principal for the pipeline (not a group)
```

## 5. Architecture and working principles

```mermaid
%% C18-D02 — App registration, service principal, and managed identity
graph TD
    Tenant[Entra ID Tenant] --> AppReg[App Registration: brewbase-ci]
    AppReg --> SP[Service Principal: brewbase-ci]
    Tenant --> User1[User: alice@brewbase]
    Tenant --> User2[User: bob@brewbase]
    User1 --> G1[Group: brewbase-admins]
    User2 --> G2[Group: brewbase-developers]
    G1 --> RBAC1[RBAC: Owner on subscription]
    G2 --> RBAC2[RBAC: Contributor on app-rg]
    SP --> RBAC3[RBAC: Contributor on app-rg]
    VM[Container App: orders-api] --> MI[System-assigned MI]
    MI --> KV[Key Vault access policy]
```

## 6. Real-world engineering examples

**Secret rotation failure:** A fintech company used a service principal client secret embedded in a CI/CD variable. The secret expired, the pipeline broke at 2 AM, and an on-call engineer had to rotate it manually. The fix was to switch to a **federated credential** — the pipeline's OIDC token from GitHub Actions is exchanged for an Entra token with no stored secret.

**Shared admin credential:** A startup had one shared `admin@company.onmicrosoft.com` account used by three engineers. When one left, changing the password broke all three. Groups with per-user accounts and MFA prevent this.

**Brewbase context:** Every Brewbase service (orders-api, inventory-api, worker) will use a managed identity or federated credential. No service will store a client secret in environment variables or a config file.

## 7. Technical demonstration

```bash
# 1. Create Entra groups
az ad group create --display-name "brewbase-admins"     --mail-nickname "brewbase-admins"
az ad group create --display-name "brewbase-developers" --mail-nickname "brewbase-developers"
az ad group create --display-name "brewbase-readers"    --mail-nickname "brewbase-readers"

# 2. List groups
az ad group list --query "[?contains(displayName,'brewbase')].{name:displayName,id:id}" -o table

# 3. Register an application for the CI pipeline
az ad app create --display-name "brewbase-ci"
APP_ID=$(az ad app list --display-name "brewbase-ci" --query "[0].appId" -o tsv)
echo "App ID: $APP_ID"

# 4. Create service principal
az ad sp create --id $APP_ID
SP_OBJ=$(az ad sp show --id $APP_ID --query id -o tsv)
echo "Service principal object ID: $SP_OBJ"

# 5. Create a user (sandbox/demo — omit in a real org)
az ad user create \
  --display-name "Alice Engineer" \
  --user-principal-name "alice@$(az ad signed-in-user show --query userPrincipalName -o tsv | cut -d@ -f2)" \
  --password "ChangeMe123!" \
  --force-change-password-next-sign-in true

# 6. Add user to developers group
ALICE_ID=$(az ad user show --id alice@$(az account show --query tenantId -o tsv) --query id -o tsv 2>/dev/null || echo "")
if [ -n "$ALICE_ID" ]; then
  az ad group member add --group "brewbase-developers" --member-id "$ALICE_ID"
fi

# 7. Enable system-assigned managed identity on a resource (example: storage account)
# (we'll use a real resource in later labs; this shows the pattern)
# az resource update --ids <resource-id> --set identity.type=SystemAssigned
```

## 8. Hands-on lab

See [labs/LAB02_Brewbase_identities_in_Entra_ID/README.md](../labs/LAB02_Brewbase_identities_in_Entra_ID/README.md).

**Goal:** Create the three Brewbase groups, register the `brewbase-ci` application, inspect its service principal, and document which identity each Brewbase service will use.

**Success criteria:**
- `az ad group list --query "[?contains(displayName,'brewbase')]"` returns 3 groups
- `az ad sp show --id <APP_ID>` returns the service principal object
- Identity-to-service mapping documented in `identity_plan.md`

## 9. Common mistakes and troubleshooting

| Mistake | Symptom | Fix |
|---|---|---|
| Confusing app registration ID with service principal ID | RBAC assignment fails with "principal not found" | Use `az ad sp show --id <appId> --query id` for the SP object ID |
| Client secret expiry | Pipeline 401 errors after 90 days | Switch to federated credentials or set a reminder calendar event |
| System-assigned MI deleted with the resource | Downstream Key Vault access broken | Use user-assigned MI for shared access; never rely on system-assigned MI for cross-resource access |
| Adding the user instead of the group to RBAC | Per-person assignment sprawl | Assign RBAC to groups, never to individual users |
| Missing `az ad` permissions | "Insufficient privileges" | Ensure the CLI is authenticated as a User Administrator or Global Administrator |

## 10. Best practices

1. **Assign RBAC to groups, never individuals** — when someone leaves, remove them from the group; the RBAC assignment survives.
2. **Prefer managed identities over service principal secrets** for all Azure-to-Azure calls.
3. **Use federated credentials** for external CI/CD (GitHub Actions, GitLab CI) — no stored secrets.
4. **Enforce MFA for all human users** — set a Conditional Access policy (requires Entra ID P1 or above).
5. **Rotate client secrets on a schedule** — if a service principal secret is unavoidable, set a 90-day rotation reminder and automate it with Key Vault.

## 11. Knowledge check

1. What is the difference between an app registration and a service principal?
   a) They are the same object  b) App registration is global; SP is per-tenant  c) SP is global; app registration is per-tenant  d) App registrations cannot have secrets

2. Which identity type requires no stored credential?
   a) Service principal with client secret  b) Service principal with certificate  c) Managed identity  d) User account

3. A user-assigned managed identity, unlike a system-assigned one:
   a) Is deleted with the resource  b) Can be attached to multiple resources  c) Cannot access Key Vault  d) Requires MFA

4. The best way to authenticate a GitHub Actions pipeline to Azure is:
   a) Embed a client secret in the repo  b) Store the secret in GitHub Secrets  c) Use a federated credential (OIDC)  d) Use a user account

**Answers:** 1-b, 2-c, 3-b, 4-c

## 12. Practical assignment

1. Create a user-assigned managed identity named `brewbase-dev-worker-mi` in `brewbase-dev-shared-rg`.
2. List all service principals in the tenant whose display name starts with `brewbase`.
3. Write a one-liner that shows the expiry date of all client secrets for the `brewbase-ci` app registration.

## 13. Lesson summary

Entra ID offers four identity types: users, groups, service principals, and managed identities. Human engineers get user accounts and belong to groups; RBAC is assigned to the group. Workloads on Azure use managed identities — no secrets to rotate. External pipelines use federated credentials. The Brewbase identity plan maps every service to the right identity type before any resource is deployed.

## 14. Further learning

- [Microsoft Entra ID documentation](https://learn.microsoft.com/en-us/entra/identity/)
- [Managed identities for Azure resources overview](https://learn.microsoft.com/en-us/entra/identity/managed-identities-azure-resources/overview)
- [Workload identity federation](https://learn.microsoft.com/en-us/entra/workload-id/workload-identity-federation)
- [Microsoft Entra ID best practices](https://learn.microsoft.com/en-us/entra/identity/fundamentals/identity-secure-score)
