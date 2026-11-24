---
id: C22-L06
title: "Symptom-based alerting and burn-rate alerts"
course: C22
module: C22-M3
lesson_number: 6
status: draft
validated_on: null
level: advanced
type: hands-on
estimated_minutes: 160
---

## 1. Lesson introduction

Cause-based alerting fires when a threshold is crossed — CPU > 80%, memory > 90%, queue depth > 1000. These alerts are noisy, often fire when nothing is wrong for the user, and miss problems that come from unexpected causes. Symptom-based alerting fires when users are actually experiencing a problem. Burn-rate alerts take this further: they fire when the error budget is being consumed faster than the SLO allows, regardless of which internal metric is causing it. This lesson teaches the mathematics of burn rates, multi-window burn-rate alerting strategy, and how to implement them in Prometheus for Brewbase.

## 2. Prerequisites

- C22-L05: Error-budget policies and SLOs as a product decision
- C25-L06: Alertmanager routing (recommended)

## 3. Learning objectives

By the end of this lesson you will be able to:

1. Explain why symptom-based alerts are more actionable than cause-based alerts
2. Calculate burn rate from an SLO target and a measurement window
3. Design a multi-window burn-rate alert strategy (fast and slow detection)
4. Write and deploy PrometheusRule burn-rate alerts for Brewbase
5. Diagnose a broken burn-rate alert in a lab environment

## 4. Conceptual explanation

### Symptom-based vs cause-based alerting

| Alerting approach | What it detects | Actionability | Noise level |
|---|---|---|---|
| **Cause-based** (CPU, memory, queue) | Resource thresholds | Low — metric may be high without user impact | High |
| **Symptom-based** (error rate, latency) | User experience | High — users are experiencing the problem now | Medium |
| **Burn-rate** (SLO budget consumption rate) | Budget is being spent faster than allowed | Very high — if not fixed, the SLO will breach | Low |

The goal: pages wake up an engineer only when the user is experiencing a problem AND the engineer can do something about it.

### Burn rate mathematics

Burn rate is the speed at which error budget is being consumed, relative to the speed at which it must be consumed to exactly exhaust the budget by the end of the window.

```
burn_rate = error_rate / (1 − SLO_target)

For a 99.9% SLO:
  allowed_error_rate = 1 − 0.999 = 0.001 (0.1% errors allowed)

  If current error rate = 0.001 (0.1% errors):
    burn_rate = 0.001 / 0.001 = 1×  → consuming budget at exactly the allowed rate

  If current error rate = 0.01 (1% errors):
    burn_rate = 0.01 / 0.001 = 10×  → consuming budget 10× too fast

At 10× burn rate over a 30-day window:
  time_to_exhaustion = 30 days / 10 = 3 days
```

**Time-to-exhaustion formula:**
```
time_to_exhaustion = window_days / burn_rate

At 1× burn rate: budget exhausted exactly at the end of the window (normal)
At 10× burn rate: budget exhausted in 3 days
At 36× burn rate: budget exhausted in 20 hours
```

### Multi-window burn-rate alerting

The challenge with single-window burn-rate alerts:
- **Short window (5m):** detects problems fast but generates noise from brief spikes
- **Long window (1h):** smooth signal but slow detection; a 30-minute outage may not fire

The solution: multi-window burn-rate alerts. Each alert has:
- A **long window** (the evidence window): confirms the error rate is elevated
- A **short window** (the recent window): confirms the problem is still happening (not historical)

**Google's recommended multi-window burn-rate thresholds (99.9% SLO, 30-day window):**

| Severity | Long window | Short window | Burn rate | Error budget consumed if fires for full window |
|---|---|---|---|---|
| Page (critical) | 1h | 5m | 14.4× | 2% in 1h |
| Page (critical) | 6h | 30m | 6× | 5% in 6h |
| Ticket (warning) | 1d (24h) | 2h | 3× | 10% in 24h |
| Ticket (warning) | 3d (72h) | 6h | 1× | 10% in 3d |

