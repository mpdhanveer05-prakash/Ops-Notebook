---
id: C22-L16
title: "Capacity planning and forecasting"
course: C22
module: C22-M6
lesson_number: 16
status: draft
validated_on: null
level: advanced
type: hands-on
estimated_minutes: 140
---

## 1. Lesson introduction

Capacity planning is the practice of ensuring that enough resources exist to meet future demand, with enough lead time to provision them before they are needed. Under-provisioning causes incidents; over-provisioning wastes money. This lesson teaches the SRE approach to capacity planning: demand forecasting from historical data, resource headroom calculation, and lead time management, applied to Brewbase's orders-api and PostgreSQL database.

## 2. Prerequisites

- C22-L15: Load testing with k6
- C22-L14: Performance engineering with USE, RED and queueing

## 3. Learning objectives

By the end of this lesson you will be able to:

1. Extract demand signals from historical Prometheus metrics
2. Build a linear and seasonal demand forecast
3. Calculate resource headroom requirements based on SLO targets
4. Produce a capacity plan with lead times for a Brewbase service

## 4. Conceptual explanation

### Capacity planning inputs

| Input | Source | Description |
|---|---|---|
| **Current demand** | Prometheus: `rate(requests_total[1h])` | Current request rate; baseline |
| **Historical trend** | Prometheus long-retention (or Thanos/Cortex) | Growth rate over weeks/months |
| **Seasonality** | Historical data: day-of-week, time-of-day patterns | Brewbase peaks Friday evenings |
| **Planned growth** | Product roadmap | Loyalty programme launch: expected +40% orders |
| **Breaking point** | Load test results | At 120 rps, P99 exceeds 500ms |
| **Lead time** | Infrastructure provisioning SLA | Cloud: 5 minutes. DB migration: 2 weeks. |

### Demand forecasting

**Simple linear forecast:**
```python
# growth_rate = (current - baseline) / (period_days × baseline)
# future_demand = current × (1 + growth_rate × forecast_days)

baseline_rps = 50   # 3 months ago
current_rps = 65    # today
period_days = 90

growth_rate_per_day = (current_rps - baseline_rps) / (period_days * baseline_rps)
# growth_rate_per_day = 0.0033 (0.33% per day, ~10% per month)

# Forecast 90 days:
forecast_90d = current_rps * (1 + growth_rate_per_day * 90)
# forecast_90d = 65 * 1.3 ≈ 84.5 rps
```

**Safety factor (N+2 rule):**
- Always maintain enough capacity for N+2 additional capacity units
- If the service needs 5 pods at peak, run 7 (2 extra for failures and rolling deployments)
- For databases: maintain 50% headroom (50% utilisation at peak)

**Example capacity plan:**
```
Current peak: 65 rps
3-month forecast: 85 rps
Breaking point (load test): 120 rps
Current capacity ceiling: 120 rps

Headroom today: (120 - 65) / 65 = 85% (plenty)
Headroom in 3 months: (120 - 85) / 85 = 41% (acceptable)

Trigger: when forecast reaches 80 rps (67% of breaking point), start provisioning
  → estimated trigger date: in 70 days at current growth rate
  → provisioning lead time for doubling DB pool: 1 week
  → action required: in 63 days (70 - 7)
```

### Resource headroom calculation

| Resource | Current utilisation | Target max utilisation | Headroom |
|---|---|---|---|
| CPU (orders-api pods) | 45% | 70% | 25% |
| Memory (orders-api pods) | 60% | 80% | 20% |
| DB connections | 8/10 | 70% | Need to increase pool size now |
| Disk (PostgreSQL) | 40 GB / 100 GB | 70% | 30 GB headroom (~18 months at current growth) |

**HPA trigger calculation:**
```
Target CPU utilisation for HPA: 60%
Current replicas: 5
Current CPU average: 45%
To scale up HPA needs: 45% / 60% = 0.75 → no scale-up needed

If CPU hits 60%: HPA scales to ceil(5 × (60/60)) = 5 pods (no change)
If CPU hits 80%: HPA scales to ceil(5 × (80/60)) = 7 pods
If CPU hits 100%: HPA scales to ceil(5 × (100/60)) = 9 pods
```

### Lead time management

| Provisioning action | Lead time | Reversibility |
|---|---|---|
| Scale out Kubernetes pods (HPA) | Seconds (automated) | Instant |
| Add read replicas (PostgreSQL) | 30 minutes (cloud) | Hours to remove |
| Increase pod resource limits | Minutes (rolling restart) | Instant |
| Increase node pool size | 5–15 minutes (cloud) | Hours to scale down |
| Database schema migration | Days to weeks (planning, testing) | Usually irreversible |
| Cross-region expansion | Weeks to months | Long-term commitment |

The capacity plan must account for the longest lead time items. If a schema migration is needed to support 2× load, planning must start weeks in advance.

### The capacity planning cycle

