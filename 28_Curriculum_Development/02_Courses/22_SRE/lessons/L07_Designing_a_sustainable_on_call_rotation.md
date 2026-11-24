---
id: C22-L07
title: "Designing a sustainable on-call rotation"
course: C22
module: C22-M3
lesson_number: 7
status: draft
validated_on: null
level: intermediate
type: mixed
estimated_minutes: 120
---

## 1. Lesson introduction

On-call is one of the most visible — and most easily abused — parts of SRE practice. A well-designed on-call rotation means engineers can sleep, incidents are responded to promptly, and the team does not burn out. A poorly designed rotation means alert fatigue, missed incidents, high attrition, and an SRE team that spends all its time reacting rather than engineering. This lesson teaches how to design a sustainable on-call rotation, what tooling to evaluate, and how to apply the SRE on-call principles to Brewbase.

## 2. Prerequisites

- C22-L06: Symptom-based alerting and burn-rate alerts

## 3. Learning objectives

By the end of this lesson you will be able to:

1. Apply the SRE on-call principles to design a sustainable rotation
2. Choose between on-call rotation models for a given team size and time zone
3. Configure escalation policies that ensure coverage without exhausting the team
4. Measure on-call health metrics and identify burnout risk

## 4. Conceptual explanation

### The SRE on-call principles

1. **On-call engineers should be able to focus** — no more than 2 significant events per 12-hour on-call shift
2. **Compensation is required** — time-off-in-lieu or financial compensation for out-of-hours pages
3. **At least two engineers per rotation** — a single-engineer rotation has no coverage, no backup, no vacation
4. **The pager is not a task queue** — escalate or close, do not carry items between shifts
5. **On-call health is a team metric** — high page rates and low sleep rates are organisational problems, not individual ones

### On-call rotation models

| Model | How it works | Minimum team size | Best for |
|---|---|---|---|
| **Follow-the-sun** | Different regions cover different hours; no out-of-hours for anyone | 3 regions × 2 engineers = 6 | Global companies; 24/7 coverage without night shifts |
| **Weekly rotation** | One engineer is primary for the full week | 4–6 engineers | Small teams; stable services |
| **Daily rotation** | Primary changes each day | 5–7 engineers | Teams that prefer daily handoffs |
| **Pooled rotation** | A rotation pool of engineers drawn from multiple teams | 8+ engineers | Platform SRE teams supporting many services |
| **Embedded on-call** | Each product team carries their own on-call | Per team: 4–5 | Mature DevOps organisations |

For Brewbase's team of 8 engineers in one time zone: a weekly rotation with 8-person pool gives each engineer one week every 2 months. This is sustainable.

### Escalation policy design

```
Level 1 (Primary on-call):  First page; 5-minute response SLA
Level 2 (Secondary on-call): Pages if L1 does not acknowledge within 10 minutes
Level 3 (Team lead/manager): Pages if L2 does not acknowledge within 10 minutes
Level 4 (VP Engineering):   For extended outages (>30 min) or severity 1 incidents
```

**Golden rule:** The escalation policy is a safety net, not a primary path. If Level 2 is paged regularly, Level 1 is overloaded or the alert thresholds are wrong.

### On-call health metrics

| Metric | Healthy | At risk | Intervention needed |
|---|---|---|---|
| Pages per on-call shift (12h) | 0–2 | 3–5 | 6+ |
| Percentage of pages requiring action | >80% | 60–80% | <60% |
| Median response time | <5 min | 5–15 min | >15 min |
| Time to triage | <15 min | 15–30 min | >30 min |
| Pages between midnight and 7am per week | 0–1 | 1–3 | 4+ |
| Post-shift fatigue reports (self-reported) | Rare | Occasional | Regular |

### On-call handoff

A healthy on-call handoff takes 15 minutes and covers:
1. Active incidents (open tickets, ongoing investigations)
2. Known risk areas (recent deployments, upcoming maintenance)
3. SLO status (current error budget, any active alerts)
4. Action items left from the outgoing on-call shift

A template:

```markdown
## On-call handoff: 2026-11-24 18:00 IST

### Active incidents
- None

### Known risks
- orders-api v2.3.1 deploying tomorrow 10:00 — watch error rate for 30min post-deploy
- PostgreSQL connection pool size changed — monitor `pg_stat_activity` during peak

### SLO status
- orders-api: 99.94% (budget 71% remaining, healthy)
- inventory-api: 99.5% (budget 25% remaining, elevated)

### Action items for incoming on-call
- Review slow-burn ticket #1234 for inventory-api (3× burn for 48h)
```

### PagerDuty as the reference implementation

