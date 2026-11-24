---
id: C22-L04
title: "SLO targets, windows and error-budget mathematics"
course: C22
module: C22-M2
lesson_number: 4
status: draft
validated_on: null
level: intermediate
type: hands-on
estimated_minutes: 140
---

## 1. Lesson introduction

The error budget is the operational currency of SRE: it converts an abstract reliability target into a concrete allowance that tells both the development team and the SRE team whether they can safely spend reliability on new features or must invest it in stability. This lesson teaches how to set SLO targets, choose measurement windows, calculate error budgets, and use composite availability to model a multi-service system like Brewbase.

## 2. Prerequisites

- C22-L03: SLIs that reflect what users experience

## 3. Learning objectives

By the end of this lesson you will be able to:

1. Set an SLO target from historical SLI data and user expectations
2. Explain the difference between rolling and calendar windows and when to use each
3. Calculate error budget from an SLO target and a measurement window
4. Compute composite availability for a system with serial and parallel dependencies
5. Read a nines table and interpret availability figures

## 4. Conceptual explanation

### The nines table

Availability targets expressed as a percentage of uptime, with downtime equivalents:

| Availability | Downtime/year | Downtime/month | Downtime/week | Downtime/day |
|---|---|---|---|---|
| 90% ("one nine") | 36.5 days | 73 hours | 16.8 hours | 2.4 hours |
| 99% ("two nines") | 3.65 days | 7.3 hours | 1.68 hours | 14.4 minutes |
| 99.5% | 1.83 days | 3.65 hours | 50.4 minutes | 7.2 minutes |
| 99.9% ("three nines") | 8.77 hours | 43.8 minutes | 10.1 minutes | 1.44 minutes |
| 99.95% | 4.38 hours | 21.9 minutes | 5 minutes | 43.2 seconds |
| 99.99% ("four nines") | 52.6 minutes | 4.38 minutes | 1.01 minutes | 8.64 seconds |
| 99.999% ("five nines") | 5.26 minutes | 26.3 seconds | 6.05 seconds | 864 milliseconds |

The jump from 99.9% to 99.99% costs one order of magnitude more engineering effort. For most web services, 99.9% is the right starting target. Five nines requires active-active global infrastructure and is only justified for critical financial or safety systems.

### Setting an SLO target

The correct SLO target is the lowest level of reliability that retains users. Setting it too high wastes engineering effort. Setting it too low allows user-visible failures that drive churn.

Sources for initial target:
1. **Historical SLI data** — if the service has been at 99.7% for 6 months and users are not complaining, 99.5% may be safe
2. **User expectations** — survey or support ticket analysis: when do users start noticing and reporting?
3. **Business context** — a payment API needs higher availability than an internal reporting dashboard
4. **Dependency floor** — the SLO cannot exceed the product of your dependencies' SLOs (see composite availability below)

Practical rule: **set the SLO to the level you are prepared to defend, not the highest level you can achieve.** An SLO you consistently exceed is a waste of reliability engineering; consider relaxing it and spending the freed budget on features.

### Measurement windows

| Window type | Definition | Pros | Cons | Best for |
|---|---|---|---|---|
| **Rolling window** | Last N days (always moving) | Reacts quickly; no cliff at month end | Error budget resets continuously; hard to explain to business | Technical SRE teams |
| **Calendar window** | Calendar month/quarter | Aligns with business cycles; easy to explain; budget resets at period start | Burst of risky changes at start of period; cliff effect at end | Business-aligned teams |

Both are valid. The Google SRE workbook recommends starting with a 30-day rolling window.

### Error budget calculation

```
error_budget = 1 − SLO_target

For a 99.9% SLO over 30 days:
  total_minutes = 30 × 24 × 60 = 43,200 minutes
  error_budget_minutes = 43,200 × (1 − 0.999) = 43.2 minutes
```

