---
id: C18-L28
title: "Capstone game day: three faults in production"
course: C18
module: C18-M6
lesson_number: 28
status: draft
validated_on: null
level: advanced
type: hands-on
estimated_minutes: 150
---

## 1. Lesson introduction

The capstone is running. Three faults are injected into the production environment. The goal is to restore order placement within 90 minutes using only the evidence available: alerts, KQL in Application Insights and Log Analytics, the Activity Log, and Network Watcher. The faults span identity (removed role assignment), network (NSG rule change), and DNS (private DNS link removed). This game day exercises the full troubleshooting toolkit built across the course and ends with an incident report.

## 2. Prerequisites

- Completed L27 (capstone deployment running)
- A study partner or the facilitator script to inject the faults

## 3. Learning objectives

By the end of this lesson you will be able to:

1. Triage three simultaneous faults from symptom to fix under time pressure
2. Use alerts, KQL, the Activity Log, and Network Watcher to locate each fault
3. Restore service with the narrowest possible fix
4. Write a blameless incident report with a UTC timeline, impact, root cause, and follow-up actions

## 4. Conceptual explanation

### Game day rules

| Rule | Detail |
|---|---|
| Time limit | 90 minutes to restore order placement |
| Communication | Write a brief status update every 15 minutes (simulate a war room) |
| Fix constraint | Narrowest fix only: no Owner assignments, no public access re-enabled, no resource recreation |
| Deliverable | Incident report reviewed against the rubric |

### Three injected faults

| Fault | Symptom | Category |
|---|---|---|
| Container Apps orders-api identity loses `Key Vault Secrets User` | orders-api starts but cannot read the DB password; 500 errors on order placement | Identity |
| NSG rule added: `DenyAll` on data-nsg at priority 100 | PostgreSQL unreachable from app-subnet; connection timeouts | Network |
| PostgreSQL private DNS link removed from spoke VNet | DNS resolves PostgreSQL FQDN to public IP; connection fails at TLS handshake | DNS |

### Triage order

```
1. Acknowledge the alert and declare the incident
2. Identify which Brewbase service is failing (Application Insights)
3. For each failing service, follow the diagnostic path:
   - Identity fault: Activity Log → role assignment change → restore role
   - Network fault: Network Watcher test-ip-flow → NSG → remove deny rule
   - DNS fault: nslookup from VM → private DNS links → add link
4. Verify each fix
5. Confirm order placement restored
6. Write the incident report
```

### Incident report structure

```
Title: Brewbase production incident - <date> - three simultaneous faults
Date and time (UTC): <start> to <end>
Impact: Order placement failed for <duration>
Timeline (all UTC):
  HH:MM - Fault injected (detected how?)
  HH:MM - Identified [fault description]
  HH:MM - Fix applied
  HH:MM - Service restored
Root cause: [each fault]
Contributing factors: [what made diagnosis harder?]
Follow-up actions: [owner, due date]
```

## 5. Architecture and working principles

```mermaid
flowchart TD
    Alert[Alert: order-placement 5xx spike] --> Triage[Triage: which service?]
    Triage --> OrdersAPI[orders-api 500\nApplication Insights]
    OrdersAPI --> KV{Key Vault error?}
    KV -- Yes --> ActivityLog[Activity Log:\nrole assignment deleted]
    ActivityLog --> RestoreRole[Fix: re-grant Key Vault Secrets User]
    Triage --> PG[PostgreSQL timeout\ntest-ip-flow]
    PG --> NSG{NSG deny rule?}
    NSG -- Yes --> RemoveDeny[Fix: delete DenyAll at priority 100]
    Triage --> DNS{DNS resolves to public IP?}
    DNS -- Yes --> PrivateDNS[Fix: re-add VNet link to private DNS zone]
```

## 6. Real-world engineering examples