The page-level alerts catch fast-burning incidents (a full service outage consuming 2% of budget in an hour). The ticket-level alerts catch slow burns (a minor issue consuming 10% of budget over 3 days).

**Burn rate thresholds generalised:**
```
burn_rate_threshold = consumption_target / (window_hours / window_total_hours)

For "2% consumption in 1h" with a 30-day window:
  window_total_hours = 30 × 24 = 720h
  burn_rate = 0.02 × 720 / 1 = 14.4×
```

### PrometheusRule implementation

```yaml
# brewbase-burn-rate-alerts.yaml
apiVersion: monitoring.coreos.com/v1
kind: PrometheusRule
metadata:
  name: brewbase-burn-rate-alerts
  namespace: monitoring
spec:
  groups:
    - name: brewbase.orders.burnrate
      rules:
        # --- Fast burn: page (1h + 5m windows at 14.4×) ---
        - alert: BrewbaseFastBurn
          expr: |
            (
              slo:sli_error:ratio_rate1h{sloth_service="brewbase-orders-api"} > (14.4 * 0.001)
            AND
              slo:sli_error:ratio_rate5m{sloth_service="brewbase-orders-api"} > (14.4 * 0.001)
            )
          for: 2m
          labels:
            severity: critical
            team: brewbase-sre
          annotations:
            summary: "Brewbase orders-api burning error budget at >14.4× rate"
            description: >
              The 1h and 5m error rates both exceed 14.4× the allowed rate.
              At this rate, the 30-day error budget will be exhausted in
              {{ printf "%.1f" (div 720.0 14.4) }} hours.

        # --- Medium burn: page (6h + 30m windows at 6×) ---
        - alert: BrewbaseMediumBurn
          expr: |
            (
              slo:sli_error:ratio_rate6h{sloth_service="brewbase-orders-api"} > (6 * 0.001)
            AND
              slo:sli_error:ratio_rate30m{sloth_service="brewbase-orders-api"} > (6 * 0.001)
            )
          for: 15m
          labels:
            severity: critical
            team: brewbase-sre

        # --- Slow burn: ticket (24h + 2h windows at 3×) ---
        - alert: BrewbaseSlowBurn
          expr: |
            (
              slo:sli_error:ratio_rate1d{sloth_service="brewbase-orders-api"} > (3 * 0.001)
            AND
              slo:sli_error:ratio_rate2h{sloth_service="brewbase-orders-api"} > (3 * 0.001)
            )
          for: 1h
          labels:
            severity: warning
            team: brewbase-sre
```

## 5. Architecture and working principles

```mermaid
graph TD
    PROM["Prometheus\nevaluates recording rules every 15s"]
    RULES["slo:sli_error:ratio_rate5m\nslo:sli_error:ratio_rate1h\netc. (Sloth-generated)"]
    ALERT["Alertmanager\nroutes by severity label"]
    PAGE["PagerDuty\ncritical → page"]
    TICKET["Jira / GitHub Issues\nwarning → ticket"]
    DASH["Grafana\nerror budget burn panel"]

    PROM --> RULES --> ALERT
    ALERT --> PAGE
    ALERT --> TICKET
    RULES --> DASH

    style PAGE fill:#c62828,color:#fff
    style TICKET fill:#f57f17,color:#fff
```

## 6. Real-world engineering examples

**The CPU alert that missed the outage:** A monitoring team had 47 active alerts. During a Brewbase-equivalent incident, none of them fired. The database connection pool was exhausted; CPU was at 15% because the app was stuck waiting on connections, not computing. After the incident: all cause-based alerts audited. 32 were removed or reclassified as informational. 3 symptom-based burn-rate alerts replaced them. Alert noise dropped 90%.