```
1. Monthly: review actual vs. forecast; update growth rates
2. Quarterly: produce 6-month capacity forecast; identify lead-time actions
3. Pre-launch: specific capacity review for planned traffic events (product launches, holiday peaks)
4. Post-incident: if the incident had a capacity cause, review the headroom calculation
```

## 5. Architecture and working principles

```mermaid
graph TD
    HIST["Historical metrics\nPrometheus (90-day)"]
    TREND["Growth rate calculation\n(linear / seasonal)"]
    FORECAST["6-month demand forecast\n(requests/second)"]
    BREAKPOINT["Breaking point\n(load test result)"]
    HEADROOM["Headroom calculation\n(forecast vs. breaking point)"]
    TRIGGER["Trigger date\n(when to start provisioning)"]
    LEAD["Lead time for each\nprovisioning action"]
    ACTION["Capacity action\n(HPA, pool size, nodes)"]

    HIST --> TREND --> FORECAST
    BREAKPOINT --> HEADROOM
    FORECAST --> HEADROOM --> TRIGGER
    LEAD --> ACTION
    TRIGGER --> ACTION

    style HEADROOM fill:#1565c0,color:#fff
    style ACTION fill:#34a853,color:#fff
```

## 6. Real-world engineering examples

**The Diwali capacity plan:** An Indian e-commerce platform planned for the Diwali sale. Historical data showed a 10× traffic spike the previous year. Load tests confirmed the system broke at 3× normal. Capacity actions taken 3 weeks before Diwali: doubled read replicas, increased pod limits, pre-warmed the CDN cache. During the sale: peak was 8×; system held at 99.95% availability. Without the capacity plan: estimated 4-hour outage at peak.

**The growth rate that changed:** A startup's orders grew at 10% per month for 6 months. The capacity plan was based on this rate. Month 7: a viral social media moment caused 300% growth. The plan had not accounted for discontinuous growth. Mitigation: horizontal scaling (HPA) absorbed the spike for the application; the database could not scale fast enough (no read replicas). Post-incident: capacity plan revised to include a "sudden demand scenario" with pre-provisioned standby resources.

**The database migration that wasn't planned:** Brewbase needed to add a full-text search index to support a new feature. The migration on 100GB of data took 6 hours with table lock. During the migration, order placement was degraded. Post-incident: database migrations are now part of the capacity plan, with a lead time of 2 weeks for migrations > 10GB.

## 7. Technical demonstration

```python
# brewbase_capacity_plan.py

import numpy as np
from datetime import datetime, timedelta

def linear_forecast(current_rps, growth_rate_per_day, forecast_days):
    """Forecast demand over forecast_days at a constant growth rate."""
    return current_rps * (1 + growth_rate_per_day * forecast_days)

def calculate_headroom(current_demand, breaking_point):
    """Percentage headroom between current demand and breaking point."""
    return (breaking_point - current_demand) / current_demand * 100

def trigger_date(current_demand, breaking_point, growth_rate_per_day,
                 safety_fraction=0.8, lead_time_days=7):
    """
    When to start provisioning: when forecast reaches safety_fraction × breaking_point,
    minus the lead time.
    """
    target_demand = breaking_point * safety_fraction
    if target_demand <= current_demand:
        days_to_trigger = 0  # already at target; act now
    else:
        days_to_trigger = (target_demand - current_demand) / \
                          (current_demand * growth_rate_per_day)
    action_date = datetime.today() + timedelta(days=max(0, days_to_trigger - lead_time_days))
    return action_date, max(0, days_to_trigger)

def capacity_report(service, current_rps, baseline_rps, baseline_days_ago,
                    breaking_point_rps, lead_time_days=7):
    growth_rate = (current_rps - baseline_rps) / (baseline_days_ago * baseline_rps)

    print(f"\n{'='*55}")
    print(f"Capacity plan: {service}")
    print(f"{'='*55}")
    print(f"Current demand:    {current_rps} rps")
    print(f"Growth rate:       {growth_rate*100:.2f}%/day ({growth_rate*30*100:.1f}%/month)")
    print(f"Breaking point:    {breaking_point_rps} rps")
    print(f"Current headroom:  {calculate_headroom(current_rps, breaking_point_rps):.0f}%")

    for days in [30, 60, 90]:
        forecast = linear_forecast(current_rps, growth_rate, days)
        headroom = calculate_headroom(forecast, breaking_point_rps)
        print(f"Forecast {days}d:  {forecast:.0f} rps  (headroom: {headroom:.0f}%)")

    action_date, days_to_trigger = trigger_date(
        current_rps, breaking_point_rps, growth_rate,
        safety_fraction=0.8, lead_time_days=lead_time_days
    )
    print(f"\nTrigger (80% of breaking point): {days_to_trigger:.0f} days from now")
    print(f"Action required by: {action_date.strftime('%Y-%m-%d')}")
    print(f"(Lead time: {lead_time_days} days)")

if __name__ == '__main__':
    capacity_report(
        service="brewbase-orders-api",
        current_rps=65,
        baseline_rps=50,
        baseline_days_ago=90,
        breaking_point_rps=120,
        lead_time_days=7
    )
```

