---
id: C22-L08
title: "Incident roles, severity and communication"
course: C22
module: C22-M4
lesson_number: 8
status: draft
validated_on: null
level: intermediate
type: mixed
estimated_minutes: 130
---

## 1. Lesson introduction

When an incident fires, the first few minutes determine how long it lasts. Teams without defined roles improvise; improvisation under pressure means duplicated work, missed steps, and communication failures. This lesson defines the standard incident response roles, severity classification, communication cadence, and how to run a Brewbase incident from first alert to resolution.

## 2. Prerequisites

- C22-L07: Designing a sustainable on-call rotation

## 3. Learning objectives

By the end of this lesson you will be able to:

1. Assign the four standard incident roles and explain each responsibility
2. Classify an incident's severity using a structured rubric
3. Run a structured incident communication cadence (internal and external)
4. Conduct a 20-minute tabletop exercise for a Brewbase Sev-2 scenario

## 4. Conceptual explanation

### Incident roles

| Role | Responsibility | Who fills it |
|---|---|---|
| **Incident Commander (IC)** | Overall coordination; makes decisions; manages the incident channel; declares severity; calls resolution | On-call engineer (small teams), dedicated IC on rotation (large teams) |
| **Technical Lead (TL)** | Leads technical investigation; proposes and executes mitigations; reports status to IC | On-call engineer or domain expert |
| **Communications Lead (CL)** | Writes status page updates; drafts external notifications; runs stakeholder communication | Product manager, SRE, or customer-facing engineer |
| **Scribe** | Records the incident timeline in real time; captures decisions, actions, and findings in the incident document | Rotating team member; often a second SRE |

In small teams (< 10 engineers), one engineer may fill IC + TL, with the communications handled by a manager. The key is that each responsibility has an explicit owner — not that there are four separate people.

### Severity classification

| Severity | Description | Response | Example |
|---|---|---|---|
| **Sev-1** | Critical: service down or data loss; >50% of users affected; SLO budget exhausted | Immediate page; full incident response team; executive notification | Brewbase orders-api returning 503 for all users; payments failing |
| **Sev-2** | Major: significant degradation; 10–50% of users affected; SLO burning fast | Page primary on-call; IC + TL assigned; status page update | Brewbase latency >5s; some orders failing; async confirmation delayed |
| **Sev-3** | Minor: noticeable degradation; <10% of users affected; SLO within budget | Ticket filed; fix in next business day | Brewbase menu loading slowly; no order failures |
| **Sev-4** | Low: internal tooling or non-user-facing issue | Ticket; fix in next sprint | Brewbase dashboard slow; no user impact |

**Classification rules:**
- Classify by user impact, not by root cause
- Err on the side of higher severity; it is easy to downgrade
- Always re-evaluate severity as the incident progresses

### Communication cadence

**Internal (Slack/Teams incident channel):**
```
[00:00] IC: Incident declared Sev-2. IC: @alice. TL: @bob. Scribe: @carol. Bridge: meet.brewbase.io/incident
[00:05] TL: Investigating orders-api errors. FAIL_DB_POOL_SIZE suspected.
[00:10] TL: Confirmed: db pool exhausted. Mitigation: scaling connection pool.
[00:15] IC: Mitigation deployed. Monitoring for 10 minutes.
[00:25] IC: Error rate nominal. Declaring resolution. Post-mortem owner: @bob. DRI: @alice.
```

**External (status page, e.g. Statuspage.io):**
```
[00:05] INVESTIGATING: We are investigating elevated error rates on order placement.
[00:15] IDENTIFIED: We have identified the cause and deployed a mitigation.
[00:25] RESOLVED: Order placement is operating normally. Full post-mortem within 48 hours.
```

**Executive notification (Sev-1 only):**
```
[00:05] SMS/WhatsApp to VP Engineering:
  "Sev-1 incident: Brewbase orders-api down. IC: @alice. Bridge active.
   Impact: all orders failing. Update in 15 minutes."
```

### The incident command system

The Incident Command System (ICS) model, adapted from emergency services:
- **Unity of command**: every person has exactly one reporting line during an incident
- **Span of control**: each leader manages 3–7 people; for large incidents, appoint sub-commanders
- **Modular organisation**: the incident structure expands as needed; not all roles are filled for every incident
- **Common terminology**: "Sev-1", "mitigation", "resolution", "postmortem" have agreed definitions

### Tabletop exercise format

A tabletop exercise is a structured, low-stakes practice run. No systems are changed; participants talk through the response to a scenario.

