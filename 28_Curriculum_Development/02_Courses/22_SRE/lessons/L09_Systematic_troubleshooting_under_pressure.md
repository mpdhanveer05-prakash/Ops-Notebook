---
id: C22-L09
title: "Systematic troubleshooting under pressure"
course: C22
module: C22-M4
lesson_number: 9
status: draft
validated_on: null
level: advanced
type: hands-on
estimated_minutes: 170
---

## 1. Lesson introduction

Troubleshooting under pressure — 3 AM, users screaming, executives pinging — is the technical core of SRE. Engineers who improvise in this state make bad decisions, change too many things at once, and often make incidents worse. This lesson teaches the hypothesis-driven troubleshooting method: a systematic, ordered process for identifying the root cause of a Brewbase incident even when you don't know what's wrong. It includes a three-fault lab that requires diagnosing each fault using only the method.

## 2. Prerequisites

- C22-L08: Incident roles, severity and communication
- C22-L03: SLIs that reflect what users experience

## 3. Learning objectives

By the end of this lesson you will be able to:

1. Apply the hypothesis-driven troubleshooting method to a production incident
2. Build an ordered list of hypotheses ranked by probability
3. Test hypotheses with the minimum number of commands
4. Diagnose three distinct Brewbase faults using only the method

## 4. Conceptual explanation

### Why improvisation fails under pressure

The improvised approach to troubleshooting:
1. Notice something is wrong
2. Try the last thing that fixed it
3. Try the second-last thing
4. Change something that "feels related"
5. Continue until something works, often for unknown reasons

This approach has well-documented failure modes:
- **Multiple simultaneous changes** make it impossible to know which change fixed the problem
- **Recency bias** makes engineers repeat solutions that worked before, missing novel causes
- **Tunnel vision** causes engineers to discount evidence that doesn't fit their initial hypothesis
- **Cargo-culting** produces fixes that work without explaining why

### The hypothesis-driven method

The structured approach:

```
1. Establish the symptom
   - What is the observable user impact?
   - When did it start?
   - What is the blast radius?

2. Form hypotheses
   - List every plausible cause in order of probability
   - Use the system model: what could cause this symptom?
   - Start with the most recent change

3. For each hypothesis (most probable first):
   a. Gather evidence (READ; do NOT change anything)
   b. Does the evidence support or refute the hypothesis?
   c. If refuted: move to next hypothesis
   d. If supported: form a targeted mitigation

4. Apply ONE change at a time
   - Apply the mitigation
   - Observe for 2–5 minutes
   - Did the symptom change?

5. If the symptom is gone: declare mitigation, begin root cause analysis
   If not: undo the change and move to next hypothesis

6. After resolution: document the hypothesis sequence and evidence
```

### Building a hypothesis list

For Brewbase's order placement SLI dropping to zero:

**Hypotheses ranked by probability:**
1. Recent deployment (check Kubernetes rollout history)
2. Environment variable fault injection (check pod env vars — FAIL_DB_POOL_SIZE)
3. Database connectivity (check DB pod health, pg_stat_activity)
4. Network policy change (check NetworkPolicy resources)
5. Certificate expiry (check TLS certificate dates)
6. Resource exhaustion — OOMKill (check pod events, kubectl describe)
7. External dependency (check inventory-api health)

The ranking reflects:
- **Most recent change first** — deployments and config changes are the most common incident cause
- **Highest impact first** — a DB outage affects everything; a cert expiry affects specific paths
- **Most testable first** — `kubectl rollout history` takes 5 seconds; tracing a network issue takes minutes

### Testing hypotheses with minimum commands

**Principle:** Read before you write. Gather evidence with the fewest commands that could distinguish between hypotheses.

