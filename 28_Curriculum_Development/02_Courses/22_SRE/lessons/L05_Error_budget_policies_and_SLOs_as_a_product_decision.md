---
id: C22-L05
title: "Error-budget policies and SLOs as a product decision"
course: C22
module: C22-M2
lesson_number: 5
status: draft
validated_on: null
level: advanced
type: mixed
estimated_minutes: 120
---

## 1. Lesson introduction

An SLO without an error budget policy is a number on a dashboard. The error budget policy is what makes the SLO actionable: it defines, in advance and with the agreement of both engineering and product, what changes at each budget threshold. This lesson teaches how to write an error budget policy, how to treat SLOs as a product decision rather than an engineering metric, and how to use tools like Sloth to generate recording rules and alerts from SLO definitions.

## 2. Prerequisites

- C22-L04: SLO targets, windows and error-budget mathematics

## 3. Learning objectives

By the end of this lesson you will be able to:

1. Write an error budget policy with threshold-based responses
2. Present SLO decisions to a product team using business-impact framing
3. Use Sloth to generate PrometheusRule resources from SLO definitions
4. Apply an error budget policy to a Brewbase incident scenario

## 4. Conceptual explanation

### What is an error budget policy?

An error budget policy is a written agreement between engineering and product that defines what actions are required at each budget consumption threshold. It converts the error budget from a monitoring metric into an operational governance tool.

Without a policy: when the error budget is exhausted, engineering says "we need to stop releasing." Product says "we have a deadline." The argument has no resolution.

With a policy (signed by both parties before the budget is ever exhausted): the response at each threshold is predetermined. There is no argument; both parties agreed in advance.

### Error budget policy structure

```
Policy name: Brewbase Error Budget Policy v1
Applies to: orders-api, inventory-api, worker
SLO: 99.9% availability, 30-day rolling window
Error budget: 43.2 minutes/month

Thresholds and responses:
  0–50% consumed:    Normal operations. No change to release velocity.

  50–75% consumed:   Elevated. SRE and product lead notified.
                     SRE adds reliability work to the next sprint.
                     Continue releasing, but all changes reviewed for reliability impact.

  75–100% consumed:  Critical. Release freeze except for reliability fixes.
                     All engineering bandwidth redirected to stability.
                     Daily budget review meeting.

  100%+ consumed:    Deficit. Release freeze enforced.
                     Post-mortem required for each budget-burning incident.
                     SRE and product VP review before releases resume.

Reviews: monthly (first Tuesday), quarterly (all-hands)
Owners: SRE lead + product manager
```

### SLO as a product decision

The SLO target is not a technical parameter — it is a product decision with a cost. Setting the target higher costs engineering time and infrastructure; setting it lower reduces user satisfaction and may cost users.

Framing for product discussions:

| SLO target | Monthly downtime budget | Infra/effort cost | User impact |
|---|---|---|---|
| 99.5% | 3.65 hours | Low | ~1% of users notice per incident |
| 99.9% | 43.2 minutes | Medium | Sensitive users notice; support tickets |
| 99.99% | 4.38 minutes | High | Near-zero tolerance |

The product team should answer: "At what level of unreliability do users stop trusting Brewbase and switch to a competitor?" That is the SLO floor. Setting the target above that floor is an engineering choice; below it is a business risk.

### Using Sloth for SLO-as-code

Sloth is an open-source tool that takes SLO definitions in YAML and generates:
- PrometheusRule recording rules for the SLI
- Multi-window burn-rate alerts (more on these in C22-L06)
- Grafana dashboard JSON (optional)

```yaml
# brewbase-slos.yaml (Sloth input format)
version: "prometheus/v1"
service: brewbase-orders-api
labels:
  team: brewbase-sre
  tier: critical

slos:
  - name: requests-availability
    objective: 99.9
    description: >
      Availability of POST /api/orders, excluding health checks.
    sli:
      events:
        error_query: |
          sum(rate(http_requests_total{
            job="orders-api",
            handler=~"/api/orders.*",
            method="POST",
            code=~"(5..|4..)"}[{{.window}}]))
        total_query: |
          sum(rate(http_requests_total{
            job="orders-api",
            handler=~"/api/orders.*",
            method="POST"}[{{.window}}]))
    alerting:
      name: BrewbaseOrdersHighErrorRate
      labels:
        severity: critical
      annotations:
        summary: >
          Brewbase orders-api error rate burning error budget.
      page_alert:
        labels:
          severity: critical
      ticket_alert:
        labels:
          severity: warning
```