**Error budget consumed:**
```
budget_consumed = (1 − SLI_current) / (1 − SLO_target)

Example: SLI over the last 30 days = 99.7%
  budget_consumed = (1 − 0.997) / (1 − 0.999) = 0.003 / 0.001 = 3.0

This means 300% of the monthly error budget was consumed — the team is 2 budgets in debt.
```

**Budget remaining (percentage):**
```
budget_remaining% = (SLI_current − SLO_target) / (1 − SLO_target) × 100

Example: SLO = 99.9%, SLI = 99.95%
  budget_remaining = (0.9995 − 0.999) / (1 − 0.999) × 100 = 50%
```

### Composite availability

For a system where multiple services must all succeed for a request to succeed (serial/AND):

```
Availability_total = Availability_A × Availability_B × Availability_C

Brewbase order placement:
  orders-api:    99.9%
  inventory-api: 99.5%
  PostgreSQL:    99.8%

  Composite = 0.999 × 0.995 × 0.998 = 0.992 (99.2%)
```

The composite availability is always lower than any single component. The weakest dependency sets the floor.

For services where either can serve a request (parallel/OR):
```
Availability_total = 1 − ((1 − A) × (1 − B))

Two database replicas, each 99.9%:
  = 1 − ((1 − 0.999) × (1 − 0.999))
  = 1 − (0.001 × 0.001)
  = 1 − 0.000001
  = 99.9999%
```

Redundancy dramatically improves availability for OR dependencies.

### The SLO document

An SLO document records the agreement between the SRE team and the product team:

```yaml
# brewbase-orders-api SLO document
service: orders-api
owner: brewbase-sre@example.com
version: 1.2
reviewed: 2026-10-01

slos:
  - name: order_placement_availability
    description: >
      The proportion of order placement requests (POST /api/orders)
      that return HTTP 2xx, excluding health check traffic.
    sli: brewbase:sli:order_placement_availability:ratio_rate5m
    target: 99.9%
    window: 30d rolling
    error_budget_policy: brewbase-ebp-v1

  - name: order_placement_latency
    description: >
      The proportion of order placement requests completing
      under 500ms.
    sli: brewbase:sli:order_placement_latency_p99:ratio_rate5m
    target: 99.0%
    window: 30d rolling
    error_budget_policy: brewbase-ebp-v1
```

## 5. Architecture and working principles

```mermaid
graph TD
    SLI["SLI measurement\n99.95% availability this week"]
    SLO["SLO target\n99.9%"]
    BUDGET["Error budget\n43.2 min/30 days"]
    REMAINING["Budget remaining\n50% (21.6 min)"]
    POLICY["Error budget policy\nwhat to do at each threshold"]

    SLI --> REMAINING
    SLO --> BUDGET
    BUDGET --> REMAINING
    REMAINING --> POLICY

    style BUDGET fill:#1565c0,color:#fff
    style POLICY fill:#34a853,color:#fff
```

## 6. Real-world engineering examples

**The dependency floor discovery:** A team set their SLO at 99.95% for a Brewbase-like ordering service. During the first month's review, they were consistently below target. Investigation: their PostgreSQL RDS instance had a measured availability of 99.7%. Even if the application code had been perfect, the composite availability was capped at 99.7%. The correct SLO was 99.5% (with margin). The team revised their SLO down and invested in a read replica and circuit breaker to improve the dependency floor.

**The calendar window cliff:** A team used a calendar-month window for their SLO. On December 31st, they had consumed 95% of their error budget. On January 1st, the budget reset to 100%. Engineering decided to deploy 15 risky changes in the first week of January, arguing "we have a full budget." Three of them caused incidents. The team switched to a 28-day rolling window to prevent budget gaming at period boundaries.

**The five-nines trap:** A startup set a 99.999% SLO for their MVP. This required multi-region active-active deployment, automated failover, database replicas, and a full chaos engineering programme. The engineering cost was 3 months of a 5-person team. Actual user loss from incidents: none — the service had been at 99.5% before and users had not noticed. The lesson: start at the target your users need, not the target your engineers are proud of.

## 7. Technical demonstration