```bash
# H1: Recent deployment?
kubectl rollout history deployment/orders-api -n brewbase-production
# Refuted if: no recent rollout / confirmed if: rollout 20 minutes ago

# H2: Environment variable fault?
kubectl get deployment orders-api -n brewbase-production -o json | \
  jq '.spec.template.spec.containers[].env[] | select(.value != null)'
# Look for: FAIL_DB_POOL_SIZE=true, WORKER_CRASH_RATE, INVENTORY_LATENCY_MS

# H3: Database connectivity?
kubectl exec -n brewbase-production deployment/orders-api -- \
  wget -qO- http://localhost:3000/health/db 2>&1
# Refuted if: returns {"status":"ok"}
# Supported if: connection refused / timeout

# H4: DB pool exhausted?
kubectl exec -n brewbase-production deployment/orders-api -- \
  wget -qO- http://localhost:3000/metrics 2>&1 | grep -E "db_pool|pool"
```

### One change at a time

The most common mistake in incident response is making multiple simultaneous changes:
- Engineer A restarts the orders-api deployment
- Engineer B increases the DB connection pool size
- Engineer C removes the FAIL_DB_POOL_SIZE env var

If the incident resolves, it is unknown which change fixed it. If a new incident appears, it is unknown which change caused it.

**Rule:** The IC authorises exactly ONE change at a time. After applying, observe for 2–5 minutes before the next change.

### Three Brewbase fault profiles

**Fault 1: FAIL_DB_POOL_SIZE=true**
- Symptom: orders-api returning 503; latency histogram spiking
- Key evidence: `db_pool_size_current` metric at 0; `pg_stat_activity` showing max connections
- Mitigation: remove env var OR increase pool size in deployment config

**Fault 2: WORKER_CRASH_RATE=0.8**
- Symptom: orders placing successfully (HTTP 200) but never reaching CONFIRMED state
- Key evidence: HTTP SLI shows 100%; async SLI shows 0%; worker pod restarting
- Mitigation: remove env var; check for OOMKill

**Fault 3: INVENTORY_LATENCY_MS=2000**
- Symptom: order placement latency >2s; timeout errors on some orders
- Key evidence: inventory-api call latency high; orders-api waiting on gRPC call
- Mitigation: remove env var; check inventory-api dependency timeout config

## 5. Architecture and working principles

```mermaid
graph TD
    SYMPTOM["Symptom observed\n(SLI drops, alert fires)"]
    H1["Hypothesis 1\n(most probable)"]
    H2["Hypothesis 2"]
    H3["Hypothesis 3"]
    EVIDENCE["Gather evidence\n(READ only)"]
    REFUTE["Evidence refutes H?\nMove to next"]
    SUPPORT["Evidence supports H?\nPropose mitigation"]
    CHANGE["Apply ONE change"]
    OBSERVE["Observe 2–5 min\nDid symptom change?"]
    RESOLVE["Symptom resolved\nDocument sequence"]
    UNDO["Undo change\nMove to next"]

    SYMPTOM --> H1 --> EVIDENCE --> REFUTE --> H2 --> EVIDENCE
    EVIDENCE --> SUPPORT --> CHANGE --> OBSERVE
    OBSERVE -- "Yes" --> RESOLVE
    OBSERVE -- "No" --> UNDO --> H3

    style CHANGE fill:#c62828,color:#fff
    style RESOLVE fill:#34a853,color:#fff
```

## 6. Real-world engineering examples

**The engineer who changed five things:** A Brewbase-equivalent incident (latency spike, 30% order failures). The on-call engineer, working alone and panicked, made five changes in 10 minutes: restarted the orders-api deployment, increased the DB connection pool, removed a feature flag, rolled back the last deploy, and restarted the worker. The latency returned to normal. No one knew which change fixed it. Three of the five changes had side effects that caused a second incident 4 hours later.

**The 3-command hypothesis test:** An SRE at an Indian fintech received a Sev-2 alert at 2 AM: payment processing failing for 15% of transactions. Hypothesis sequence:
1. Recent deployment? (`kubectl rollout history`) — yes, 2 hours ago
2. Rollback? (`kubectl rollout undo`) — YES, payment errors stopped within 2 minutes

Total intervention: 2 commands, 5 minutes. The systematic approach under pressure worked because it was practised during business hours.

