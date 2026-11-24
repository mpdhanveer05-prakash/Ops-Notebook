---
id: C22-L10
title: "Full incident simulation with roles and communications"
course: C22
module: C22-M4
lesson_number: 10
status: draft
validated_on: null
level: advanced
type: hands-on
estimated_minutes: 180
---

## 1. Lesson introduction

Understanding incident roles and troubleshooting methods in isolation is not enough — a production incident combines both simultaneously, with communication pressure, partial information, and multiple faults that interact. This lesson runs a full Brewbase incident simulation: a cascading multi-fault scenario with all four roles active, real Prometheus metrics, a live status page, and a time-boxed resolution target. It is the most realistic incident practice available outside of a real production environment.

## 2. Prerequisites

- C22-L09: Systematic troubleshooting under pressure
- C22-L06: Symptom-based alerting and burn-rate alerts

## 3. Learning objectives

By the end of this lesson you will be able to:

1. Run a full Brewbase incident from alert to resolution with all four roles active
2. Apply the hypothesis-driven method while simultaneously managing communication
3. Diagnose a cascading multi-fault incident (two simultaneous faults)
4. Produce a complete incident document and status page timeline

## 4. Conceptual explanation

### The cascading incident

A cascading incident is one where a primary fault triggers secondary failures, or where two faults interact to produce a symptom neither would cause alone.

**Brewbase cascading scenario:**
1. `INVENTORY_LATENCY_MS=2000` is injected: order placement latency rises to 2.5s
2. Under the load, the orders-api's upstream timeout is 2000ms: some requests start timing out
3. Timed-out requests are retried by the client: the orders-api request rate doubles
4. The doubled request rate exhausts the DB connection pool: `FAIL_DB_POOL_SIZE=true` triggers

What the monitoring shows:
- Latency SLI: drops from 99% to 70% (latency > 500ms)
- Availability SLI: drops from 99.9% to 85% (some 503s)
- Async SLI: drops to 0% briefly (worker overwhelmed by retry backlog)
- Alert: BrewbaseFastBurn fires for both latency and availability SLOs

The root cause is the INVENTORY_LATENCY_MS fault; the DB pool exhaustion is a secondary effect. Fixing the DB pool alone will not resolve the incident — the latency will still cause timeouts and retries, which will re-exhaust the pool.

### Full incident simulation structure

The simulation runs for 45 minutes with a facilitator (or automated scenario script):

```
Phase 1 (0–5 min): Fault injected; alert fires; roles assigned; severity declared
Phase 2 (5–20 min): Investigation; first fault identified; mitigation #1 applied
Phase 3 (20–35 min): Second fault discovered; mitigation #2 applied; monitoring watch
Phase 4 (35–45 min): Resolution declared; incident document finalised; status page resolved
```

### Communication pressure

During the simulation, the Communications Lead receives:
- Automated "customer" messages: "Hey is Brewbase down? Our orders are failing"
- A manager request: "Can you send me a status update in 30 words?"
- A status page automated check: "Your status page has not been updated in 15 minutes"

These interruptions simulate real incident communication pressure. The CL must handle them without entering the technical investigation channel.

### The incident debrief

After the simulation, a 15-minute debrief covers:
- Did roles stay assigned? Did anyone take over someone else's responsibilities?
- Was the hypothesis sequence systematic, or did the team improvise?
- Did the IC maintain ONE-change-at-a-time discipline?
- Were status page updates timely?
- What would have been different with 10 more minutes? With 10 fewer people?

## 5. Architecture and working principles

```mermaid
graph TD
    INJECT["Fault injected\nINVENTORY_LATENCY_MS + cascade"]
    ALERT["BrewbaseFastBurn fires\n(latency + availability)"]
    IC["IC declares Sev-2\nAssigns roles"]
    TL["TL: hypothesis list\nread-only investigation"]
    CL["CL: status page update\nmanager comms"]
    SCRIBE["Scribe: timeline\nincident document"]
    MIT1["Mitigation 1\nINVENTORY_LATENCY_MS removed"]
    OBSERVE1["Observe: latency down\npool still exhausted"]
    MIT2["Mitigation 2\nDB pool size increased"]
    OBSERVE2["Observe: availability restored"]
    RESOLVE["IC declares resolution\nStatus page: RESOLVED"]
    PMO["Postmortem: 48h"]

    INJECT --> ALERT --> IC
    IC --> TL & CL & SCRIBE
    TL --> MIT1 --> OBSERVE1 --> MIT2 --> OBSERVE2 --> RESOLVE --> PMO

    style MIT1 fill:#c62828,color:#fff
    style RESOLVE fill:#34a853,color:#fff
```