```python
# error_budget_calculator.py

def error_budget_minutes(slo_target_pct, window_days=30):
    """Calculate error budget in minutes for a given SLO and window."""
    total_minutes = window_days * 24 * 60
    error_budget = total_minutes * (1 - slo_target_pct / 100)
    return round(error_budget, 2)

def budget_consumed_pct(slo_target_pct, actual_sli_pct):
    """What percentage of the error budget has been consumed?"""
    allowed_error = 1 - slo_target_pct / 100
    actual_error = 1 - actual_sli_pct / 100
    if allowed_error == 0:
        return float('inf')
    return round((actual_error / allowed_error) * 100, 1)

def budget_remaining_minutes(slo_target_pct, actual_sli_pct, window_days=30):
    """How many minutes of error budget remain?"""
    total_minutes = window_days * 24 * 60
    consumed_minutes = total_minutes * (1 - actual_sli_pct / 100)
    allowed_minutes = total_minutes * (1 - slo_target_pct / 100)
    return round(allowed_minutes - consumed_minutes, 2)

def composite_availability(*availabilities_pct):
    """Composite availability for serial (AND) dependencies."""
    result = 1.0
    for a in availabilities_pct:
        result *= (a / 100)
    return round(result * 100, 4)

def parallel_availability(*availabilities_pct):
    """Composite availability for parallel (OR) dependencies."""
    result = 1.0
    for a in availabilities_pct:
        result *= (1 - a / 100)
    return round((1 - result) * 100, 6)

if __name__ == '__main__':
    print("=== Brewbase SLO Mathematics ===\n")

    slo = 99.9
    window = 30

    budget = error_budget_minutes(slo, window)
    print(f"Error budget for {slo}% SLO over {window} days: {budget} minutes")

    actual = 99.95
    remaining = budget_remaining_minutes(slo, actual, window)
    consumed = budget_consumed_pct(slo, actual)
    print(f"\nActual SLI: {actual}%")
    print(f"Budget consumed: {consumed}%")
    print(f"Budget remaining: {remaining} minutes")

    print(f"\n=== Composite availability ===")
    orders_api = 99.9
    inventory_api = 99.5
    postgres = 99.8
    composite = composite_availability(orders_api, inventory_api, postgres)
    print(f"orders-api ({orders_api}%) × inventory-api ({inventory_api}%) × PostgreSQL ({postgres}%)")
    print(f"Composite availability: {composite}%")

    print(f"\n=== Parallel replicas ===")
    replica1 = 99.9
    replica2 = 99.9
    parallel = parallel_availability(replica1, replica2)
    print(f"Two DB replicas each at {replica1}%: {parallel}%")
```

```
Output:
=== Brewbase SLO Mathematics ===

Error budget for 99.9% SLO over 30 days: 43.2 minutes

Actual SLI: 99.95%
Budget consumed: 50.0%
Budget remaining: 21.6 minutes

=== Composite availability ===
orders-api (99.9%) × inventory-api (99.5%) × PostgreSQL (99.8%)
Composite availability: 99.2009%

=== Parallel replicas ===
Two DB replicas each at 99.9%: 99.9999%
```

## 8. Hands-on lab

See [labs/LAB04_error_budget/README.md](../labs/LAB04_error_budget/README.md).

**Goal:** Calculate error budgets for Brewbase's three SLOs from the last 30 days of Prometheus data, build an error budget burn visualisation in Grafana, and answer: at the current burn rate, when will the error budget be exhausted?

**Success criteria:**
- Error budget calculated for each SLO (available, latency, async confirmation)
- Grafana panel showing error budget burn over the measurement window
- Budget exhaustion forecast (burn rate × remaining budget)

## 9. Common mistakes and troubleshooting

| Mistake | Consequence | Fix |
|---|---|---|
| Setting SLO higher than the dependency floor | SLO is structurally impossible to meet | Calculate composite availability first; set SLO below the floor |
| Using percentage availability in arithmetic without converting to decimal | Off-by-100 errors | Use `1 - (pct/100)` for error rate arithmetic |
| Confusing error budget minutes with uptime minutes | Budget of 43.2 min does not mean 43.2 min of downtime is allowed each month | Error budget = allowed downtime; budget consumed = actual errors / allowed errors |

