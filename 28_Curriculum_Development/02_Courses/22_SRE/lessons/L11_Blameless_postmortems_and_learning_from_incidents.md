---
id: C22-L11
title: "Blameless postmortems and learning from incidents"
course: C22
module: C22-M4
lesson_number: 11
status: draft
validated_on: null
level: intermediate
type: mixed
estimated_minutes: 130
---

## 1. Lesson introduction

A postmortem is the most valuable output of an incident — not because it assigns blame, but because it converts a costly failure into permanent organisational learning. A blameless postmortem focuses on the system, the conditions that made the failure possible, and the changes needed to prevent it. This lesson teaches how to write a postmortem that is worth reading and that actually changes behaviour, using the Brewbase DB pool exhaustion incident from the previous lessons as the base.

## 2. Prerequisites

- C22-L10: Full incident simulation with roles and communications

## 3. Learning objectives

By the end of this lesson you will be able to:

1. Explain the blameless postmortem philosophy and why blame is counter-productive
2. Write a complete postmortem document from an incident record
3. Build a 5-Why analysis and a contributing factors map
4. Write action items that are specific, owned, and time-boxed

## 4. Conceptual explanation

### Why blameless?

The goal of a postmortem is to understand HOW a failure happened, not WHO caused it. The human who made a mistake is not the root cause; the system that allowed a mistake to have catastrophic effects is.

**The Fundamental Attribution Error** in incident analysis: when something goes wrong, observers blame the individual (the engineer who deployed; the operator who clicked the wrong button) rather than the system conditions (insufficient testing, missing safeguards, unclear runbooks, unacceptable time pressure).

**Why blame prevents learning:**
- Engineers who fear blame learn not to disclose their actions during incidents
- Blame produces "safer" decisions (don't deploy, don't change anything) that reduce reliability
- Blame focuses on the last actor in the chain, missing the upstream system failures

**The blameless alternative:** Every person acted with good intentions, with the information and tools available to them, in the time and pressure conditions they were under. If the same person were placed in the same situation again, they would make the same decision. The fix is to change the situation, not to blame the person.

### Postmortem structure

```markdown
# Postmortem: [Incident ID] [Brief description]

**Date:** YYYY-MM-DD
**Author:** [Name]
**Status:** Draft / Under review / Final
**Severity:** Sev-N
**Duration:** X hours Y minutes
**Reviewers:** [Names]

## 1. Executive summary
One paragraph: what happened, impact, what was done, current state.

## 2. Impact
- Users affected: N (X% of daily users)
- Error budget consumed: X minutes (Y% of monthly budget)
- Estimated business impact: [revenue/orders/SLA credit]
- Duration of user-visible impact: X minutes

## 3. Timeline
| Time (IST) | Event |
|---|---|
| 14:30 | BrewbaseFastBurn fires |
| 14:32 | IC declares Sev-2 |
| ... | ... |
| 15:00 | Resolution declared |

## 4. Root cause
One sentence: the specific technical condition that caused the incident.

## 5. Contributing factors
What system conditions made this failure possible? (Use 5 Whys)

## 6. What went well
Genuinely good things that happened during the incident.

## 7. What could have been better
Systemic improvements needed (not: "X should have been more careful").

## 8. Action items
| Action | Owner | Due date | Priority |
|---|---|---|---|
| Increase DB pool size alert at 80% | @alice | 2026-11-28 | High |
| Load test with 2× peak traffic | @bob | 2026-12-05 | Medium |

## 9. Lessons learned
What should other teams know about this failure mode?
```

### The 5-Why analysis

Five Whys is a technique for tracing from symptom to root cause:

```
Symptom: Brewbase orders-api returning 503 for 35% of users

Why 1: Why was the orders-api returning 503?
  → Because the database connection pool was exhausted

Why 2: Why was the connection pool exhausted?
  → Because request volume was 2× normal due to client retries

Why 3: Why were clients retrying?
  → Because inventory-api responses were taking >2000ms (the client timeout)

Why 4: Why was inventory-api slow?
  → Because the INVENTORY_LATENCY_MS environment variable was set to 2000
    (or in production: a dependency upgrade had a performance regression)

Why 5: Why was this not caught before production?
  → Because the dependency upgrade was not load-tested at peak traffic levels
  → Because the monitoring did not alert on inventory-api latency degradation
  → Because the client retry behaviour under latency was not documented

Root causes (systemic):
1. No load test for dependency upgrades
2. No latency SLI for the inventory-api
3. Client retry storm under upstream latency not documented or tested
```

