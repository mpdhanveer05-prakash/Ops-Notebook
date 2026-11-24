---
id: C18-L04
title: "Governance: Azure Policy, tags, locks and landing zones"
course: C18
module: C18-M1
lesson_number: 4
status: draft
validated_on: null
level: intermediate
type: hands-on
estimated_minutes: 90
---

## 1. Lesson introduction

RBAC answers "who can act". Azure Policy answers "what configuration is allowed". Locks prevent accidental deletion. Tags enable cost attribution and automation. Landing zones compose all three into a repeatable, governed starting point. This lesson builds the governance layer that every Brewbase environment will run inside — before any workload is deployed.

## 2. Prerequisites

- Completed L01-L03
- Owner or Contributor + Policy Contributor on the subscription

## 3. Learning objectives

By the end of this lesson you will be able to:

1. Create and assign an Azure Policy definition (Audit, Deny, DeployIfNotExists effects)
2. Apply a mandatory tag policy to all Brewbase resource groups
3. Set a CanNotDelete lock on a resource group
4. Explain what an Azure landing zone is and why it matters
5. Use Policy compliance reports to identify non-compliant resources

## 4. Conceptual explanation

### Azure Policy

Azure Policy evaluates resources against rules (policy definitions). A definition has an **effect**:

| Effect | Behaviour |
|---|---|
| **Audit** | Log non-compliance; allow the resource |
| **AuditIfNotExists** | Audit if a related resource doesn't exist |
| **Deny** | Block non-compliant create/update |
| **DeployIfNotExists** | Automatically deploy a remediation resource |
| **Modify** | Add/change/remove tags or properties |
| **Append** | Add required fields to the request |

Definitions are grouped into **initiatives** (policy sets). Assignments target a scope: management group, subscription, or resource group.

### Resource locks

| Lock type | Effect |
|---|---|
| **CanNotDelete** | Read and modify allowed; delete blocked |
| **ReadOnly** | Only read allowed; no modify or delete |

Locks apply to all users regardless of RBAC. Even an Owner cannot delete a locked resource without first removing the lock.

### Tags

Tags are key-value metadata attached to any Azure resource or resource group. They enable:
- Cost allocation (filter Cost Management by tag)
- Policy targeting (apply policies only to `env=prod` resources)
- Automation (runbooks that act on `auto-shutdown=true`)

Mandatory tag policy + `Modify` effect ensures every resource carries required tags even if the creator forgets.

### Landing zones

An Azure landing zone is a subscription with pre-configured governance: management groups, policies, RBAC, networking, logging, and security baselines. The Cloud Adoption Framework (CAF) landing zone deploys all of this via Bicep or Terraform. For this course we build a lightweight version manually to understand what a landing zone provides.

## 5. Architecture and working principles

```mermaid
graph TD
    MG[Management Group: Brewbase-Root] -->|Initiative: Brewbase Baseline| SUB[Subscription: brewbase-dev]
    SUB --> RG1[brewbase-dev-network-rg]
    SUB --> RG2[brewbase-dev-app-rg]
    SUB --> RG3[brewbase-dev-data-rg]
    RG1 --> L1[Lock: CanNotDelete]
    RG3 --> L2[Lock: CanNotDelete]
    Policy1[Policy: Require env tag] --> SUB
    Policy2[Policy: Allowed locations: eastus] --> SUB
    Policy3[Policy: Deny public IP on VMs] --> SUB
```

## 6. Real-world engineering examples

**Accidental region sprawl:** An engineer in a healthcare company deployed resources in six different regions over six months. A `Deny` policy restricting to two approved regions would have caught this at deployment time. Instead, the audit discovered it during a security review.

**Missing tag forensics:** A cloud bill arrived with a $2,000 spike. The finance team could not attribute it because resources had no `team` or `project` tags. A `Modify` policy that adds default tags to untagged resources, combined with a mandatory `Deny` for missing `env`, would have made attribution instant.

**Brewbase context:** Every subscription gets three policies: require `env`/`team`/`project` tags, allow only `eastus` and `eastus2`, and deny VMs with public IPs. These are enforced before any developer can create a resource.

## 7. Technical demonstration