**Multiple simultaneous faults in production:** A team once had a database upgrade go wrong, causing connection pool exhaustion. While they were fixing that, an unrelated NSG rule change from a different team's deployment window blocked the management subnet. Two faults that arrived within 10 minutes were initially assumed to be one fault, adding 45 minutes to the MTTR. The lesson: always check if there are multiple independent causes before assuming one root cause.

**DNS fault mistaken for NSG:** A developer ran `Test-NetConnection -Port 5432` from the wrong subnet (management, not app). The connection succeeded. They spent 30 minutes looking for NSG issues that did not exist on the management subnet. The app subnet's DNS was not linked to the private DNS zone. The lesson: test from the same subnet as the application.

**Brewbase context:** The three faults are injected by the facilitator script or study partner. The learner is told only: "Brewbase is down. Orders are failing. Fix it." All Azure credentials and tools are available, but no one tells them what was changed.

## 7. Technical demonstration

The game day is a timed exercise. Reference commands:

```bash
# FAULT 1: Identity — Key Vault role removed
# Symptom: orders-api 500; Application Insights exceptions show "ForbiddenByPolicy"
# Diagnosis:
az monitor activity-log list \
  --resource-group brewbase-capstone-rg \
  --start-time "$(date -u -d '-2 hours' +%Y-%m-%dT%H:%M:%SZ)" \
  --query "[?operationName.value=='Microsoft.Authorization/roleAssignments/delete']
           | [].{time:eventTimestamp,caller:caller,resourceId:resourceId}" -o table
# Fix: re-assign Key Vault Secrets User to the Container Apps MI
MI_PRINCIPAL=$(az identity show --name brewbase-dev-orders-mi \
  --resource-group brewbase-dev-shared-rg --query principalId -o tsv)
KV_ID=$(az keyvault show --name <kv-name> \
  --resource-group brewbase-dev-data-rg --query id -o tsv)
az role assignment create \
  --assignee $MI_PRINCIPAL --role "Key Vault Secrets User" --scope $KV_ID

# FAULT 2: Network — DenyAll NSG rule
# Symptom: PostgreSQL TCP timeout
# Diagnosis:
az network watcher test-ip-flow \
  --resource-group brewbase-capstone-rg \
  --vm <app-vm> --direction Outbound --protocol TCP \
  --local 10.10.2.4:1234 --remote 10.10.3.5:5432
# Returns "Deny" → check data-nsg rules
az network nsg rule list \
  --resource-group brewbase-capstone-rg \
  --nsg-name data-nsg --query "[?priority==\`100\`]" -o table
# Fix: delete the DenyAll rule at priority 100
az network nsg rule delete \
  --resource-group brewbase-capstone-rg \
  --nsg-name data-nsg --name DenyAllInbound100

# FAULT 3: DNS — private DNS link removed
# Symptom: psql connects to public IP; TLS fails
# Diagnosis:
# nslookup brewbase-dev-pg.postgres.database.azure.com (from app VM → returns public IP)
az network private-dns link vnet list \
  --resource-group brewbase-capstone-rg \
  --zone-name "privatelink.postgres.database.azure.com" -o table
# Link missing → add it back
az network private-dns link vnet create \
  --resource-group brewbase-capstone-rg \
  --zone-name "privatelink.postgres.database.azure.com" \
  --name link-spoke --virtual-network brewbase-dev-vnet \
  --registration-enabled false

# VERIFY: order placement restored
./verify_orders.sh  # sends 100 orders; should pass ≥99 of them
```

## 8. Hands-on lab

See [labs/LAB28_Brewbase_game_day_on_Azure/README.md](../labs/LAB28_Brewbase_game_day_on_Azure/README.md).

**Goal:** Restore order placement (≥99 % success on the 100-order verification script) within 90 minutes of the faults being injected. Write an incident report reviewed against the rubric.

**Success criteria:**
- All three faults identified, root cause documented
- `./verify_orders.sh` passes (≥99 of 100 orders succeed)
- Incident report passes the rubric: timeline, impact, root cause, contributing factors, follow-up actions
- All resource groups deleted and verified with `az group list`

