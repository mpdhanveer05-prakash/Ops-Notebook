---
id: C18-L25
title: "Azure cost management"
course: C18
module: C18-M6
lesson_number: 25
status: draft
validated_on: null
level: intermediate
type: hands-on
estimated_minutes: 120
---

## 1. Lesson introduction

Brewbase is running and costing money. The first question from every engineering manager is: "What are we spending, and on what?" Azure Cost Management + Billing provides cost analysis, budgets, anomaly alerts, and exports. Azure Advisor surfaces idle and over-provisioned resources. Azure Resource Graph finds orphans. This lesson builds cost guardrails, writes an orphan-hunter query, and covers the Microsoft licensing levers that can reduce the bill significantly.

## 2. Prerequisites

- Completed L21 (tagging and resource groups from L01), C16-L24 (FinOps fundamentals)

## 3. Learning objectives

By the end of this lesson you will be able to:

1. Analyse spend by resource group, tag, and service in Cost analysis
2. Create a budget with an alert at 80 % and an action group
3. Configure an anomaly alert and schedule a cost export
4. Write a Resource Graph KQL query to find orphaned resources
5. Explain reservations, savings plans, Azure Hybrid Benefit, and dev/test pricing

## 4. Conceptual explanation

### Azure Cost Management scopes

Cost Management is accessible at several scopes:
- **Subscription** — full picture
- **Resource group** — per-team or per-project cost
- **Management group** — enterprise view

### Budgets

A budget is a spending limit with alerts (not a hard stop — Azure does not stop resources when a budget is exceeded unless an automation action is configured):
- **Alert thresholds** — notify at 50 %, 80 %, 100 % of the budget
- **Action groups** — email, webhook, or Azure Automation runbook (for example, to stop VMs)

### Anomaly alerts

Azure Cost Management's anomaly detection identifies unusual spending patterns using ML. Configure at subscription scope; alerts fire when spend on a service category deviates significantly from historical pattern.

### Cost exports

Exports save cost data to a storage account as CSV (optionally in FOCUS format). Used for:
- Loading into Power BI for custom dashboards
- Feeding into enterprise chargeback systems
- Archiving for compliance

### Top Azure cost traps

| Resource | Approximate cost | Comment |
|---|---|---|
| Application Gateway v2 | ~$180-250/mo | Idle or test deployment |
| Azure Bastion Basic | ~$140/mo | Forgotten after lab |
| NAT Gateway | ~$32/mo + data | Each gateway |
| Azure Firewall Standard | ~$900/mo | Significant ongoing cost |
| Log Analytics ingestion | Variable | Verbose app logs fill up fast |
| Standard public IP | ~$3.65/mo each | Add up quickly across a subscription |
| Premium SSD (P30) | ~$135/mo each | Unused attached disks |

### Orphan resources

| Orphan type | Resource Graph query |
|---|---|
| Unattached managed disks | `resources \| where type == "microsoft.compute/disks" \| where properties.diskState == "Unattached"` |
| Unassociated public IPs | `resources \| where type == "microsoft.network/publicipaddresses" \| where isnull(properties.ipConfiguration)` |
| Empty App Service plans | `resources \| where type == "microsoft.web/serverfarms" \| where properties.numberOfSites == 0` |
| Snapshots older than 30 days | `resources \| where type == "microsoft.compute/snapshots" \| where properties.timeCreated < ago(30d)` |

## 5. Architecture and working principles

```mermaid
graph TD
    Resources[All Brewbase resources\ntag: Project=brewbase] --> CostAnalysis[Cost Analysis\ngroup by tag and service]
    Budget[Budget USD 50/mo] -->|at 80%| Alert[Email to team lead]
    Budget -->|at 100%| ActionGroup[Automation: stop dev VMs]
    AnomalyDetect[Anomaly detection] --> AnomalyAlert[Email if spend spikes]
    Export[Daily export] --> Storage[Storage account CSV]
    Storage --> PowerBI[Power BI dashboard]
    ResourceGraph[Resource Graph\norphan queries] --> Advisor[Azure Advisor\nidle resources]
```

## 6. Real-world engineering examples