The root cause is never "someone made a mistake." It is always a system condition.

### Writing action items that work

| Bad action item | Why it fails | Good alternative |
|---|---|---|
| "Be more careful with environment variables" | No owner, no due date, no measurable outcome | "Add admission webhook that blocks deployment of FAIL_ env vars in production. Owner: @alice. Due: 2026-11-30" |
| "Improve monitoring" | Vague; no specific metric or alert defined | "Add PrometheusRule: alert when inventory-api p99 latency > 500ms for 5m. Owner: @bob. Due: 2026-11-27" |
| "Review the runbook" | No specific gap identified | "Add 'check upstream dependency latency' to the orders-api troubleshooting runbook, step 3. Owner: @carol. Due: 2026-11-29" |

Good action items are SMART: Specific, Measurable, Assigned (owner), Realistic, Time-boxed.

### What went well (and why it matters)

Postmortems should not only document failures. Identifying what went well reinforces good practices:
- The on-call engineer responded within 4 minutes (target: 5 minutes) — the escalation policy worked
- The Communications Lead posted the first status page update within 8 minutes — customer communication was timely
- The IC maintained one-change-at-a-time discipline, allowing clear causal attribution

Teams that only document failures develop a negative association with postmortems. Teams that document successes too learn what to repeat.

## 5. Architecture and working principles

```mermaid
graph TD
    INCIDENT["Incident\n(timeline, evidence)"]
    TIMELINE["Detailed timeline\n(from scribe notes)"]
    FIVEWHY["5-Why analysis\n(trace symptom to root cause)"]
    FACTORS["Contributing factors\n(system conditions)"]
    WELLGOOD["What went well\n(reinforce practices)"]
    ACTIONS["Action items\n(SMART: specific, owned, dated)"]
    REVIEW["Postmortem review meeting\n(blameless discussion)"]
    SHARE["Share widely\n(all engineers learn)"]

    INCIDENT --> TIMELINE --> FIVEWHY --> FACTORS
    INCIDENT --> WELLGOOD
    FACTORS --> ACTIONS --> REVIEW --> SHARE

    style FIVEWHY fill:#1565c0,color:#fff
    style SHARE fill:#34a853,color:#fff
```

## 6. Real-world engineering examples

**The postmortem that changed hiring:** At Google, an SRE team wrote a postmortem for a 6-hour Docs outage. The contributing factor chain led back to a manual configuration step in the deployment runbook that had no automated check. The action item: eliminate all manual steps from the deployment runbook within one quarter. This required hiring two additional engineers. The VP approved the headcount. The postmortem was the evidence. Without the blameless root cause analysis, the headcount request would have been "we need more people" with no specific justification.

**The postmortem that wasn't:** A team at an Indian fintech had an incident every 2–3 weeks from the same root cause: an undocumented manual step in the database migration runbook. Each time, the on-call engineer wrote a brief incident report blaming the engineer who had forgotten the step. After 7 incidents in 6 months, the SRE lead required a blameless postmortem. The 5-Why analysis took 15 minutes: Why did the step get missed? → Because it was not in the runbook. Why was it not in the runbook? → Because it was added verbally in a 2019 meeting. Why was it not added to the runbook after the first miss? → Because the incident reports blamed the engineer rather than the system. The runbook was fixed. The incident never recurred.

**The "what went well" that saved the on-call program:** A team was considering eliminating on-call after several engineers complained about alert noise. The postmortem for the most recent Sev-2 incident included a "what went well" section documenting that the on-call engineer had caught a cascade before it became Sev-1, saving an estimated 2 hours of outage. The engineer was recognised in the team meeting. The on-call program was not eliminated; instead, the alert noise was addressed.

## 7. Technical demonstration