PagerDuty is the dominant on-call management platform. Core concepts applicable to any tool:
- **Service**: a logical group of alerts (e.g., Brewbase orders-api)
- **Escalation policy**: the sequence of people to page
- **On-call schedule**: who is on-call when
- **Override**: temporary change to cover vacation, illness, etc.
- **Incident**: a PagerDuty record linking alert, assignment, and timeline
- **Postmortem link**: each major PagerDuty incident should link to its postmortem

**Alert routing:**
```
Prometheus alert fires
  → Alertmanager routes to PagerDuty (by severity label)
    → PagerDuty triggers incident
      → Escalation policy determines who is paged
        → Engineer acknowledges within SLA
          → Resolves or escalates
```

## 5. Architecture and working principles

```mermaid
graph TD
    ALERT["Prometheus burn-rate alert\n(critical or warning)"]
    AM["Alertmanager\nroutes by severity"]
    PD["PagerDuty / on-call tool\nescalation policy"]
    L1["Primary on-call\n5-min response SLA"]
    L2["Secondary on-call\n10-min escalation"]
    RESOLVE["Acknowledge\ntriage\nresolve or escalate"]

    ALERT --> AM --> PD --> L1
    L1 -- "no ack in 10 min" --> L2
    L1 --> RESOLVE
    L2 --> RESOLVE

    style L1 fill:#1565c0,color:#fff
    style RESOLVE fill:#34a853,color:#fff
```

## 6. Real-world engineering examples

**The 3 AM problem:** An SRE team at an Indian fintech had an on-call rotation with 4 engineers. Each engineer was on-call for one week in four. During on-call weeks, engineers averaged 3 wake-ups per night. After 6 months, two engineers resigned citing burnout. Investigation: 60% of pages were for a batch job that could safely wait until morning. After rescheduling the batch job and adding a "defer until 8am" alert category, night wake-ups dropped to 0.5 per week.

**The global rotation that worked:** A platform team at a GCC (Bengaluru, Pune, Dublin) implemented a follow-the-sun rotation. Bengaluru covered 06:30–14:30 IST, Pune covered 14:30–22:30 IST, Dublin covered 22:30–06:30 IST (which was 18:00–02:00 local). No engineer was woken after midnight in their own time zone. MTTR improved 25% because the responding engineer was awake and focused.

**The handoff that caught an impending outage:** An outgoing on-call engineer at Brewbase noted in their handoff that the inventory-api's connection pool was at 85% utilisation (up from 60% the previous week). The incoming on-call engineer raised a Jira ticket and reduced traffic to inventory-api during peak hours. The connection pool reached 100% two days later — but the alert and mitigation plan were already in place.

## 7. Technical demonstration

```yaml
# PagerDuty Escalation Policy via Terraform (conceptual — no cloud credentials required)
# Shows the structure; not to be applied without real PagerDuty credentials

resource "pagerduty_escalation_policy" "brewbase" {
  name      = "Brewbase SRE Escalation"
  num_loops = 2  # escalate up to 2 times before creating an incident anyway

  rule {
    escalation_delay_in_minutes = 10
    target {
      type = "schedule_reference"
      id   = pagerduty_schedule.brewbase_primary.id
    }
  }

  rule {
    escalation_delay_in_minutes = 10
    target {
      type = "schedule_reference"
      id   = pagerduty_schedule.brewbase_secondary.id
    }
  }

  rule {
    escalation_delay_in_minutes = 10
    target {
      type = "user_reference"
      id   = pagerduty_user.sre_lead.id
    }
  }
}

# Alertmanager routing to PagerDuty
# alertmanager-config.yaml
route:
  receiver: "null"
  group_by: ["alertname", "sloth_service"]
  routes:
    - match:
        severity: critical
      receiver: pagerduty-critical
      group_wait: 30s
      group_interval: 5m
      repeat_interval: 1h

    - match:
        severity: warning
      receiver: pagerduty-warning
      group_wait: 2m
      group_interval: 15m
      repeat_interval: 4h

receivers:
  - name: pagerduty-critical
    pagerduty_configs:
      - routing_key: "${PAGERDUTY_INTEGRATION_KEY}"
        severity: critical
        description: "{{ .CommonAnnotations.summary }}"

  - name: pagerduty-warning
    pagerduty_configs:
      - routing_key: "${PAGERDUTY_INTEGRATION_KEY}"
        severity: warning
```

```bash
# On-call health metrics query (Prometheus)
# Pages per on-call engineer per 12h shift (Alertmanager-sourced)
# This requires Alertmanager to export metrics via /metrics endpoint

# Count of critical alerts fired in last 24h
sum(increase(alertmanager_notifications_total{
  severity="critical",
  integration="pagerduty"
}[24h]))

# Alert-to-action ratio (requires PagerDuty API or manual measurement)
# Actionable: acknowledged AND resolved (not auto-resolved)
# Non-actionable: auto-resolved without acknowledgement
```