**Forgotten Application Gateway:** A team built a proof-of-concept with an Application Gateway v2 and forgot to delete it over a 3-day weekend. The PoC accumulated $22 in gateway hours over three days. After that incident, the team added a budget action group that emails the creator of any Application Gateway after 4 hours of existence in the dev subscription.

**Orphan disk cost:** A startup ran `az vm delete` to decommission old VMs but did not use `--delete-os-disk --delete-data-disks`. The disks remained attached (not to a VM, just paid). A monthly Resource Graph orphan report found 12 unattached P30 disks costing $1,620/month that had been invisible for 8 months.

**Brewbase context:** Brewbase dev has a $50/month budget. The orphan hunter runs as a monthly Azure Automation runbook and emails a list of unattached disks, unused public IPs, and empty App Service plans.

## 7. Technical demonstration

```bash
# 1. Analyse spend by resource group (last 30 days)
az consumption usage list \
  --start-date $(date -u -d '-30 days' +%Y-%m-%d) \
  --end-date $(date -u +%Y-%m-%d) \
  --query "[].{name:instanceName,cost:pretaxCost,currency:currency}" -o table

# 2. Create a budget with 80% alert and 100% action group
az consumption budget create \
  --budget-name brewbase-dev-budget \
  --amount 50 \
  --time-grain Monthly \
  --start-date $(date -u +%Y-%m-01) \
  --end-date 2027-12-01 \
  --category Cost \
  --notifications '[
    {"enabled":true,"operator":"GreaterThan","threshold":80,
     "contactEmails":["team@brewbase.example"]},
    {"enabled":true,"operator":"GreaterThan","threshold":100,
     "contactEmails":["team@brewbase.example"]}
  ]'

# 3. Create anomaly alert (subscription level)
az costmanagement alert create \
  --name brewbase-anomaly \
  --type Budget \
  --scope "/subscriptions/$(az account show --query id -o tsv)"
# Note: Anomaly alerts are configured via Cost Management in the portal
# (Subscription → Cost Management → Cost alerts → Add)

# 4. Schedule daily export to storage
SA_NAME=$(az storage account list \
  --resource-group brewbase-dev-data-rg --query "[0].name" -o tsv)
az costmanagement export create \
  --name brewbase-daily-export \
  --scope "/subscriptions/$(az account show --query id -o tsv)" \
  --type ActualCost \
  --recurrence Daily \
  --recurrence-period from="$(date -u +%Y-%m-01)" to="2027-12-01" \
  --storage-account-id $(az storage account show \
    --name $SA_NAME --resource-group brewbase-dev-data-rg --query id -o tsv) \
  --storage-container cost-exports \
  --storage-directory brewbase

# 5. Resource Graph orphan queries
az extension add --name resource-graph 2>/dev/null || true
SUB_ID=$(az account show --query id -o tsv)

# Unattached disks
az graph query -q "
resources
| where subscriptionId == '$SUB_ID'
| where type == 'microsoft.compute/disks'
| where properties.diskState == 'Unattached'
| project name, resourceGroup, properties.diskSizeGB, properties.timeCreated" -o table

# Unassociated public IPs
az graph query -q "
resources
| where subscriptionId == '$SUB_ID'
| where type == 'microsoft.network/publicipaddresses'
| where isnull(properties.ipConfiguration)
| project name, resourceGroup, properties.publicIPAllocationMethod" -o table

# Empty App Service plans
az graph query -q "
resources
| where subscriptionId == '$SUB_ID'
| where type == 'microsoft.web/serverfarms'
| where properties.numberOfSites == 0
| project name, resourceGroup, sku.name" -o table

# 6. Azure Advisor cost recommendations
az advisor recommendation list \
  --category Cost \
  --query "[].{name:shortDescription.problem,impact:impact,recommendation:shortDescription.solution}" -o table
```

## 8. Hands-on lab

See [labs/LAB25_Brewbase_cost_guardrails_and_an_orphan_hunter/README.md](../labs/LAB25_Brewbase_cost_guardrails_and_an_orphan_hunter/README.md).

**Goal:** Group spend by Project tag, create an anomaly alert and budget, write a Resource Graph query that lists all orphaned resources planted by the setup script, and delete them.

