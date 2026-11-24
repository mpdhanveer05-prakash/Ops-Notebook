---
id: C18-L01
title: "How Azure is organised and a safe subscription"
course: C18
module: C18-M1
lesson_number: 1
status: draft
validated_on: null
level: beginner
type: hands-on
estimated_minutes: 60
---

## 1. Lesson introduction

Azure organises every resource inside a hierarchy: tenant → management group → subscription → resource group → resource. Understanding where you are in that hierarchy — and setting cost guardrails before you touch anything else — is the foundation every other Azure skill builds on. This lesson walks through the hierarchy, shows how to set a safe budget, and introduces the resource-group conventions Brewbase will use throughout the course.

## 2. Prerequisites

- A Microsoft account (personal or work/school)
- An Azure subscription (free trial or pay-as-you-go)
- Azure CLI installed (`az version` returns output)
- Basic command-line familiarity

## 3. Learning objectives

By the end of this lesson you will be able to:

1. Describe the Azure scope hierarchy from tenant to resource
2. Create and name resource groups following a consistent convention
3. Set a subscription-level cost budget with an email alert
4. Navigate the Azure Portal and Cloud Shell
5. Run your first Azure CLI commands to list and describe resources

## 4. Conceptual explanation

### The Azure scope hierarchy

Azure scopes form a tree:

```
Azure AD Tenant (Entra ID)
  └── Management Groups (optional policy/RBAC aggregation)
        └── Subscriptions (billing + access boundary)
              └── Resource Groups (lifecycle container)
                    └── Resources (VMs, VNets, storage …)
```

A **tenant** is an Entra ID directory. It holds identities. One tenant can own many subscriptions. A **subscription** is the billing unit — charges roll up to it, and quotas are enforced per subscription. A **resource group** is a logical container for resources that share a lifecycle; deleting a resource group deletes everything inside it.

### The Brewbase subscription convention

Throughout this course we use a single subscription with the naming convention:

| Object | Convention | Example |
|---|---|---|
| Subscription | `brewbase-<env>` | `brewbase-dev` |
| Resource group | `brewbase-<env>-<tier>-rg` | `brewbase-dev-network-rg` |
| Resources | `brewbase-<env>-<role>-<suffix>` | `brewbase-dev-web-vm01` |

This keeps costs and permissions predictable as the course progresses.

### Azure regions and availability zones

Azure resources are deployed to a **region** (a geographically distinct datacenter cluster). Each region may contain **availability zones** — physically separate datacenters with independent power, cooling, and networking. Zone-redundant resources survive a full datacenter failure within the region. Brewbase targets `East US` (or `East US 2`) for primary and `West US 2` for DR.

### The free tier and cost guardrails

Azure's free account provides 12 months of selected services and a $200 credit for 30 days. Most services in this course stay within free-tier limits. We also create a **budget** in Cost Management to alert at 80 % of a $5/month threshold — a safety net for accidental deployments.

## 5. Architecture and working principles

```mermaid
%% C18-D01 — Azure scope hierarchy from tenant to resource
graph TD
    T[Entra ID Tenant] --> MG[Management Group: Brewbase-Root]
    MG --> SUB[Subscription: brewbase-dev]
    SUB --> RG1[Resource Group: brewbase-dev-network-rg]
    SUB --> RG2[Resource Group: brewbase-dev-app-rg]
    SUB --> RG3[Resource Group: brewbase-dev-data-rg]
    RG1 --> VNet[VNet + NSGs]
    RG2 --> App[App Service / VMs]
    RG3 --> DB[PostgreSQL / Storage]
    SUB --> Budget[Budget: $5 alert]
```

Resource groups are not network containers — a VM in `app-rg` can connect to a VNet in `network-rg`. They are lifecycle containers: deploy, monitor, and delete resources as a unit.

## 6. Real-world engineering examples

**Accident prevention:** A developer at a retail company accidentally deleted a production resource group containing 40 resources. Because the lifecycle grouping matched the environment, a single `az group delete` wiped the whole tier in seconds. Azure RBAC and locks at the resource-group level (covered in L04) now prevent this.

**Cost surprise avoidance:** A common first-day mistake is enabling a service in a region far from your location, running it overnight, and discovering unexpected egress charges. Budgets and cost alerts give a 24-hour window to catch runaway spend before it reaches the card.

**Brewbase context:** In this course every Brewbase resource belongs to exactly one resource group by tier. The network team can manage `network-rg` independently from the app team managing `app-rg`, without cross-group permission bleed.

## 7. Technical demonstration