**The 1-hour burn-rate that caught the slow leak:** Brewbase's inventory-api had a memory leak. Over 72 hours, the pod would slowly consume more memory, response times would degrade, and latency SLI would drift below target. No single minute triggered the fast-burn alert. The 72-hour slow-burn alert (1× burn rate) fired at hour 48, leaving a full day to investigate and fix before the budget was exhausted.

**The alert that fired for a reason it couldn't explain:** A team's burn-rate alert fired with error rate = 0.3% against a 0.1% budget. Investigation: the alert was counting all HTTP status codes including 400-series client errors (bad requests). The actual server-side error rate was 0.05% — well within budget. The 400 responses were from a misconfigured load balancer health check that was sending malformed requests. Fix: exclude 4xx from the error events in the SLI.

## 7. Technical demonstration

```promql
# --- Burn rate queries for Brewbase ---

# Current burn rate (using Sloth-generated recording rules)
# 1h burn rate relative to 1× (the allowed rate)
slo:sli_error:ratio_rate1h{sloth_service="brewbase-orders-api"} / 0.001

# If > 14.4, the fast-burn alert would fire

# Error budget remaining (Sloth recording rule)
slo:error_budget:ratio{sloth_service="brewbase-orders-api"}
# 1.0 = full budget; 0.0 = budget exhausted; negative = in deficit

# How many hours until budget exhaustion at the current 1h burn rate?
# (window_hours / current_burn_rate)
(
  720 * (slo:error_budget:ratio{sloth_service="brewbase-orders-api"})
)
/
(
  slo:sli_error:ratio_rate1h{sloth_service="brewbase-orders-api"} / 0.001
)

# Manual burn rate check without Sloth recording rules
# (useful for debugging)
(
  sum(rate(http_requests_total{
    job="orders-api",
    handler=~"/api/orders.*",
    code=~"(5..|4..)"
  }[1h]))
  /
  sum(rate(http_requests_total{
    job="orders-api",
    handler=~"/api/orders.*"
  }[1h]))
)
/ 0.001  # divide by allowed error rate for 99.9% SLO
```

```bash
# Lab: inject a fault and observe burn rate
kubectl set env deployment/orders-api FAIL_DB_POOL_SIZE=true -n brewbase-production

# Check burn rate in Prometheus (after ~5 minutes)
# In Prometheus UI, run:
# slo:sli_error:ratio_rate5m{sloth_service="brewbase-orders-api"} / 0.001
# Expected: very high value (100%+ error rate → 1000× burn rate)

# Check if fast-burn alert is firing
kubectl -n monitoring port-forward svc/alertmanager-main 9093
# Open: http://localhost:9093
# Should see: BrewbaseFastBurn (critical)

# Remove fault
kubectl set env deployment/orders-api FAIL_DB_POOL_SIZE=- -n brewbase-production
```

## 8. Hands-on lab

See [labs/LAB06_burn_rate_alerts/README.md](../labs/LAB06_burn_rate_alerts/README.md).

**Goal:** Deploy burn-rate alerts for Brewbase, inject faults at different severities, verify the correct alert fires, and repair a broken burn-rate configuration (incorrect burn-rate threshold, missing recording rule).

**Success criteria:**
- Fast-burn alert fires within 5 minutes of FAIL_DB_POOL_SIZE injection
- Medium-burn alert fires within 20 minutes of a 10% error rate injection
- Broken alert identified and repaired with evidence (before/after screenshots)

## 9. Common mistakes and troubleshooting

| Mistake | Symptom | Fix |
|---|---|---|
| Alert uses raw metric, not recording rule | Alert fires inconsistently; Prometheus recalculates each scrape | Use `slo:sli_error:ratio_rate*` recording rules; never query raw counters in alert expressions |
| Short window only (no long window) | Alert fires for a 30-second spike; on-call woken unnecessarily | Always pair a short window (recent signal) with a long window (evidence) |
| Burn rate threshold calculated for wrong window | Alert fires too late or too early | Recalculate: `threshold = desired_consumption_pct × window_hours / alert_window_hours` |

## 10. Best practices