Format:
1. Facilitator presents the scenario (5 min)
2. Team assigns roles (1 min)
3. Team talks through the response as if it were a real incident (10 min)
4. Facilitator reveals complications (2 min)
5. Team adjusts response (5 min)
6. Debrief: what went well? What was missing? (5 min)

## 5. Architecture and working principles

```mermaid
graph TD
    ALERT["Alert fires\n(Prometheus → PagerDuty)"]
    IC["Incident Commander\nassigned within 5 min"]
    ROLES["Roles assigned\nTL + CL + Scribe"]
    SEV["Severity classified\nSev-1/2/3/4"]
    BRIDGE["Incident channel opened\nconference bridge dialed"]
    TRIAGE["Technical triage\nIC directs TL"]
    COMMS["Communications cadence\nstatus page, executives"]
    RESOLVE["IC declares resolution"]
    PMO["Postmortem scheduled\n<48h for Sev-1/2"]

    ALERT --> IC --> ROLES --> SEV --> BRIDGE
    BRIDGE --> TRIAGE --> COMMS
    TRIAGE --> RESOLVE --> PMO

    style IC fill:#1565c0,color:#fff
    style RESOLVE fill:#34a853,color:#fff
```

## 6. Real-world engineering examples

**The incident that everyone led:** A startup had no defined incident roles. During a production outage, the CEO, three engineers, and the customer support lead all joined the Slack channel. All five proposed different mitigations. Two engineers executed conflicting changes simultaneously. The outage lasted 4 hours; without the conflicting changes, the root fix was available within 30 minutes. Post-incident: IC role defined; only the IC authorises changes during an incident.

**The status page that saved the relationship:** Brewbase's equivalent had a Sev-2 incident on a Friday evening. The CL posted status updates every 10 minutes. By the time large business customers noticed the slowness, they could see the status page and the resolution timeline. Support ticket volume was 60% lower than a previous similar incident where there had been no status page. Three enterprise customers specifically thanked the team for the communication.

**The severity mismatch:** An on-call engineer classified a database slowdown as Sev-3 because it "wasn't that bad." 40% of Brewbase orders were silently failing without an error response (they timed out). The lack of a Sev-2 declaration meant: no IC, no CL, no status page update, no executive notification. The incident ran for 2 hours without a war room. Had it been correctly classified as Sev-2 immediately: full response within 5 minutes, resolution likely within 30 minutes.

## 7. Technical demonstration

```bash
# Brewbase incident response runbook: orders-api Sev-2

# Step 1: Confirm the alert
kubectl get pods -n brewbase-production
kubectl logs -n brewbase-production deployment/orders-api --tail=50

# Step 2: Check the SLI
# In Prometheus:
# slo:sli_error:ratio_rate5m{sloth_service="brewbase-orders-api"}
# If > 0.01 (1%), this is a significant incident

# Step 3: Check recent deployments
kubectl rollout history deployment/orders-api -n brewbase-production

# Step 4: Check environment variables for fault injections
kubectl get deployment orders-api -n brewbase-production -o json | \
  jq '.spec.template.spec.containers[].env'

# Step 5: Check database connectivity
kubectl exec -n brewbase-production deployment/orders-api -- \
  wget -qO- http://localhost:3000/health/db

# Step 6: Check database pool metrics
kubectl exec -n brewbase-production deployment/orders-api -- \
  wget -qO- http://localhost:3000/metrics | grep db_pool
```

```markdown
## Incident document template

**Incident ID:** INC-2026-1124-001
**Severity:** Sev-2
**Declared:** 2026-11-24 14:32 IST
**IC:** @alice
**TL:** @bob
**CL:** @carol
**Scribe:** @dave

### Impact
Orders failing with HTTP 503. Estimated 35% of users affected.

### Timeline
- 14:30 IST: BrewbaseFastBurn alert fires (14.4× burn rate)
- 14:32 IST: Incident declared Sev-2. Roles assigned.
- 14:35 IST: Status page: INVESTIGATING
- 14:38 IST: TL confirms db pool exhausted (FAIL_DB_POOL_SIZE)
- 14:42 IST: Mitigation: pool size increased; rolling restart
- 14:50 IST: Error rate nominal. 10-minute watch period.
- 15:00 IST: Resolution declared.

### Root cause (preliminary)
Database connection pool configured too small for peak load.

### Action items
- [ ] Review pool sizing during load testing (owner: @bob, due: 2026-11-27)
- [ ] Add pool utilisation alert at 80% (owner: @alice, due: 2026-11-26)
```

## 8. Hands-on lab

**Goal:** Run a 20-minute tabletop exercise for a Brewbase Sev-2 scenario (FAIL_DB_POOL_SIZE fault injected; latency >3s; 20% order failure rate; async confirmations delayed). Assign roles, talk through the response, complete the incident document template, and draft the status page update.