Apply to the cluster:
```bash
# Generate PrometheusRule from Sloth spec
sloth generate -i brewbase-slos.yaml -o brewbase-prometheusrule.yaml

# Apply to cluster
kubectl apply -f brewbase-prometheusrule.yaml -n monitoring

# Verify recording rules exist
kubectl get prometheusrule brewbase-orders-api -n monitoring -o yaml | grep record
```

The generated PrometheusRule creates recording rules like:
- `slo:sli_error:ratio_rate5m{sloth_service="brewbase-orders-api"}`
- `slo:sli_error:ratio_rate30m{...}`
- `slo:sli_error:ratio_rate1h{...}`
- `slo:sli_error:ratio_rate6h{...}`

These are used by the multi-window burn-rate alerts in C22-L06.

### Applying the policy in practice

Scenario: Brewbase's FAIL_DB_POOL_SIZE fault fires on a Tuesday. The orders-api is unavailable for 22 minutes. The 30-day rolling window's error budget is 43.2 minutes.

Before the incident: budget was at 85% remaining (6.5 minutes consumed).
After the incident: 22 + 6.5 = 28.5 minutes consumed = 66% consumed.

**Policy response:** 50–75% threshold crossed → Elevated response.

Actions required:
1. SRE and product lead notified (via PagerDuty and Slack)
2. Reliability work added to next sprint: investigate connection pool sizing, add circuit breaker
3. All pending releases reviewed for reliability impact before merging

The development team was planning to deploy a new loyalty-points feature on Wednesday. Under the policy, the release proceeds only after the SRE lead reviews it and classifies it as low reliability risk.

## 5. Architecture and working principles

```mermaid
graph TD
    SLO_YAML["SLO definition\n(Sloth YAML)"]
    SLOTH["sloth generate"]
    RULE["PrometheusRule\n(recording rules + alerts)"]
    PROM["Prometheus\nevaluates rules"]
    ALERT["Alertmanager\nroutes by threshold"]
    POLICY["Error budget policy\nthreshold → action"]

    SLO_YAML --> SLOTH --> RULE --> PROM --> ALERT --> POLICY

    style SLOTH fill:#1565c0,color:#fff
    style POLICY fill:#34a853,color:#fff
```

## 6. Real-world engineering examples

**The policy that ended the deployment freeze debate:** An Indian payments company had a recurring conflict: SRE would call a deployment freeze after incidents; product would override it citing business pressure. After a critical payment processing outage (40 minutes, all budget consumed), both teams wrote and signed an error budget policy. Next time the budget hit 100%, the product manager enforced the freeze themselves — the policy removed the argument.

**The SLO negotiation that reduced toil:** A Bengaluru-based e-commerce team had set a 99.99% SLO for their product search service. The SRE team was spending 40% of their time responding to SLO-related alerts and incidents. Analysis showed that 95% of users did not notice a search failure if they retried; the SLO should have been 99.9%. After renegotiating with product, alert noise dropped 60% and the team invested the freed time in improving latency (which users did notice).

**Sloth in a GitOps pipeline:** A platform team at a GCC added Sloth to their CI pipeline. SLO definitions were checked in as YAML files; on merge, a CI job ran `sloth generate` and applied the resulting PrometheusRule to the cluster. SLO changes required a pull request, giving visibility into who changed what and when. Product managers could read the YAML directly and understand what was being measured.

## 7. Technical demonstration

```bash
# Install Sloth (Linux/macOS)
# Note: run in a development environment with Prometheus access
curl -sSL https://github.com/slok/sloth/releases/latest/download/sloth-linux-amd64 \
  -o /usr/local/bin/sloth && chmod +x /usr/local/bin/sloth

# Generate PrometheusRule from spec
sloth generate -i brewbase-slos.yaml -o brewbase-prometheusrule.yaml

# View the generated recording rules
grep "record:" brewbase-prometheusrule.yaml

# Expected output:
#   record: slo:sli_error:ratio_rate5m
#   record: slo:sli_error:ratio_rate30m
#   record: slo:sli_error:ratio_rate1h
#   record: slo:sli_error:ratio_rate6h
#   record: slo:error_budget:ratio

# Apply to kind cluster
kubectl apply -f brewbase-prometheusrule.yaml -n monitoring

# Verify in Prometheus
# (open Prometheus UI: http://localhost:9090)
# Query: slo:error_budget:ratio{sloth_service="brewbase-orders-api"}
# Expected: a value near 1.0 (most budget remaining)

# Inject a fault and watch the budget burn
kubectl set env deployment/orders-api FAIL_DB_POOL_SIZE=true -n brewbase-production
# Wait 5 minutes
# Query Prometheus: slo:error_budget:ratio{sloth_service="brewbase-orders-api"}
# Value should drop toward 0
kubectl set env deployment/orders-api FAIL_DB_POOL_SIZE=- -n brewbase-production
```