```bash
SUB_ID=$(az account show --query id -o tsv)
SCOPE="/subscriptions/$SUB_ID"

# 1. Create a policy definition: require 'env' tag
cat > /tmp/require-env-tag.json << 'EOF'
{
  "mode": "All",
  "policyRule": {
    "if": {
      "field": "tags['env']",
      "exists": "false"
    },
    "then": { "effect": "Deny" }
  }
}
EOF
az policy definition create \
  --name "brewbase-require-env-tag" \
  --display-name "Require env tag on all resources" \
  --description "Denies any resource without an env tag" \
  --rules /tmp/require-env-tag.json \
  --mode All

# 2. Assign the policy to the subscription
az policy assignment create \
  --name "require-env-tag-brewbase" \
  --display-name "Require env tag – Brewbase" \
  --policy "brewbase-require-env-tag" \
  --scope $SCOPE

# 3. Create allowed-locations policy assignment (using built-in)
az policy assignment create \
  --name "allowed-locations-brewbase" \
  --display-name "Allowed locations – Brewbase" \
  --policy "e56962a6-4747-49cd-b67b-bf8b01975c4f" \
  --scope $SCOPE \
  --params '{"listOfAllowedLocations": {"value": ["eastus", "eastus2"]}}'

# 4. Set a CanNotDelete lock on data-rg
az lock create \
  --name "brewbase-data-nodelete" \
  --resource-group brewbase-dev-data-rg \
  --lock-type CanNotDelete \
  --notes "Protect production data"

# 5. Verify the lock
az lock list --resource-group brewbase-dev-data-rg -o table

# 6. Check policy compliance (may take 15 min to populate)
az policy state list \
  --resource-group brewbase-dev-app-rg \
  --query "[].{resource:resourceId,compliant:complianceState}" \
  -o table
```

## 8. Hands-on lab

See [labs/LAB04_Guardrails_for_Brewbase_subscriptions/README.md](../labs/LAB04_Guardrails_for_Brewbase_subscriptions/README.md).

**Goal:** Assign the tag and location policies, apply CanNotDelete locks to `network-rg` and `data-rg`, and verify that a resource without an `env` tag is denied.

**Success criteria:**
- Attempting to create a storage account without `env` tag returns a Policy violation error
- `az lock list --resource-group brewbase-dev-data-rg` shows the lock
- Policy compliance report shows the subscription in scope

## 9. Common mistakes and troubleshooting

| Mistake | Symptom | Fix |
|---|---|---|
| Policy assigned but resources not denied | Resources still created without tags | Compliance evaluation runs async; test with a new resource creation |
| Lock prevents legitimate update | `AuthorizationFailed` or `ScopeLocked` | Remove the lock, make the change, reapply; use CanNotDelete not ReadOnly for most cases |
| Policy definition `mode: All` vs `Indexed` | Tags policy not applying to resource groups | Use `mode: All` for tag policies; `Indexed` skips resource groups and subscriptions |
| Allowed-locations blocks an existing resource | Compliance shows existing resource as non-compliant | Add `--enforcement-mode DoNotEnforce` for audit-only until you're ready to enforce |
| Policies require re-evaluation after assignment | No immediate compliance data | Run `az policy state trigger-scan --resource-group <name>` |

## 10. Best practices

1. **Start with Audit, then Deny** — assign policies in Audit mode first to discover impact, then switch to Deny once confident.
2. **Use initiatives** — group related policies into an initiative so one assignment covers many rules.
3. **Lock production resource groups with CanNotDelete** — it takes 30 seconds to remove a lock and 30 minutes to recover from an accidental deletion.
4. **Tag at resource-group level and inherit** — a `Modify` policy can copy resource-group tags down to resources automatically.
5. **Document exemptions** — if a resource needs an exemption from a policy, record it in the policy assignment's metadata with a justification.

## 11. Knowledge check

1. Which Azure Policy effect prevents a non-compliant resource from being created?
   a) Audit  b) Deny  c) AuditIfNotExists  d) Append

2. A CanNotDelete lock on a resource group applies to:
   a) Only the resource group itself  b) All resources in the group  c) Only the Owner role  d) Resources created after the lock was added

3. What is the primary purpose of an Azure landing zone?
   a) A region with high availability  b) A preconfigured, governed subscription baseline  c) A virtual network template  d) A set of ARM templates for VMs

4. Tags on a resource group are automatically inherited by child resources when:
   a) They are set before the resource is created  b) A Modify policy propagates them  c) RBAC inheritance is enabled  d) Tags always inherit automatically

**Answers:** 1-b, 2-b, 3-b, 4-b

## 12. Practical assignment

1. Create a policy initiative called `brewbase-baseline` containing the env-tag policy and the allowed-locations policy, and assign it to the subscription.
2. Add a `ReadOnly` lock to a test resource group, attempt to create a resource in it, and document what error appears.
3. Use `az policy state summarize` to check how many resources in the subscription are currently non-compliant.

## 13. Lesson summary

Azure Policy governs what configuration is allowed, with Audit, Deny, and DeployIfNotExists as the key effects. Resource locks prevent deletion or modification independent of RBAC. Tags enable cost attribution and policy targeting. A landing zone combines RBAC, policies, locks, and networking into a repeatable starting point for each environment. Brewbase's subscription now has mandatory tag enforcement, an allowed-region constraint, and CanNotDelete locks on the data and network resource groups.

## 14. Further learning

- [Azure Policy overview](https://learn.microsoft.com/en-us/azure/governance/policy/overview)
- [Resource locks](https://learn.microsoft.com/en-us/azure/azure-resource-manager/management/lock-resources)
- [Azure landing zones](https://learn.microsoft.com/en-us/azure/cloud-adoption-framework/ready/landing-zone/)
- [Tagging strategy](https://learn.microsoft.com/en-us/azure/cloud-adoption-framework/ready/azure-best-practices/resource-tagging)