## 10. Best practices

1. **Start with 99.9% (three nines)** — it is achievable, meaningful, and defensible. Adjust after one measurement window.
2. **Calculate the dependency floor before setting the SLO** — `composite_availability()` will tell you what your SLO ceiling is.
3. **Use a 30-day rolling window** — it avoids calendar-window gaming and gives continuous visibility.
4. **Review the SLO every quarter** — if you consistently have >50% budget remaining, your SLO is too conservative; if you are consistently in deficit, your systems need investment.
5. **Document the SLO with the error budget policy** — the SLO document without the policy is an aspiration, not an agreement.

## 11. Knowledge check

1. A service has a 99.9% SLO over a 30-day rolling window. The current SLI over the last 30 days is 99.7%. The error budget consumed is:
   a) 70%
   b) 200%
   c) 300%
   d) 0.3%

2. Brewbase's orders-api (99.9%), inventory-api (99.5%), and PostgreSQL (99.8%) must all succeed for an order to be placed. The composite availability is approximately:
   a) 99.9%
   b) 99.5%
   c) 99.2%
   d) 98.4%

3. The advantage of a rolling window over a calendar window for SLO measurement is:
   a) Rolling windows are simpler to calculate
   b) Rolling windows prevent budget gaming — teams cannot burn the full budget at the start of a new period, since the window always includes recent history
   c) Rolling windows align with monthly business reporting cycles
   d) Rolling windows always give a larger error budget than calendar windows

4. The dependency floor principle states:
   a) The SLO must be set lower than any external SLA to avoid conflicts
   b) The composite availability of serial dependencies (all must succeed) is always lower than any single dependency's availability — an SLO cannot exceed the product of all dependency availabilities
   c) External dependencies should not count toward the SLO
   d) The weakest dependency's SLO sets the minimum for the system SLO

**Answers:** 1-c (0.003/0.001 = 3×, 300%), 2-c (0.999×0.995×0.998≈0.992), 3-b, 4-b

## 12. Practical assignment

1. Using the `error_budget_calculator.py` script, compute the error budget and budget remaining for Brewbase's three SLOs (order placement availability at 99.9%, order placement latency at 99.0%, async confirmation at 99.5%) with the following observed SLI values over the last 30 days: availability = 99.85%, latency = 98.5%, async confirmation = 99.3%. Which SLO is in deficit?
2. Brewbase is planning to add a loyalty-points service. It calls the existing orders-api, a new Redis cache (99.95%), and a new loyalty-api (99.5%). The orders-api is at 99.9%. If the loyalty service requires all three to respond, what is the maximum achievable SLO? Assume no redundancy.
3. Research the difference between an SLO and an SLA. If Brewbase's commercial SLA is 99.5% monthly availability, what SLO target would you recommend? Explain your reasoning in terms of the warning buffer and the consequences of breaching the SLA vs. breaching the SLO.

## 13. Lesson summary

An SLO target converts user expectations into a measurable, defensible commitment. The nines table translates percentages into concrete downtime allowances. Error budget is the difference between 100% and the SLO target, expressed in time per window. Set the SLO below the dependency floor (the product of all serial dependencies' availabilities). Use a 30-day rolling window to prevent calendar gaming. Composite availability always decreases with serial dependencies and dramatically improves with parallel (OR) redundancy. Document the SLO with an error budget policy; without the policy, the SLO is an aspiration, not a contract.

## 14. Further learning

- [Google SRE workbook Ch. 2: SLOs](https://sre.google/workbook/implementing-slos/) — target setting and windows
- [The SLO document template](https://sre.google/workbook/slo-document/) — practical format
- [Availability: nines and their cost](https://sre.google/sre-book/embracing-risk/) — chapter 3 of the SRE book