## 8. Hands-on lab

See [labs/LAB07_on_call_rotation/README.md](../labs/LAB07_on_call_rotation/README.md).

**Goal:** Configure Alertmanager routing for Brewbase, simulate an on-call escalation using a webhook (simulating PagerDuty), and design a sustainable on-call rotation schedule for a team of 8 engineers in one time zone.

**Success criteria:**
- Alertmanager correctly routes critical and warning alerts to separate receivers
- On-call rotation schedule designed with correct shift lengths and engineer count
- Written escalation policy (3 levels) for Brewbase

## 9. Common mistakes and troubleshooting

| Mistake | Consequence | Fix |
|---|---|---|
| Single-engineer on-call rotation | No coverage during vacation/illness; rapid burnout | Minimum 4 engineers for a weekly rotation; consider embedded model |
| No secondary on-call | Primary misses a page at 3 AM; incident goes undetected | Always configure a secondary and ensure escalation policy is tested |
| Alertmanager `repeat_interval` too low | Same alert pages every 15 minutes; on-call unable to work | Set `repeat_interval` to 1h minimum for critical; 4h for warnings |

## 10. Best practices

1. **Target 2 or fewer significant events per 12-hour shift** — above this threshold, on-call engineers cannot do effective investigation.
2. **Never have fewer than 4 engineers in an on-call pool** — with 4+, each engineer has at least 3 weeks between on-call duties.
3. **Compensate on-call work** — financial compensation or time-off-in-lieu for out-of-hours pages is standard in India's tech companies.
4. **Review on-call health monthly** — page rates, response times, and engineer feedback should be reviewed in the monthly SRE chapter meeting.
5. **Test the escalation policy quarterly** — fire a test alert and verify each escalation level is paged correctly.

## 11. Knowledge check

1. The Google SRE recommendation for maximum pages per 12-hour on-call shift is:
   a) 0 — no pages should ever fire
   b) 2 — above this, the on-call engineer cannot respond effectively
   c) 5 — industry standard
   d) 10 — typical for high-traffic services

2. A follow-the-sun rotation is best for:
   a) Small teams with 2–3 engineers
   b) Teams in a single time zone that want to cover weekends
   c) Global teams with engineers in 3+ time zones that want 24/7 coverage without anyone taking night shifts
   d) Startups where the founder is always on-call

3. The on-call escalation policy is a safety net because:
   a) It automatically resolves incidents without human intervention
   b) If Level 2 is paged regularly, it indicates an underlying problem (overloaded L1, excessive page rate, or wrong thresholds) — the policy is not designed to be the primary coverage path
   c) It escalates all incidents to the VP Engineering after 10 minutes
   d) It prevents the same engineer from being paged twice

4. The on-call handoff should include:
   a) A full postmortem for every incident in the last week
   b) Active incidents, known risks, SLO status, and action items for the incoming engineer — a 15-minute transfer of context, not a full incident review
   c) Code review assignments for the incoming shift
   d) The on-call schedule for the next 6 months

**Answers:** 1-b, 2-c, 3-b, 4-b

## 12. Practical assignment

1. Design a weekly on-call rotation schedule for the Brewbase SRE team of 8 engineers. All engineers are in the IST time zone. Business hours are 09:00–18:00 IST Monday–Friday. Define: (a) on-call hours (business hours only vs. 24/7), (b) shift length, (c) rotation frequency per engineer, (d) vacation coverage policy.
2. Write an escalation policy for Brewbase with three levels. For each level, define: (a) the trigger (what causes the escalation), (b) the target (who is paged), (c) the response SLA, (d) the acknowledgement deadline before the next level fires.
3. Research how three Indian tech companies (of your choice) structure their SRE on-call rotations. What models do they use? How do they compensate on-call engineers? What tools do they use for alert routing?

## 13. Lesson summary

Sustainable on-call requires a minimum of 4 engineers in the rotation, no more than 2 significant events per 12-hour shift, and compensation for out-of-hours work. Choose the rotation model based on team size and time zone distribution: weekly rotation for small single-timezone teams, follow-the-sun for global teams. Design escalation policies with 3 levels, test them quarterly, and treat the escalation policy as a safety net — not the primary path. Measure on-call health monthly: page rates, response times, and engineer feedback are leading indicators of burnout. A healthy on-call rotation is an engineering deliverable, not an afterthought.

## 14. Further learning

- [Google SRE book Ch. 11: Being On-Call](https://sre.google/sre-book/being-on-call/) — the definitive reference
- [PagerDuty on-call best practices](https://www.pagerduty.com/resources/learn/on-call-management/) — vendor-neutral guidance
- [The on-call compensation question](https://sre.google/workbook/on-call/) — SRE workbook on compensation models