```markdown
# Postmortem: INC-2026-1124-001
# Orders-api DB pool exhaustion with inventory cascade

**Date:** 2026-11-24
**Author:** @bob (Technical Lead)
**Status:** Draft
**Severity:** Sev-2
**Duration:** 28 minutes
**Reviewers:** @alice (IC), @carol (CL), @dave (Scribe)

## 1. Executive summary
On 2026-11-24 at 14:30 IST, the Brewbase orders-api began returning HTTP 503 for
approximately 35% of order placement requests. Root cause: INVENTORY_LATENCY_MS=2000
was injected (a lab fault), causing the inventory-api to respond slowly. Orders-api
clients retried timed-out requests, doubling the request rate. The doubled request
rate exhausted the DB connection pool. Two mitigations were applied sequentially:
(1) INVENTORY_LATENCY_MS removed (latency normalised), (2) DB pool size increased
(availability restored). Total user-visible impact: 28 minutes. 65% of monthly
error budget consumed.

## 2. Impact
- Users affected: ~35% of concurrent users (estimated 420 users)
- Error budget consumed: 28.5 minutes (66% of 43.2-minute monthly budget)
- Business impact: approximately 150 orders failed; estimated £750 in lost revenue
- Duration: 14:32–15:00 IST (28 minutes)

## 3. Timeline
| Time (IST) | Event |
|---|---|
| 14:30 | BrewbaseFastBurn (critical) fires for availability and latency SLOs |
| 14:32 | @alice declares Sev-2. IC: @alice, TL: @bob, CL: @carol, Scribe: @dave |
| 14:35 | CL posts: "INVESTIGATING: elevated order placement errors" |
| 14:38 | TL: inventory-api latency identified as primary fault |
| 14:40 | IC authorises mitigation 1: INVENTORY_LATENCY_MS removed |
| 14:42 | Latency SLI recovers; availability SLI remains at 85% |
| 14:45 | TL: DB pool still exhausted; second fault identified |
| 14:47 | IC authorises mitigation 2: pool size increased from 10 to 25 connections |
| 14:52 | Availability SLI recovers to >99.9% |
| 15:00 | IC declares resolution after 10-minute watch period |

## 4. Root cause
The inventory-api response latency exceeded the orders-api client timeout (2000ms),
causing clients to retry, doubling the request rate, and exhausting the DB connection
pool.

## 5. Contributing factors (5-Why)

Why was the orders-api unavailable?
  → DB connection pool exhausted

Why was the pool exhausted?
  → Request rate was 2× normal due to client retries

Why were clients retrying?
  → inventory-api responses exceeded the 2000ms client timeout

Why was no alert in place for inventory-api latency degradation?
  → inventory-api has no latency SLI; only availability is monitored

Why was the client retry behaviour under upstream latency not documented?
  → The orders-api client configuration was set once at launch and never reviewed

**Root causes (systemic):**
1. No latency SLI for the inventory-api
2. Client retry behaviour under upstream latency not documented or tested
3. DB pool size not auto-scaled or alerting at high utilisation

## 6. What went well
- IC acknowledged the alert within 4 minutes (target: 5 minutes)
- TL used hypothesis-driven method; no simultaneous changes
- CL posted first status page update within 3 minutes of declaration
- Mitigation 1 was applied and monitored before mitigation 2 was considered

## 7. What could have been better
- The latency SLI did not exist for inventory-api; the fault was detected via orders-api impact, not at the source
- The DB pool size was set at an arbitrary value from 2024; it was not reviewed during last year's capacity planning

## 8. Action items
| Action | Owner | Due | Priority |
|---|---|---|---|
| Add latency SLI for inventory-api (PrometheusRule) | @bob | 2026-11-28 | High |
| Add alert: DB pool utilisation > 80% for 5 minutes | @alice | 2026-11-26 | High |
| Document client retry behaviour in orders-api runbook | @carol | 2026-12-01 | Medium |
| Review DB pool sizing at next capacity planning session | @alice | 2026-12-05 | Medium |

## 9. Lessons learned
- Upstream latency faults can cause downstream availability incidents via retry storms
- An SLI at the boundary of each service is as important as an SLI at the user-facing layer
- DB pool size should be a monitored metric, not a static configuration value
```

## 8. Hands-on lab

See [labs/LAB11_postmortem/README.md](../labs/LAB11_postmortem/README.md).

**Goal:** Using the incident record from LAB10 (or the scenario from C22-L10), write a complete blameless postmortem. Conduct the 5-Why analysis, identify systemic contributing factors (not individual blame), and write three SMART action items.

**Success criteria:**
- Timeline accurate and complete (matches the incident document from LAB10)
- 5-Why analysis traces to systemic root causes (zero instances of individual blame)
- Three action items: each with owner, due date, and specific measurable outcome
- "What went well" section with ≥2 genuine positives