## 8. Hands-on lab

See [labs/LAB16_capacity_planning/README.md](../labs/LAB16_capacity_planning/README.md).

**Goal:** Using 90 days of Prometheus data for Brewbase (or the simulated dataset provided), calculate the demand growth rate, produce a 6-month forecast, calculate the headroom against the load-test breaking point, and identify the trigger date for each capacity action.

**Success criteria:**
- Growth rate calculated from historical data
- 6-month forecast produced with safety factor applied
- Trigger date and required action identified for the DB connection pool
- Capacity plan document with: current state, 90-day forecast, breaking point, trigger, action, lead time

## 9. Common mistakes and troubleshooting

| Mistake | Consequence | Fix |
|---|---|---|
| Using average demand, not peak demand | Plan does not cover peak traffic (Brewbase Friday evenings) | Forecast peak demand (95th percentile over time), not average |
| No safety factor | Breaking point hit without warning | Always add 20–50% headroom buffer; breaking points can shift with software changes |
| Ignoring seasonal events | Planned capacity is correct for average growth but fails during Diwali / New Year | Include a "planned event" row in the capacity plan |

## 10. Best practices

1. **Forecast peak demand, not average** — capacity must cover P95 demand, not the mean.
2. **Update the plan monthly** — growth rates change; a 3-month-old plan may be dangerously stale.
3. **Include both short-lead and long-lead items** — HPA takes seconds; a database migration takes weeks; both belong in the capacity plan.
4. **Use the load test breaking point, not an estimated breaking point** — load test results are factual; estimates are frequently wrong.
5. **Plan for discontinuous demand** — product launches, viral moments, and seasonal peaks can cause non-linear demand; include a "sudden demand" scenario.

## 11. Knowledge check

1. The correct demand signal to use for capacity planning is:
   a) The average request rate over the last 30 days
   b) The peak request rate (P95) over the last 30 days — capacity must cover peak, not average
   c) The minimum request rate over the last 30 days
   d) The breaking point from the load test

2. The "trigger date" in a capacity plan is:
   a) The date the service was last deployed
   b) The date by which provisioning must begin — based on when the forecast demand reaches a safety fraction of the breaking point, minus the provisioning lead time
   c) The date the load test was run
   d) The next planned maintenance window

3. A service's breaking point is 150 rps. The safety fraction is 80%. The trigger demand is:
   a) 150 rps
   b) 120 rps (80% × 150)
   c) 180 rps (150 + 20% buffer)
   d) 75 rps (50% of breaking point)

4. Why is Kubernetes HPA insufficient as a sole capacity management strategy?
   a) HPA is too slow; it takes more than 10 minutes to scale up
   b) HPA only scales pods; the underlying node capacity, database connection pool, and long-lead provisioning items (schema migrations, cross-region expansion) require separate planning with their own lead times
   c) HPA is not supported on kind clusters
   d) HPA only scales down, not up

**Answers:** 1-b, 2-b, 3-b, 4-b

## 12. Practical assignment

1. Using the `brewbase_capacity_plan.py` script, run a capacity report for two services: (a) orders-api (current: 65 rps, baseline 90 days ago: 50 rps, breaking point: 120 rps), (b) inventory-api (current: 80 rps, baseline 90 days ago: 50 rps, breaking point: 90 rps). Which service needs immediate attention? What capacity action should be taken?
2. Brewbase is planning a "happy hour" promotion (Fridays 18:00–19:00 IST) expected to generate 3× normal traffic. Normal peak is 65 rps. The breaking point is 120 rps. Design the capacity plan for the promotion: (a) is the current capacity sufficient? (b) if not, what provisioning is needed? (c) can it be automated with HPA, or does it require manual pre-provisioning?
3. Research how Netflix and Amazon conduct capacity planning. What is "chaos engineering" as it relates to capacity planning? How do game days (pre-planned failure exercises) help validate capacity plans?

## 13. Lesson summary

Capacity planning prevents the two failure modes of under-provisioning (incidents) and over-provisioning (cost waste). The plan starts with a demand forecast from historical data, multiplied by a growth rate, with a safety headroom buffer. The breaking point comes from load testing. The trigger date is when the forecast reaches 80% of the breaking point, minus the lead time. Lead times range from seconds (HPA) to weeks (DB migrations). Capacity plans must be updated monthly, must use peak demand (not average), and must include planned event scenarios. The goal: always have enough capacity to maintain the SLO at 1.5× expected peak demand.

## 14. Further learning

- [Google SRE book Ch. 18: Software Engineering in SRE](https://sre.google/sre-book/software-engineering-in-sre/) — capacity planning tools
- [Brewbase capacity planning worksheet](https://sre.google/workbook/capacity-planning/) — SRE workbook guidance
- [Netflix capacity engineering](https://netflixtechblog.com/) — Netflix tech blog on capacity