**Success criteria:**
- Budget visible: `az consumption budget list`
- All planted orphans found by the Resource Graph query (output matches the expected list)
- Planted resources deleted and verified

## 9. Common mistakes and troubleshooting

| Mistake | Symptom | Fix |
|---|---|---|
| Budget does not stop resources | Resources keep running after 100% | Budgets alert only; configure a runbook in the action group to stop VMs |
| Orphan query finds nothing | Resource Graph not up to date | Resource Graph has eventual consistency; wait 5-10 min after creating resources |
| Cost export container not created | Export fails | Create the container before creating the export: `az storage container create --name cost-exports` |
| No tags on resources | Cannot group spend by project | Apply tags to every resource; set a policy that requires the Project tag |
| Advisor cost recommendations not visible | No recommendations shown | Advisor scores update on a schedule; wait 24 hours after resource creation |

## 10. Best practices

1. **Tag every resource with Project, Env, and Owner** — tags are the only way to group cost by team or feature; a resource without tags is invisible in cost analysis.
2. **Budget is not a hard limit — automate the response** — configure an action group that emails the owner and optionally stops dev VMs when the budget reaches 100 %.
3. **Run an orphan query monthly** — unattached disks and idle App Service plans are invisible until an orphan query surfaces them; automate this as a monthly report.
4. **Azure Hybrid Benefit for Windows Server** — if the team has Software Assurance, applying Hybrid Benefit can reduce Windows VM costs by 40-50 %.
5. **Use dev/test pricing** — Azure Dev/Test subscriptions offer reduced rates on Windows VMs; available for Visual Studio subscribers.

## 11. Knowledge check

1. A budget in Azure Cost Management:
   a) Stops resource billing when exceeded  b) Alerts when spending reaches defined thresholds; does not stop resources  c) Prevents resource creation above the budget  d) Reduces the cost automatically when exceeded

2. An unattached managed disk is best found with:
   a) Cost Management cost analysis  b) Azure Advisor  c) Azure Resource Graph KQL query on `microsoft.compute/disks` where `diskState == "Unattached"`  d) Azure Monitor metrics

3. Azure Hybrid Benefit applies to:
   a) Linux VMs  b) Windows Server VMs with Software Assurance licences  c) All Azure compute services  d) PostgreSQL Flexible Server

4. Cost exports save data to:
   a) A Log Analytics workspace  b) A storage account as CSV  c) Azure Data Explorer  d) Power BI directly

**Answers:** 1-b, 2-c, 3-b, 4-b

## 12. Practical assignment

1. Create a Resource Graph query that finds every resource in the subscription tagged with `Env=dev` that was created more than 7 days ago — a signal for forgotten dev resources.
2. Configure a budget action group that calls an Azure Automation webhook to deallocate all VMs tagged `Env=dev` when spending reaches 100 %.
3. Run the Azure Pricing Calculator for the Brewbase architecture (App Service S1, Container Apps, PostgreSQL Flexible Server Standard_D2s_v3, Standard LB, 2 private endpoints, Log Analytics 5 GB/day) in `eastus` and document the monthly estimate with assumptions.

## 13. Lesson summary

Azure Cost Management provides cost analysis by tag, service, or resource group; budgets with alerts and optional runbook actions; anomaly detection; and CSV exports. Azure Advisor surfaces cost recommendations for idle resources. Azure Resource Graph KQL finds orphans invisible to the billing view. Microsoft's licensing levers (reservations, savings plans, Azure Hybrid Benefit, dev/test subscriptions) can reduce the bill by 20-50 %. Brewbase dev now has a $50/month budget, an anomaly alert, a daily cost export, and a Resource Graph orphan report.

## 14. Further learning

- [Azure Cost Management documentation](https://learn.microsoft.com/en-us/azure/cost-management-billing/)
- [Azure Resource Graph overview](https://learn.microsoft.com/en-us/azure/governance/resource-graph/overview)
- [Azure Advisor cost recommendations](https://learn.microsoft.com/en-us/azure/advisor/advisor-cost-recommendations)
- [Azure Hybrid Benefit](https://azure.microsoft.com/en-us/pricing/hybrid-benefit/)