**The diagnosis that saved the right system:** A team suspected the database was the cause of a Brewbase incident (order placement 503). Without the hypothesis-driven method, they would have restarted the database (risking data corruption). With the method: first read `kubectl get pods` → database pod was running. Read pod env vars → `FAIL_DB_POOL_SIZE=true` found. Remove env var → incident resolved in 2 minutes. Database never touched.

## 7. Technical demonstration

```bash
# --- Brewbase troubleshooting lab: three faults ---
# This lab runs on a kind cluster with Brewbase deployed.
# DO NOT look at the fault injection commands; run them in a separate terminal.

# Fault 1 injected. Start your investigation here.

# Step 1: Establish the symptom
# What is the SLI showing?
# In Prometheus: slo:sli_error:ratio_rate5m{sloth_service="brewbase-orders-api"}

# What do users see?
curl -X POST http://localhost:3000/api/orders \
  -H "Content-Type: application/json" \
  -d '{"item":"espresso","quantity":1}' \
  -w "\nHTTP Status: %{http_code}\n"

# Step 2: Check recent changes
kubectl rollout history deployment/orders-api -n brewbase-production
kubectl rollout history deployment/worker -n brewbase-production
kubectl rollout history deployment/inventory-api -n brewbase-production

# Step 3: Check pod health
kubectl get pods -n brewbase-production
kubectl describe pods -n brewbase-production -l app=orders-api | grep -A5 "Events:"

# Step 4: Check environment variables (most common fault source in labs)
kubectl get deployment orders-api -n brewbase-production -o json | \
  jq '.spec.template.spec.containers[].env'

# Step 5: Check application logs
kubectl logs -n brewbase-production deployment/orders-api --tail=30

# Step 6: Check database pool health
kubectl exec -n brewbase-production deployment/orders-api -- \
  wget -qO- http://localhost:3000/health/db

# Step 7: Check async pipeline health (is the worker processing orders?)
# In Prometheus: order_confirmation_duration_seconds_count
# If not increasing: worker is not processing

# Step 8: Check inventory-api latency
kubectl exec -n brewbase-production deployment/orders-api -- \
  wget -qO- http://inventory-api:8080/health

# --- After identifying the fault: apply ONE change ---
# Document: "My hypothesis was X. Evidence: Y. Mitigation: Z."
# Apply the fix. Wait 2 minutes. Check the SLI.
```

## 8. Hands-on lab

See [labs/LAB09_troubleshooting/README.md](../labs/LAB09_troubleshooting/README.md).

**Goal:** Three Brewbase faults are injected sequentially by the lab environment. For each fault, follow the hypothesis-driven method: establish the symptom, build a ranked hypothesis list, test hypotheses with read-only commands, propose and apply ONE mitigation, and confirm resolution.

**Faults injected (order unknown):**
1. FAIL_DB_POOL_SIZE=true
2. WORKER_CRASH_RATE=0.8
3. INVENTORY_LATENCY_MS=2000

**Success criteria:**
- Each fault diagnosed using the method (not by guessing the env var directly)
- Hypothesis sequence documented for each fault (hypothesis → evidence → outcome)
- No simultaneous changes during any fault
- All three faults resolved within 45 minutes total

## 9. Common mistakes and troubleshooting

| Mistake | Consequence | Fix |
|---|---|---|
| Skipping the read phase | Changes made without evidence; may apply wrong fix or cause new incident | Mandate: gather evidence before proposing any change |
| Hypothesis list never written down | Drift back to improvisation under pressure | Write the hypothesis list in the incident document before testing |
| Testing hypotheses with writes, not reads | Side effects make the incident harder to diagnose | Every hypothesis test should be a read command; a write is a mitigation, not a test |

## 10. Best practices