1. **Alert on symptoms, not causes** — if the alert can fire when users are not impacted, it is a cause-based alert and should be reclassified as informational.
2. **Use multi-window burn-rate alerting** — the short window avoids historical noise; the long window provides evidence.
3. **Calculate burn-rate thresholds from SLO mathematics** — do not guess; a 14.4× threshold for a 99.9% SLO is derived, not arbitrary.
4. **Test alert firing** — inject faults in a lab environment and verify the alert fires before relying on it in production.
5. **Keep the pager sacred** — every page should wake an engineer only when user action is needed. Noisy pagers cause alert fatigue and missed real incidents.

## 11. Knowledge check

1. At a burn rate of 36× for a 99.9% SLO with a 30-day window, the error budget will be exhausted in approximately:
   a) 36 days
   b) 20 hours
   c) 3 days
   d) 1 hour

2. The purpose of using both a long window (1h) and a short window (5m) in a burn-rate alert is:
   a) The long window detects the problem; the short window confirms it is still happening and not just a historical artefact
   b) The short window detects the problem faster; the long window smooths the signal
   c) Both windows must fire simultaneously to prevent duplicate alerts
   d) Long and short windows alert different on-call rotations

3. A burn rate of 1× means:
   a) The error budget will be exhausted in 1 hour
   b) The service is consuming error budget at exactly the rate allowed by the SLO; at this rate, the budget will be exhausted precisely at the end of the measurement window
   c) There are zero errors occurring
   d) The alert has fired once this month

4. Why is an alert on "CPU > 80%" a cause-based alert, and why is this a problem?
   a) CPU metrics are not available in Prometheus
   b) CPU > 80% can occur without any user-visible impact (batch job, GC, etc.) and user-facing problems can occur without high CPU (connection pool exhaustion, network issue) — it is both noisy and misses real failures
   c) CPU alerts require kernel-level instrumentation that is not available in Kubernetes
   d) CPU alerts are only valid in cloud environments, not on-premises

**Answers:** 1-b (30 days × 24 hours / 36 = 20 hours), 2-a, 3-b, 4-b

## 12. Practical assignment

1. Calculate the four burn-rate thresholds for a service with a 99.5% SLO (not 99.9%) and a 30-day window, following Google's pattern (2% in 1h, 5% in 6h, 10% in 24h, 10% in 72h). Show your work for each threshold.
2. Write a PrometheusRule YAML for the 99.5% SLO from assignment 1 with two alert levels (critical and warning). Include both the long-window and short-window conditions. The critical alert should fire when 2% of the monthly budget burns in 1 hour.
3. Research the concept of "alert fatigue." Find one real-world case study or postmortem where alert fatigue contributed to a missed incident or delayed response. Identify: (a) how many alerts were active, (b) what percentage were actionable, (c) what changes were made after the incident to reduce noise.

## 13. Lesson summary

Burn-rate alerting fires when the error budget is being consumed faster than allowed, regardless of which metric is causing it — it is the ultimate symptom-based alert. Burn rate measures how fast the budget is depleted relative to the allowed rate; at 10× burn rate over 30 days, the budget is exhausted in 3 days. Multi-window alerts pair a long evidence window with a short recent-signal window to catch both fast burns (page) and slow burns (ticket) while suppressing transient noise. The 14.4×/6×/3×/1× thresholds are derived from the target consumption percentage and window size. Implement using Sloth-generated recording rules to avoid hand-written PromQL in alert expressions.

## 14. Further learning

- [Google SRE workbook: Alerting on SLOs](https://sre.google/workbook/alerting-on-slos/) — the definitive reference for burn-rate alerting
- [Sloth alerting output](https://sloth.dev/) — generated multi-window alert rules
- [My Philosophy on Alerting (Rob Ewaschuk)](https://docs.google.com/document/d/199PqyG3UsyXlwieHaqbGiWVa8eMWi8zzAn0YfcApr8Q) — the foundational alert philosophy paper