## 9. Common mistakes and troubleshooting

| Mistake | Symptom | Fix |
|---|---|---|
| Assuming one root cause for multiple symptoms | Diagnosis stalls after first fix | Treat each symptom independently; multiple simultaneous faults are possible |
| Testing from wrong subnet | Fault not reproduced in test | Always test from the app's exact subnet (10.10.2.x for app-subnet) |
| Fixing symptoms instead of root causes | Service partially restores | Each fix must address the root cause: missing role, NSG rule, DNS link |
| Running the verification script before all fixes are applied | Only 60/100 orders succeed | Apply all fixes; wait 60 seconds for NSG propagation before running |
| Incident report missing UTC timestamps | Report fails rubric | All times in the report are UTC; convert local time before writing |

## 10. Best practices

1. **Acknowledge and declare the incident first** — write "Investigating" in the status channel before starting diagnosis; this creates the incident log and starts the timeline.
2. **Triage by service, not by resource** — identify which Brewbase service is failing first; then work backward to the Azure resource causing it.
3. **Fix the narrowest change** — adding `Owner` to fix an identity fault is not a narrowest fix; re-granting the specific role that was removed is.
4. **Re-run the verification script after every fix** — do not assume a fix worked; confirm it with the script before moving to the next fault.
5. **Write the report while the fix is fresh** — a report written 2 hours after the incident has gaps; write the timeline in real time, adding entries as you go.

## 11. Knowledge check

1. The game day's 90-minute time limit:
   a) Is a hard cutoff after which the environment is shut down  b) Sets the target MTTR and encourages structured triage rather than trial-and-error  c) Means you have exactly 30 minutes per fault  d) Applies only to the incident report, not the fix

2. The narrowest fix for a removed Key Vault role assignment is:
   a) Re-assign Owner to the managed identity  b) Re-grant the specific Key Vault Secrets User role on the specific secret  c) Enable public network access on Key Vault  d) Create a new managed identity

3. When an NSG test-ip-flow shows "Deny" for a known-good flow, the next step is:
   a) Restart the database  b) List the NSG rules and find the deny rule with the lowest priority number  c) Re-create the VNet  d) Check the private DNS zone

4. A blameless incident report focuses on:
   a) Who made the change that caused the fault  b) The technical evidence, the timeline, the fix, and the follow-up actions to prevent recurrence  c) Disciplinary actions for the person who injected the fault  d) A list of all Azure resources that were affected

**Answers:** 1-b, 2-b, 3-b, 4-b

## 12. Practical assignment

1. After the game day, replay the same three faults with a 45-minute time limit and measure whether practice reduces MTTR.
2. Write a runbook for the DNS fault (private DNS link removed) in the format: Symptom → Diagnostic command → Fix command → Verification command. This becomes the on-call reference.
3. Design a Chaos Studio experiment that injects the network fault (NSG rule change) on a schedule and tests whether the alert fires within 5 minutes.

## 13. Lesson summary

The game day combines every troubleshooting skill from the course: identity (Activity Log, role assignment), network (test-ip-flow, NSG rules), and DNS (nslookup, private DNS links). Three simultaneous faults require structured triage: treat each symptom independently, test from the application's exact subnet, and apply the narrowest fix. The 90-minute time limit trains structured diagnosis over trial-and-error. The incident report is the final deliverable: UTC timeline, impact, root cause, contributing factors, and follow-up actions. All resources are deleted and verified clean.

## 14. Further learning

- [Azure Network Watcher](https://learn.microsoft.com/en-us/azure/network-watcher/network-watcher-overview)
- [Azure Chaos Studio](https://learn.microsoft.com/en-us/azure/chaos-studio/chaos-studio-overview)
- [Site reliability engineering practices](https://learn.microsoft.com/en-us/azure/site-reliability-engineering/)
- [Blameless postmortems (Google SRE Book)](https://sre.google/sre-book/postmortem-culture/)