1. **Write the hypothesis list before testing any of them** — the act of writing slows down panic-driven improvisation.
2. **Rank hypotheses by probability, not by ease of testing** — the easiest test is not always the most informative.
3. **Document evidence as you gather it** — the scribe's timeline is the investigation log; evidence gathered without documentation is lost.
4. **Apply ONE change at a time** — this is the IC's responsibility; engineers in the incident channel must ask IC before changing anything.
5. **Distinguish mitigation from root cause** — removing an env var mitigates the incident; explaining why the env var was there is the root cause analysis.

## 11. Knowledge check

1. The first step in the hypothesis-driven troubleshooting method is:
   a) Apply a mitigation immediately to reduce user impact
   b) Establish the symptom: what is the observable user impact, when did it start, what is the blast radius
   c) Roll back the most recent deployment
   d) Restart the affected service

2. Hypotheses should be ranked by:
   a) How easy they are to test (fastest first)
   b) Probability — most likely causes first; recency of change is a strong signal; then by blast radius
   c) Alphabetical order
   d) The order in which the previous incident's hypotheses were listed

3. During hypothesis testing, the engineer should:
   a) Apply the mitigation immediately if the hypothesis is supported
   b) Gather evidence with read-only commands; a mitigation is a separate step, applied only after the IC authorises it
   c) Test multiple hypotheses simultaneously to save time
   d) Consult the postmortem archive before testing any hypothesis

4. Why is "apply ONE change at a time" a critical rule?
   a) Multiple simultaneous changes confuse the monitoring system
   b) Multiple simultaneous changes make it impossible to know which change caused which effect — the incident's root cause becomes undiagnosable, and new problems introduced by the extra changes cannot be isolated
   c) PagerDuty only supports one active change per incident
   d) Kubernetes does not support simultaneous configuration changes

**Answers:** 1-b, 2-b, 3-b, 4-b

## 12. Practical assignment

1. Using the hypothesis-driven method, write a complete diagnostic runbook for a Brewbase Sev-2 scenario where the async order confirmation SLI drops to 0% (orders place successfully but never reach CONFIRMED). Include: (a) hypothesis list ranked by probability, (b) evidence-gathering command for each hypothesis, (c) mitigation for the most probable hypothesis, (d) rollback step if the mitigation does not resolve the symptom.
2. Practice under pressure: set a 10-minute timer and diagnose the following evidence for a Brewbase incident (do not look up answers first):
   - SLI: availability = 100%, async confirmation = 10% (most orders not confirming)
   - `kubectl get pods` shows worker pod restarting (RESTARTS: 12)
   - `kubectl logs deployment/worker --previous` shows: `RuntimeError: crash rate 0.8 > random`
   - `kubectl get deployment worker -o json | jq '.spec.template.spec.containers[].env'` shows `WORKER_CRASH_RATE=0.8`
   - Write: (a) the incident hypothesis that explains all evidence, (b) the ONE mitigation command, (c) how you verify resolution.
3. Research the concept of "debugging by division" (also called binary search debugging). How does it relate to the hypothesis-driven method? When would you apply it to a Brewbase incident, and when would you use the linear hypothesis sequence?

## 13. Lesson summary

Improvisation under pressure produces multiple simultaneous changes, recency bias, and unresolvable causal ambiguity. The hypothesis-driven method gives a systematic alternative: establish the symptom, write a ranked hypothesis list, test with read-only commands, apply ONE change at a time, and document evidence throughout. The method works under pressure because it was practised outside of incidents. Three Brewbase faults (FAIL_DB_POOL_SIZE, WORKER_CRASH_RATE, INVENTORY_LATENCY_MS) provide concrete practice material with predictable evidence patterns and clear mitigations.

## 14. Further learning

- [Google SRE book Ch. 12: Effective Troubleshooting](https://sre.google/sre-book/effective-troubleshooting/) — the foundational text
- [The Checklist Manifesto (Atul Gawande)](https://www.amazon.in/Checklist-Manifesto-Things-Right-Checklist/dp/1846683149) — systematic approaches under pressure
- [Debugging hypothesis-driven method](https://sachachua.com/blog/2015/04/debugging-hypothesis-driven-approach/) — applied to software debugging