## 8. Hands-on lab

See [labs/LAB05_error_budget_policy/README.md](../labs/LAB05_error_budget_policy/README.md).

**Goal:** Write an error budget policy for Brewbase, deploy SLOs with Sloth, inject faults to consume budget, and apply the policy thresholds.

**Success criteria:**
- Signed error budget policy document with three thresholds and actions
- Sloth-generated PrometheusRule deployed and verified in Prometheus
- Policy response simulation: at 60% budget consumed, what sprint planning changes are made?

## 9. Common mistakes and troubleshooting

| Mistake | Consequence | Fix |
|---|---|---|
| Policy not signed by product | No enforcement; becomes another engineering memo | Require product manager sign-off before the policy is live |
| Thresholds too coarse (only "normal" and "freeze") | No graduated response; freeze feels punitive and is ignored | Add 2–3 intermediate thresholds with proportional responses |
| Sloth `{{.window}}` variable not used in queries | Recording rules do not compute multi-window ratios correctly | Use `[{{.window}}]` in every rate() call in the SLO spec |

## 10. Best practices

1. **Write the policy before you need it** — the first time the budget is exhausted is not the time to negotiate.
2. **Involve product from the start** — an SLO document signed by engineering alone will be overridden.
3. **Use SLO-as-code tools (Sloth)** — hand-written PrometheusRules for burn-rate alerts are error-prone; a tool generates them consistently.
4. **Graduate the response** — a policy with only "freeze" and "normal" is binary and will be gamed; add intermediate thresholds.
5. **Review and revise** — after 3 months, review whether the thresholds are triggering the right responses and whether the target is still correct.

## 11. Knowledge check

1. An error budget policy is primarily valuable because:
   a) It allows the SRE team to automatically freeze deployments without product approval
   b) It converts a monitoring metric into a governance tool — both engineering and product agree in advance what changes at each threshold, removing the argument when the budget is consumed
   c) It is required by the Google SRE book's implementation checklist
   d) It reduces the number of PrometheusRule recording rules required

2. Sloth's primary output from an SLO YAML definition is:
   a) A Grafana dashboard JSON file
   b) A PagerDuty escalation policy
   c) A PrometheusRule containing recording rules for multi-window error rate ratios and multi-window burn-rate alerts
   d) An SLA document for customer-facing contracts

3. If Brewbase's 30-day error budget is 43.2 minutes and 60 minutes of downtime has occurred, the policy threshold that is crossed is:
   a) 50–75% consumed (Elevated)
   b) 75–100% consumed (Critical)
   c) 100%+ consumed (Deficit)
   d) 0–50% consumed (Normal)

4. Setting an SLO target is a product decision rather than a purely engineering one because:
   a) Product teams own the monitoring infrastructure
   b) The SLO target has a business cost (how much engineering effort and infrastructure reliability requires) and a business consequence (how much unreliability users will tolerate before churning) — both are business questions
   c) Product managers have the authority to approve PrometheusRule changes
   d) Engineering teams cannot determine user tolerance for downtime independently

**Answers:** 1-b, 2-c, 3-c (60/43.2 = 139%), 4-b

## 12. Practical assignment

1. Write a complete error budget policy for Brewbase's orders-api with four thresholds: 0–25%, 25–75%, 75–100%, and 100%+. For each threshold, specify: what notification goes out, what sprint planning changes, what release restrictions apply, and what review meetings are required.
2. Convert the error budget policy from assignment 1 into a decision tree: given a known budget consumption percentage, what is the prescribed action? Implement this as a Python function `def get_policy_action(budget_consumed_pct: float) -> dict` that returns the threshold, name, and required actions.
3. Research Pyrra as an alternative to Sloth for SLO management. Compare the two tools on: (a) the input format, (b) the output format, (c) the Kubernetes integration model, (d) the dashboard generation capability. Which would you choose for Brewbase and why?

## 13. Lesson summary

An error budget policy is the operational contract that makes an SLO meaningful: it specifies in advance what actions both engineering and product are committed to at each budget threshold. Without a policy, the SLO is a metric; with a policy, it is a governance tool. Setting the SLO target is a product decision — it has a business cost and a business consequence, and both sides must agree. Sloth automates the generation of recording rules and burn-rate alerts from SLO definitions, making SLO-as-code repeatable and reviewable in version control.

## 14. Further learning

- [Google SRE workbook: Error budget policies](https://sre.google/workbook/error-budget-policy/) — practical examples
- [Sloth documentation](https://sloth.dev/) — SLO-as-code tool
- [SLO negotiation best practices](https://sre.google/workbook/implementing-slos/) — target setting with stakeholders