```bash
# 1. Log in
az login

# 2. Set the target subscription
az account set --subscription "brewbase-dev"

# 3. Verify active subscription
az account show --query "{name:name, id:id, state:state}"

# 4. Create resource groups
az group create --name brewbase-dev-network-rg --location eastus
az group create --name brewbase-dev-app-rg     --location eastus
az group create --name brewbase-dev-data-rg    --location eastus

# 5. Tag each resource group
az group update --name brewbase-dev-network-rg \
  --tags env=dev team=platform project=brewbase
az group update --name brewbase-dev-app-rg \
  --tags env=dev team=backend project=brewbase
az group update --name brewbase-dev-data-rg \
  --tags env=dev team=data project=brewbase

# 6. List resource groups
az group list --query "[].{name:name,location:location,state:properties.provisioningState}" -o table

# 7. Create a budget via CLI (cost alert at $4 = 80% of $5)
az consumption budget create \
  --budget-name brewbase-dev-5usd \
  --amount 5 \
  --category Cost \
  --time-grain Monthly \
  --start-date $(date +%Y-%m-01) \
  --end-date 2026-12-31 \
  --notification-key alert80 \
  --notification-enabled true \
  --notification-threshold 80 \
  --notification-operator GreaterThan \
  --contact-emails "you@example.com"
```

> **Cloud Shell shortcut:** Open `shell.azure.com` in a browser — the CLI is already authenticated and no local install is needed.

## 8. Hands-on lab

See [labs/LAB01_A_subscription_with_a_budget_a_convention_and_a_CLI/README.md](../labs/LAB01_A_subscription_with_a_budget_a_convention_and_a_CLI/README.md).

**Goal:** Create the three Brewbase resource groups, apply tags, and set a $5 budget with an 80 % email alert.

**Success criteria:**
- `az group list -o table` shows all three resource groups in `eastus`
- Portal → Cost Management → Budgets shows the budget active

## 9. Common mistakes and troubleshooting

| Mistake | Symptom | Fix |
|---|---|---|
| Wrong subscription active | Resources appear in an unexpected subscription | `az account show`; `az account set --subscription <id>` |
| Region typo | `--location` returns "InvalidValue" | `az account list-locations --query "[].name" -o tsv \| grep east` |
| Budget start date in the past | CLI error: start date must be first of the month | Use `$(date +%Y-%m-01)` or Portal picker |
| Resource group name has spaces | `BadRequest` | Names must be 1-90 chars, letters/digits/underscores/hyphens/periods only |
| Deleting the wrong resource group | Resources lost | Confirm with `az group show --name <name>` before delete; use locks (L04) |

## 10. Best practices

1. **One subscription per environment** — dev, staging, prod in separate subscriptions prevents an accident in dev from touching prod.
2. **Tag everything immediately** — retroactive tagging is painful; bake `env`, `team`, and `project` into every `az group create`.
3. **Budget before first deploy** — set cost alerts on day one, not after the first bill arrives.
4. **Use Cloud Shell for demos** — eliminates version-mismatch issues between local CLI and the exercises.
5. **Lock production resource groups** — `CanNotDelete` locks (L04) prevent accidental `az group delete`.

## 11. Knowledge check

1. What is the billing unit in Azure?
   a) Resource group  b) Subscription  c) Management group  d) Tenant

2. A resource group deletion deletes:
   a) Only empty resource groups  b) All resources inside it  c) The subscription  d) Nothing — it is a soft delete

3. Which CLI command shows the currently active subscription?
   a) `az account list`  b) `az account show`  c) `az login`  d) `az group list`

4. What percentage threshold triggers the budget alert in this lesson's demo?
   a) 100 %  b) 90 %  c) 80 %  d) 50 %

**Answers:** 1-b, 2-b, 3-b, 4-c

## 12. Practical assignment

1. Create a fourth resource group `brewbase-dev-shared-rg` in `eastus` with tags `env=dev team=platform project=brewbase`.
2. Update the budget to alert at both 80 % and 100 %, each sending to a different email address.
3. Write an Azure CLI one-liner that lists all resource groups whose `project` tag equals `brewbase`.

## 13. Lesson summary

The Azure scope hierarchy goes tenant → management group → subscription → resource group → resource. The subscription is the billing boundary; resource groups are lifecycle containers. Setting a budget alert on day one prevents surprise costs. The three-RG convention (`network-rg`, `app-rg`, `data-rg`) used here will carry through every subsequent Brewbase deployment.

## 14. Further learning

- [Azure Subscription and Service Limits](https://learn.microsoft.com/en-us/azure/azure-resource-manager/management/azure-subscription-service-limits)
- [Naming rules and restrictions for Azure resources](https://learn.microsoft.com/en-us/azure/azure-resource-manager/management/resource-name-rules)
- [Azure Cost Management best practices](https://learn.microsoft.com/en-us/azure/cost-management-billing/costs/cost-mgt-best-practices)
- [Cloud Adoption Framework: Naming and tagging strategy](https://learn.microsoft.com/en-us/azure/cloud-adoption-framework/ready/azure-best-practices/naming-and-tagging)