## 6. Real-world engineering examples

**The incident that taught role discipline:** A team ran their first incident simulation. Within 3 minutes, the engineer assigned as TL started posting status page updates (the CL's job). The IC had to redirect them twice. After the simulation, the team realised: when the TL is also writing external communications, they cannot focus on the technical investigation, and the external communications are slower and less accurate. Post-simulation: IC explicitly re-assigns the TL if they drift into CL work.

**The cascading incident that wasn't caught:** At a Brewbase-equivalent, the team resolved the visible fault (latency spike: removed the latency injection) and declared resolution after 10 minutes. 20 minutes later, the availability SLI dropped again — the DB pool, which had been exhausted during the latency spike, had not been increased. The retry storm had grown the pool to its maximum active connections; without increasing the limit, any traffic spike would re-exhaust it. The team had fixed the proximate cause (latency), not the cascade effect (pool exhaustion). Full resolution took 90 minutes instead of 30.

**The status page that said nothing:** During a 45-minute incident, the Communications Lead was assisting with the technical investigation (a small team). The status page read "INVESTIGATING" for 40 minutes with no updates. After the incident, three enterprise customers escalated to the VP of Sales saying they had no information and were planning to switch vendors. Post-incident: CL role made non-negotiable; CL updates the page every 10 minutes even if the update is just "Still investigating. No new information."

## 7. Technical demonstration

```bash
# --- Brewbase full incident simulation: setup script ---
# Facilitator runs this; students do NOT look at this section

#!/bin/bash
# Phase 1: inject primary fault
echo "[SIMULATION] Injecting INVENTORY_LATENCY_MS=2000"
kubectl set env deployment/inventory-api INVENTORY_LATENCY_MS=2000 \
  -n brewbase-production

# Phase 2 (automated, 10 min later): cascade trigger
# (The DB pool will exhaust naturally under retry load)
# Manual acceleration for the lab:
sleep 300  # wait 5 minutes for latency to build retry storm
echo "[SIMULATION] Accelerating cascade: injecting FAIL_DB_POOL_SIZE=true"
kubectl set env deployment/orders-api FAIL_DB_POOL_SIZE=true \
  -n brewbase-production

# --- Student investigation commands (permitted) ---

# Confirm the alerts
kubectl -n monitoring port-forward svc/alertmanager-main 9093
# Open http://localhost:9093 → see BrewbaseFastBurn (critical)

# Check all relevant SLIs in Prometheus
# slo:sli_error:ratio_rate5m{sloth_service="brewbase-orders-api"}
# slo:sli_error:ratio_rate5m{sloth_service=~"brewbase.*"}

# H1: Recent deployment?
kubectl rollout history deployment/orders-api -n brewbase-production
kubectl rollout history deployment/inventory-api -n brewbase-production

# H2: Environment variable fault?
for svc in orders-api inventory-api worker; do
  echo "=== $svc env ==="
  kubectl get deployment $svc -n brewbase-production -o json | \
    jq -r '.spec.template.spec.containers[].env[] | "\(.name)=\(.value)"' 2>/dev/null
done

# H3: Where is the latency coming from?
# Check if orders-api is waiting on inventory-api
kubectl logs -n brewbase-production deployment/orders-api --tail=30 | grep -i "inventory\|latency\|timeout"

# H4: DB pool status
kubectl exec -n brewbase-production deployment/orders-api -- \
  wget -qO- http://localhost:3000/metrics | grep -E "pool|connection"
```

## 8. Hands-on lab

See [labs/LAB10_incident_simulation/README.md](../labs/LAB10_incident_simulation/README.md).

**Goal:** Run the full 45-minute Brewbase incident simulation with all four roles active. The facilitator (or automated script) injects a cascading multi-fault scenario. All participants follow their role responsibilities throughout.

**Role assignments:**
- IC: makes all change decisions, declares severity, calls resolution
- TL: owns the technical investigation; uses hypothesis-driven method
- CL: owns all external communication; updates status page every 10 minutes
- Scribe: maintains the incident document timeline in real time

**Scenario hint:** Two faults are injected. The first is a dependency latency fault. It causes a cascade. Resolving only one fault will not restore the SLI to target.

**Success criteria:**
- Complete incident document (timeline, hypotheses, evidence, mitigations, resolution)
- Status page with ≥3 updates during the incident (within 10 min of declaration, mid-incident, resolution)
- Both faults identified and mitigated
- Resolution declared within 45 minutes
- Debrief conducted (5 min): what roles drifted? What was the IC's most important decision?

## 9. Common mistakes and troubleshooting

| Mistake | Consequence | Fix |
|---|---|---|
| TL starts drafting the status page | Investigation slows; status page is less accurate | IC explicitly re-assigns: "TL, focus on investigation; CL owns the status page" |
| IC makes a change without telling anyone | Scribe misses the change; evidence tracking breaks | IC announces every change in the incident channel before executing |
| Declaring resolution before watching for 5 minutes | Secondary fault re-surfaces after declaration; second incident creates confusion | Minimum 5-minute watch after last mitigation before declaring resolution |

## 10. Best practices

1. **Brief the roles before the simulation starts** — 2 minutes of role clarification prevents 20 minutes of drift.
2. **CL updates even when there is nothing new to say** — "Still investigating. No change to impact. Next update in 10 minutes." is a valid and valuable update.
3. **Treat "monitoring watch" as active, not passive** — the TL should state what metrics they are watching and what threshold would trigger a next action.
4. **The scribe's document is the incident record** — it must be complete enough for a postmortem author who was not present to reconstruct the timeline.
5. **Debrief within 30 minutes of resolution** — the experience is freshest; role drift and decision points are easiest to identify.

## 11. Knowledge check

1. A cascading incident differs from a single-fault incident in that:
   a) Cascading incidents always involve more than three services
   b) A primary fault triggers secondary effects; resolving only the proximate symptom (or only one fault) may leave the cascade in place, causing the incident to recur
   c) Cascading incidents are always Sev-1
   d) Cascading incidents require a different severity rubric