## 9. Common mistakes and troubleshooting

| Mistake | Symptom | Fix |
|---|---|---|
| Root cause: "human error" | Action items are "train engineers better" | Root cause is always a system condition; human error is a symptom of a system that allowed the error to cause damage |
| Action items without owners | Items never completed; next postmortem has the same items | Assign a named engineer to each action item; make it visible in the team's sprint board |
| Postmortem not shared | Only the people in the incident learn | Share blameless postmortems with the whole engineering organisation |

## 10. Best practices

1. **Write the postmortem within 48 hours** — memories fade; the incident document while fresh is the primary source.
2. **Never use the word "failure" with a person's name** — "Alice's failure to..." is never an acceptable phrase in a blameless postmortem.
3. **Review postmortems in a meeting** — a postmortem reviewed in a 30-minute meeting generates more insights and action item buy-in than one that circulates via email only.
4. **Publish widely** — postmortems shared across the engineering organisation prevent the same failure in other teams.
5. **Follow up on action items** — a postmortem with no action item follow-up is a document, not a learning system.

## 11. Knowledge check

1. The blameless postmortem principle is based on the observation that:
   a) Engineers never make mistakes; only systems fail
   b) Individual actors in a system act with good intentions based on the information available; if the same person were in the same situation again, they would make the same decision — so changing the person does not fix the system
   c) Blame reduces morale and must be avoided for HR reasons
   d) Engineers who are blamed will leave the team

2. The 5-Why technique stops when:
   a) Five "why" questions have been asked (always exactly five)
   b) The analysis reaches a systemic condition that is actionable — a process, a tool, a policy, or a measurement that can be changed
   c) The root cause is "human error"
   d) The analysis reaches a hardware component

3. A good action item in a postmortem is:
   a) "Improve reliability of the orders-api"
   b) "Add PrometheusRule to alert when inventory-api p99 latency exceeds 500ms for 5 minutes; owner: @bob; due: 2026-11-28"
   c) "Review the incident with the team"
   d) "Be more careful with environment variables"

4. The "what went well" section of a postmortem serves to:
   a) Balance the negative content and avoid post-mortem fatigue
   b) Explicitly identify and reinforce practices that limited the blast radius, reduced MTTR, or maintained user communication — so those practices are repeated in future incidents
   c) Satisfy the HR requirement for positive feedback in performance records
   d) Identify which engineer performed best under pressure

**Answers:** 1-b, 2-b, 3-b, 4-b

## 12. Practical assignment

1. Write a complete blameless postmortem for the following scenario: Brewbase's worker service was deployed with WORKER_CRASH_RATE=0.8 accidentally left in the production deployment spec. For 90 minutes, 80% of orders never reached CONFIRMED state. Customers called support; the status page was never updated. The incident was resolved when an engineer noticed the env var during a routine pod inspection. No alert had fired. Use the full postmortem template from this lesson.
2. Apply the 5-Why technique to the following contributing factor: "The status page was not updated during the 90-minute incident." Trace it to a systemic root cause. Write a SMART action item that fixes the root cause, not the symptom.
3. Research Google's approach to postmortem culture as described in the SRE book and workbook. What is a "postmortem of postmortems"? How does Google measure the quality of its postmortems? What would you apply from Google's approach to Brewbase's postmortem practice?

## 13. Lesson summary

A blameless postmortem converts an incident into permanent organisational learning by focusing on system conditions, not individual actions. The 5-Why technique traces from symptom to systemic root cause; root causes are always actionable system conditions, never "human error." Action items must be SMART: specific, measurable, assigned to a named owner, realistic, and time-boxed. The "what went well" section reinforces practices that limited damage. Postmortems reviewed in meetings and shared broadly multiply the learning value. A postmortem culture is an engineering culture that gets better from its failures.

## 14. Further learning

- [Google SRE book Ch. 15: Postmortem Culture](https://sre.google/sre-book/postmortem-culture/) — the definitive reference
- [The PagerDuty postmortem guide](https://postmortems.pagerduty.com/) — practical format and examples
- [John Allspaw: Blameless postmortems](https://www.etsy.com/codeascraft/blameless-postmortems/) — the essay that introduced blameless culture to the tech industry
