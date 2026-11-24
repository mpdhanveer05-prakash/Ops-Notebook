---
id: C18-L27
title: "Capstone: Brewbase from one VM to zone-redundant, monitored and cost-controlled"
course: C18
module: C18-M6
lesson_number: 27
status: draft
validated_on: null
level: advanced
type: hands-on
estimated_minutes: 300
---

## 1. Lesson introduction

The capstone is a staged build that takes Brewbase from a single VM to a zone-redundant, monitored, policy-controlled, and cost-managed deployment on Azure. Each stage has acceptance criteria that must pass before moving on. The build takes 3-5 hours; the resource groups must be deleted the same day to stay within cost estimates. This lesson is both the final assessment and the proof that everything from Module 1 through Module 6 works together.

## 2. Prerequisites

- Completed L26 (architecture design), L21 (monitoring), L25 (cost management)
- An Azure subscription with Contributor access and at least $10 of remaining credit

## 3. Learning objectives

By the end of this lesson you will be able to:

1. Build the Brewbase Azure architecture in stages from a single VM to zone-redundant platforms
2. Govern the deployment with policy, tags, RBAC, and a budget
3. Instrument it with Application Insights, log alerts, and a workbook
4. Report the measured cost and present a Well-Architected review with remaining risks
5. Delete all resources and verify no Brewbase resource groups remain

## 4. Conceptual explanation

### Capstone stages

| Stage | Components | Acceptance criteria |
|---|---|---|
| **1** | Single VM with cloud-init | VM accessible via Bastion; Brewbase page loads from VNet |
| **2** | Hub-and-spoke VNet, private endpoints, zone-redundant load balancer | Connectivity matrix passes; LB health probe routes correctly |
| **3** | PostgreSQL Flexible Server, Key Vault, inventory-api on App Service, orders-api on Container Apps | `/readyz` returns 200; KV references resolved; PostgreSQL accessible via private endpoint |
| **4** | Azure Monitor, Application Insights, alerts, Defender recommendations | Alert fires within 5 min; Defender shows improvements from L22 fixes |
| **5** | Policy assignment, tags, budget, cost report, teardown | Policy denies non-compliant deployment; budget visible; `az group list` shows no Brewbase groups |

### Verification workflow

Each stage has a provided script:
- `stage1_check.sh` / `.ps1` — verifies VM is running and Brewbase page loads
- `stage2_check.sh` — verifies connectivity matrix (12 flows)
- `stage3_check.sh` — verifies App Service /readyz, Container Apps replicas, PostgreSQL connect
- `stage4_check.sh` — verifies alert fires and Application Insights has telemetry
- `stage5_check.sh` — verifies policy denial, budget, and no remaining resource groups

### Zone resilience test (Stage 3-4)

After Stage 3, while a load script runs (`./load_test.sh`), stop VMs and replicas in one zone:
- Stop one App Service instance (via Kudu or health check block)
- Let PostgreSQL zone-redundant HA failover (kill primary)

Expected: fewer than 1 % of requests fail during the zone transition.

## 5. Architecture and working principles

```mermaid
%% C18-D13 — Brewbase capstone deployment on Azure
graph TD
    Stage1[Stage 1\nSingle VM] --> Stage2[Stage 2\nHub-and-spoke\nPrivate endpoints\nLoad balancer]
    Stage2 --> Stage3[Stage 3\nPostgreSQL + KV\nApp Service + Container Apps]
    Stage3 --> Stage4[Stage 4\nAzure Monitor\nApplication Insights\nAlerts]
    Stage4 --> Stage5[Stage 5\nPolicy + Tags + Budget\nTeardown + Verify]
    Stage5 --> Report[Cost report + WAF review]
```

See also diagram [C18-D13](../diagrams/C18-D13_Brewbase_capstone_deployment_on_Azure.md).

## 6. Real-world engineering examples

**Zone resilience reveals misconfigured health probe:** A team built their capstone with a health probe on `/health` (HTTP 200 with no database check). During the zone test, the failing App Service instance's `/health` still returned 200 (it was a static endpoint). The load balancer kept routing to it. After switching to `/readyz` which checks the database, the health probe correctly detected the failing instance and removed it.

**Bicep for the whole capstone:** An advanced learner used Bicep for the entire capstone. When one stage failed, they ran `az deployment what-if` to see what would change, fixed the Bicep, and re-ran. The build that took other learners 4 hours took 1.5 hours with Bicep after the first successful end-to-end run. The final Bicep is a working infrastructure definition for the reference architecture.

**Brewbase context:** The capstone is the reference implementation. Everything built in earlier labs is wired together here. The cost of the capstone (built and deleted in one day) is approximately $5-10 depending on the region and optional features.

## 7. Technical demonstration

The capstone is a guided lab. Key commands at each stage:

```bash
# STAGE 1: Single VM
az group create --name brewbase-capstone-rg --location eastus \
  --tags Project=brewbase Env=capstone Owner=learner Expiry=$(date -u -d '+1 day' +%Y-%m-%d)
az vm create \
  --resource-group brewbase-capstone-rg \
  --name brewbase-web-vm01 \
  --image Ubuntu2204 --size Standard_B2s \
  --no-wait --public-ip-address "" \
  --admin-username azureuser --generate-ssh-keys \
  --custom-data cloud-init-brewbase.yml \
  --tags Project=brewbase Env=capstone

# Stage 1 check
bash stage1_check.sh

# STAGE 2: Hub-and-spoke VNet, private endpoints, Standard Load Balancer
# (uses Bicep or CLI from L06-L09)
az deployment group create \
  --resource-group brewbase-capstone-rg \
  --template-file network-stage2.bicep

bash stage2_check.sh

# STAGE 3: Data tier + app platforms
az deployment group create \
  --resource-group brewbase-capstone-rg \
  --template-file app-stage3.bicep

bash stage3_check.sh

# ZONE RESILIENCE TEST
./load_test.sh &  # background load
# Stop one App Service instance:
# Portal → inventory-api → Scale-in one instance in zone 1

# STAGE 4: Monitoring
az deployment group create \
  --resource-group brewbase-capstone-rg \
  --template-file monitoring-stage4.bicep

# Trigger the alert:
# az webapp config appsettings set --settings FAIL_READYZ=true
# wait 5 minutes; check email

bash stage4_check.sh

# STAGE 5: Governance + teardown
az deployment group create \
  --resource-group brewbase-capstone-rg \
  --template-file governance-stage5.bicep

# Prove the policy works:
az network public-ip create \
  --resource-group brewbase-capstone-rg \
  --name test-pip --sku Standard  # Should fail: policy denies public IPs

# TEARDOWN
az group delete --name brewbase-capstone-rg --yes --no-wait
# 10 minutes later:
az group list --query "[?contains(name,'brewbase')]" -o table  # Should be empty

bash stage5_check.sh
```

## 8. Hands-on lab

See [labs/LAB27_Build_observe_and_cost_the_Brewbase_Azure_deployment/README.md](../labs/LAB27_Build_observe_and_cost_the_Brewbase_Azure_deployment/README.md).

**Goal:** Build all 5 stages, pass all check scripts, demonstrate zone resilience (fewer than 1 % failed requests during zone test), trigger each alert, show a policy denial, record the cost the next day, and delete all resource groups.

**Success criteria:**
- Fewer than 1 % failed orders during the zone test
- All alerts demonstrated (email received, Application Insights telemetry shown)
- Policy denial captured (screenshot or terminal output)
- Cost report with assumptions and top 5 cost drivers
- Written WAF review with remaining risks
- `az group list` shows no Brewbase groups after teardown

## 9. Common mistakes and troubleshooting

| Mistake | Symptom | Fix |
|---|---|---|
| Stage 2 not complete before Stage 3 | Private endpoints fail (subnet missing) | Complete stages in order; each stage's check must pass before proceeding |
| Zone resilience test with static health check | Load balancer keeps routing to bad instance | Health check must call `/readyz` which verifies the database connection |
| Alert fires but no email received | Alert history shows "Fired" but no notification | Check action group email (spam folder, junk); send a test notification |
| Teardown order wrong | Private endpoint deletion fails | Delete resource groups in reverse stage order, or use `az group delete` on each group |
| Forgot to delete node resource group for AKS | Orphaned resource group with VMs running | AKS creates a node resource group (`MC_...`); delete it explicitly |

## 10. Best practices

1. **Build stages in order** — each stage's networking and identity is a prerequisite for the next; skipping stages creates hard-to-debug failures.
2. **Use Bicep for the whole capstone if possible** — IaC makes re-runs reliable and documents the exact configuration deployed.
3. **Record cost the next day** — cost data has a 24-hour lag; check the actual cost the next day and compare it to the Pricing Calculator estimate.
4. **Write the WAF review during the build, not after** — capture decisions and trade-offs as you make them; writing the review from memory the next day loses context.
5. **Delete the same day** — Application Gateway, Bastion, and NAT Gateway accumulate costs by the hour; a forgotten capstone environment can cost $50-100 in a weekend.

## 11. Knowledge check

1. The zone resilience test passes if:
   a) Zero requests fail during the zone transition  b) Fewer than 1 % of requests fail while one zone's instances are unavailable  c) The alert fires within 1 minute  d) The database fails over automatically

2. The capstone cost must be verified:
   a) From the Pricing Calculator estimate alone  b) From Azure Cost Management the following day (24-hour data lag)  c) During the build by watching the billing meter  d) From the budget alert email

3. A policy denial in Stage 5 proves:
   a) The subscription has no Contributor access  b) The Azure Policy initiative is active and correctly blocking non-compliant resources  c) The resource group is locked  d) The budget has been exceeded

4. Teardown is verified by:
   a) Logging out of the subscription  b) Running `az group list --query "[?contains(name,'brewbase')]"` and confirming an empty list  c) Deleting the subscription  d) Removing the budget

**Answers:** 1-b, 2-b, 3-b, 4-b

## 12. Practical assignment

1. Rebuild Stage 3 as a single Bicep file with parameter files for dev and production, and deploy using `az deployment group create --what-if` before the actual deployment.
2. Extend the zone resilience test to also kill the Container Apps primary replica and verify the orders-api recovers automatically.
3. Write a 2-page Well-Architected Framework review for the capstone deployment, covering all 5 pillars with at least one identified risk per pillar.

## 13. Lesson summary

The capstone is a 5-stage build from a single VM to a zone-redundant, monitored, policy-controlled, and cost-managed Brewbase deployment. Each stage has a check script. The zone resilience test proves fewer than 1 % of requests fail during an AZ loss. All alerts must fire, the policy must deny a non-compliant resource, and the cost must be reported from actual billing data the next day. Everything is deleted and verified clean. The capstone is the proof that the course content works together as a coherent Azure architecture.

## 14. Further learning

- [Azure Architecture Center — web application reference architecture](https://learn.microsoft.com/en-us/azure/architecture/reference-architectures/app-service-web-app/scalable-web-app)
- [Azure Well-Architected Framework assessment](https://learn.microsoft.com/en-us/assessments/azure-architecture-review/)
- [Bicep documentation](https://learn.microsoft.com/en-us/azure/azure-resource-manager/bicep/)
- [Azure Chaos Studio for resilience testing](https://learn.microsoft.com/en-us/azure/chaos-studio/chaos-studio-overview)