2. During a full incident simulation with all four roles, the Technical Lead should:
   a) Also update the status page to save time
   b) Focus exclusively on the technical investigation; external communications are the CL's responsibility — mixing the two roles slows both
   c) Declare resolution once the first fault is mitigated
   d) Manage the incident channel alongside the IC

3. The Communications Lead's minimum update frequency during an active Sev-2 incident is:
   a) Every 2 minutes
   b) Every 10 minutes — even if the only update is "still investigating, no new information"
   c) After each mitigation is applied
   d) After resolution is declared

4. A "monitoring watch" after applying a mitigation should last at least:
   a) 30 seconds — if the metrics don't respond immediately, the mitigation didn't work
   b) 5 minutes — allows time for metrics to stabilise, for secondary effects to become visible, and for the IC to confirm the symptom is resolved
   c) 1 hour — to ensure no recurrence
   d) Until the error budget is fully restored

**Answers:** 1-b, 2-b, 3-b, 4-b

## 12. Practical assignment

1. Write a full incident simulation scenario for Brewbase (not the one used in the lab). The scenario must: (a) inject exactly two faults that interact, (b) produce at least two distinct SLI drops, (c) have a primary fault whose fix does NOT resolve the secondary effect. Include the facilitator's script (what is injected and when), the expected student hypothesis sequence, and the two mitigations required.
2. After running the lab simulation, write the incident postmortem (use the template from C22-L11 once it is available, or use the template from C22-L08). Include: timeline, root cause, contributing factors, impact, and three action items with owners and due dates.
3. Research how Google conducts DiRT (Disaster Recovery Testing) exercises. How do they compare to the tabletop exercise (C22-L08) and the full simulation (this lesson)? What is the purpose of injecting faults into the actual production system rather than a simulation environment?

## 13. Lesson summary

A full incident simulation combines all previous skills simultaneously: role assignment, severity classification, hypothesis-driven troubleshooting, one-change-at-a-time discipline, and communication cadence. Cascading incidents require identifying both the primary fault and the cascade effect; resolving only the proximate symptom risks recurrence. The simulation's debrief is as valuable as the simulation itself: role drift, decision points, and communication failures are most visible immediately after the exercise. The goal is not a perfect simulation but practice that builds the muscle memory to stay systematic under real production pressure.

## 14. Further learning

- [Google SRE book Ch. 14: Managing Incidents](https://sre.google/sre-book/managing-incidents/) — incident management reference
- [PagerDuty incident response playbook](https://response.pagerduty.com/) — open-source playbook with templates
- [Google DiRT (Disaster Recovery Testing)](https://www.usenix.org/conference/lisa11/dirt-lessons-learned-googles-disaster-recovery-testing) — production fault injection exercises