**Scenario:** 14:30 IST. BrewbaseMediumBurn fires. The orders-api is returning HTTP 503 for approximately 20% of requests. The other 80% are completing but with 3-second latency. The barista board is showing stale orders. Customer support has received 12 tickets in the last 15 minutes.

**Roles to fill:** IC, TL, CL, Scribe

**Success criteria:**
- Roles assigned within 1 minute
- Severity classified (Sev-2) with justification
- Three diagnostic steps proposed by TL
- Status page update drafted within 10 minutes of declaration
- Incident document started (timeline, impact, action items)

## 9. Common mistakes and troubleshooting

| Mistake | Consequence | Fix |
|---|---|---|
| No IC declared | Multiple people lead simultaneously; conflicting actions | First person on-call declares IC role in the first message |
| Severity classified by root cause, not user impact | Sev-3 assigned to a 40% failure rate | Always classify by: "What % of users are impacted?" |
| Status page updated too late | Customer support ticket storm; reputation damage | First status page update within 10 minutes of a Sev-2 declaration |

## 10. Best practices

1. **Declare the IC role in the first message** — "I am IC for this incident" sets the tone; ambiguity causes chaos.
2. **Classify by impact, not cause** — a "minor" DB slowdown that breaks 40% of orders is a Sev-2.
3. **Update the status page every 10 minutes during active incidents** — silence reads as incompetence to customers.
4. **Keep the incident channel noise-low** — only IC, TL, and CL speak; engineers working on fixes post to a thread, not the main channel.
5. **Post "declared resolution"** — there is no incident without a declared resolution; the incident channel should end with the IC's explicit statement.

## 11. Knowledge check

1. The Incident Commander's primary responsibility is:
   a) Executing the technical mitigation directly
   b) Coordinating the incident response, making decisions, managing the incident channel, and declaring resolution — not necessarily doing the technical work
   c) Writing the postmortem
   d) Updating the status page

2. If an incident affects 40% of Brewbase orders with HTTP 503 errors, the correct severity is:
   a) Sev-4 (internal issue)
   b) Sev-3 (minor, <10% affected)
   c) Sev-2 (major, 10–50% affected)
   d) Sev-1 (critical, >50% affected)

3. The Communications Lead's status page update should go out within:
   a) 1 minute — faster is always better
   b) 10 minutes of declaration for a Sev-2 — enough time to know you have an incident but fast enough to manage customer expectations
   c) 1 hour — wait until you know the root cause
   d) After resolution — only post when you can describe the fix

4. A tabletop exercise differs from a live incident simulation in that:
   a) Tabletop exercises use real production systems
   b) Tabletop exercises are purely verbal/discussion-based — no systems are changed, risk is near zero, and the focus is on roles, communication, and decision-making under pressure
   c) Tabletop exercises require a PagerDuty account
   d) Tabletop exercises take 2 days to run

**Answers:** 1-b, 2-c, 3-b, 4-b

## 12. Practical assignment

1. Write a severity rubric for Brewbase with four levels. For each level, define: (a) maximum percentage of users affected, (b) maximum error budget consumption per hour, (c) whether the status page is updated, (d) whether executive notification is required. The rubric should be specific enough that any engineer can classify an incident independently.
2. Write a complete 90-second IC declaration script for a Brewbase Sev-2 incident. Include: incident ID, severity, role assignments, impact summary, first action, and next check-in time. This script should be what the on-call engineer says in the first 90 seconds of a Brewbase incident.
3. Research how Google's Production Excellence (ProdEx) programme formalises incident response roles and severity classification. What is the Google equivalent of "Incident Commander"? How does the classification rubric differ from the one in this lesson?

## 13. Lesson summary

Incident response without defined roles is improvisation under pressure — the worst conditions for good decisions. The four core roles (IC, TL, CL, Scribe) distribute responsibility and prevent duplication. Severity classification must be based on user impact, not root cause, and always errs toward higher severity. The communications cadence — status page within 10 minutes, updates every 10 minutes — manages customer expectations. Tabletop exercises build muscle memory for the roles and communication cadence at zero risk. The incident ends when the IC declares resolution and schedules the postmortem.

## 14. Further learning

- [Google SRE book Ch. 14: Managing Incidents](https://sre.google/sre-book/managing-incidents/) — the definitive reference for incident roles
- [PagerDuty incident response guide](https://response.pagerduty.com/) — comprehensive open-source incident response playbook
- [Incident command system (ICS)](https://training.fema.gov/emiweb/is/icsresource/) — the emergency services model that SRE incident response adapts
