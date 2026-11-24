---
id: C23-L19
title: "Platform metrics: DORA, SPACE, and adoption tracking"
course: C23
module: C23-M5
lesson_number: 19
status: draft
validated_on: null
level: specialist
type: concept
estimated_minutes: 90
---

## 1. Lesson introduction

A platform team that cannot measure the platform's impact cannot defend it to leadership, cannot justify headcount, and cannot prioritise improvements. This lesson defines the metrics that matter for platform engineering: DORA metrics for delivery outcomes, SPACE metrics for developer experience, and platform-specific metrics like golden path adoption, ticket volume reduction, and T0→T5 time.

## 2. Prerequisites

- C23-L03: Running the platform as a product
- C22-L09: Error budgets and SLIs/SLOs

## 3. Learning objectives

By the end of this lesson you will be able to:

1. Explain what DORA metrics measure and how to instrument them for Brewbase
2. Apply the SPACE framework to measure developer experience, not just delivery velocity
3. Define and collect platform-specific metrics (adoption rate, ticket deflection, T0→T5)
4. Build a platform metrics dashboard for a monthly leadership report

## 4. Conceptual explanation

### DORA metrics

The four DORA metrics (from the DORA research programme, measuring elite vs. low-performing software teams):

| Metric | What it measures | Elite | Low performer |
|---|---|---|---|
| **Deployment frequency** | How often the team deploys to production | Multiple/day | <1/month |
| **Lead time for changes** | Commit to production time | <1 hour | >6 months |
| **Change failure rate** | % of deployments causing a production incident | <5% | >15% |
| **Time to restore service** | Incident to restoration time | <1 hour | >1 week |

**How the platform affects DORA:**
- Deployment frequency: golden path reduces manual deployment steps → more frequent deploys
- Lead time: automated CI/CD + GitOps reduces lead time from days to minutes
- Change failure rate: policy-compliant defaults + staging gates → fewer bad deploys
- Time to restore: standardised runbooks + automated rollback → faster restoration

**Collecting DORA for Brewbase:**

```python
# dora_collector.py — queries Argo CD and Forgejo for DORA metrics

import requests
from datetime import datetime, timedelta

ARGOCD_URL = "http://localhost:8080"
ARGOCD_TOKEN = "your-token"
FORGEJO_URL = "http://localhost:3001"
FORGEJO_TOKEN = "your-token"

def get_deployment_frequency(app_name: str, days: int = 30) -> float:
    """Deployments per day over the last N days."""
    resp = requests.get(
        f"{ARGOCD_URL}/api/v1/applications/{app_name}/events",
        headers={"Authorization": f"Bearer {ARGOCD_TOKEN}"}
    )
    events = resp.json().get("items", [])
    deploys = [e for e in events
               if e.get("reason") == "ResourceUpdated"
               and "successfully synced" in e.get("message", "").lower()]
    return len(deploys) / days

def get_lead_time(repo_name: str, days: int = 30) -> float:
    """Average minutes from first commit in a PR to production deploy."""
    since = (datetime.now() - timedelta(days=days)).isoformat()
    resp = requests.get(
        f"{FORGEJO_URL}/api/v1/repos/brewbase/{repo_name}/commits",
        headers={"Authorization": f"token {FORGEJO_TOKEN}"},
        params={"since": since, "limit": 100}
    )
    # In a real implementation: correlate commit SHA with Argo CD sync events
    # This is illustrative only
    return 0.0

SERVICES = ["orders-api", "inventory-api", "worker", "frontend"]
print("DORA metrics (last 30 days):")
for svc in SERVICES:
    freq = get_deployment_frequency(svc)
    print(f"  {svc}: {freq:.2f} deploys/day")
```

### SPACE framework

DORA measures delivery outcomes, not developer experience. SPACE (from GitHub research, 2021) measures 5 dimensions:

| Dimension | What it measures | Example metric |
|---|---|---|
| **S**atisfaction | Developer happiness and fulfillment | Quarterly developer survey NPS |
| **P**erformance | Outcomes delivered (quality and reliability) | Error rate, test coverage, review quality |
| **A**ctivity | Work completed (actions, not outcomes) | PRs opened, CI runs, golden path usage |
| **C**ommunication | Information flow, documentation quality | TechDocs reads, platform channel activity |
| **E**fficiency | Flow and lack of interruptions | Toil hours, interrupted focus time |

**Key insight:** Measuring only Activity (PRs merged, deployments per day) can incentivise the wrong behaviour (many small low-value PRs). SPACE encourages measurement across all 5 dimensions.

**SPACE survey for Brewbase (quarterly, 10 questions):**

```
Satisfaction (rate 1-5):
1. I can ship new features without waiting for the platform team.
2. I know how to find documentation for platform services.

Performance (rate 1-5):
3. The golden path produces production-quality services without additional configuration.
4. When something breaks, I can diagnose it without asking for help.

Activity (collected automatically):
- Golden path template runs per team per month
- Ticket volume to platform team
- T0→T5 time (automated)

Communication (rate 1-5):
5. TechDocs is my first stop for platform questions (not Slack).
6. The platform team's changelogs tell me what changed and why.

Efficiency (rate 1-5):
7. I spend <1 hour/week on tasks that should be automated.
8. Platform incidents are rare and short.
```

### Platform-specific metrics

| Metric | Definition | Target |
|---|---|---|
| **Golden path adoption rate** | % of new services created using the golden path | >80% within 6 months of launch |
| **Ticket deflection rate** | % reduction in platform support tickets after self-service launch | >50% within 3 months |
| **T0→T5 time** | Minutes from golden path template run to pod ready | <15 minutes |
| **Platform availability** | Backstage portal uptime | 99.9% (43 min/month downtime budget) |
| **Self-service success rate** | % of golden path runs that complete without error | >95% |
| **Developer onboarding time** | Days from new hire start to first production deployment | <5 working days |

### Building the platform metrics dashboard

```yaml
# grafana-dashboard-platform-metrics.json (abbreviated)
{
  "title": "Platform Engineering Metrics",
  "panels": [
    {
      "title": "Golden Path Adoption Rate",
      "type": "stat",
      "targets": [{
        "expr": "count(kube_deployment_labels{label_created_by='golden-path'}) / count(kube_deployment_created) * 100"
      }]
    },
    {
      "title": "T0→T5 Time (minutes)",
      "type": "gauge",
      "targets": [{
        "expr": "platform_golden_path_t0_to_t5_minutes"
      }]
    },
    {
      "title": "Platform Support Tickets (this month)",
      "type": "stat",
      "targets": [{
        "expr": "platform_support_tickets_total"
      }]
    }
  ]
}
```

## 5. Architecture and working principles

```mermaid
graph TD
    DORA["DORA metrics\n(deployment frequency, lead time,\nchange failure rate, MTTR)"]
    SPACE["SPACE metrics\n(satisfaction, performance, activity,\ncommunication, efficiency)"]
    PLATFORM["Platform-specific\n(adoption, ticket deflection, T0→T5)"]
    DASHBOARD["Platform metrics dashboard\n(Grafana + quarterly report)"]
    DECISION["Platform investment decisions\n(headcount, roadmap, deprecation)"]

    DORA & SPACE & PLATFORM --> DASHBOARD --> DECISION

    style DASHBOARD fill:#1565c0,color:#fff
    style DECISION fill:#34a853,color:#fff
```

## 6. Real-world engineering examples

**The platform that improved DORA without measuring it:** A GCC's platform team built the golden path, Backstage portal, and GitOps pipeline. They measured only Backstage portal uptime. 6 months later, the CTO asked if the platform investment was paying off. The platform team had no data. They scrambled to retroactively pull DORA metrics: deployment frequency had improved from 2/month to 12/month. Lead time dropped from 5 days to 2 hours. Change failure rate was unchanged (the golden path had not yet added staging gates). The CTO approved 2 more headcount — but only because the team could show the data. The lesson: measure from day one, not day 180.

**The developer NPS that revealed a blind spot:** A platform team's quarterly SPACE survey showed NPS of 72 on "Satisfaction" but only 2.1/5 on "I can diagnose problems without asking for help." The team had built excellent automation but terrible TechDocs. The next quarter's investment: 50% of platform engineers' time on documentation. Next quarter's survey: 2.1 → 3.8/5 on self-diagnosis. Ticket volume (platform questions) dropped 35%.

**The T0→T5 regression:** A platform team measured T0→T5 monthly. In March: 11 minutes. In April: 23 minutes. The regression was caused by a Trivy vulnerability database that had grown significantly and was now downloaded fresh on every CI run (no caching). Without the monthly T0→T5 measurement, the regression would have been noticed only by developers complaining about slow golden path runs. Fix: Trivy database cached as a layer in the base CI image; T0→T5 back to 9 minutes.

## 7. Technical demonstration

```python
# platform_metrics_report.py — monthly metrics report

from dataclasses import dataclass
from typing import List
import json

@dataclass
class PlatformMetrics:
    month: str
    golden_path_runs: int
    golden_path_success_rate: float  # 0-1
    t0_to_t5_p50_minutes: float
    t0_to_t5_p95_minutes: float
    platform_tickets: int
    developer_satisfaction_nps: int  # -100 to 100
    new_services_on_golden_path: int
    total_new_services: int

    @property
    def adoption_rate(self) -> float:
        if self.total_new_services == 0:
            return 0.0
        return self.new_services_on_golden_path / self.total_new_services

def generate_report(metrics: PlatformMetrics) -> str:
    return f"""
Platform Engineering Monthly Report — {metrics.month}
======================================================

GOLDEN PATH
  Template runs: {metrics.golden_path_runs}
  Success rate: {metrics.golden_path_success_rate:.0%}
  Adoption rate: {metrics.adoption_rate:.0%} ({metrics.new_services_on_golden_path}/{metrics.total_new_services} new services)
  T0→T5 time: P50={metrics.t0_to_t5_p50_minutes:.0f}m, P95={metrics.t0_to_t5_p95_minutes:.0f}m (target: P50<15m)

SUPPORT
  Platform tickets: {metrics.platform_tickets} (target: <50/month)

DEVELOPER EXPERIENCE
  Satisfaction NPS: {metrics.developer_satisfaction_nps} (target: >50)
"""

sample = PlatformMetrics(
    month="November 2026",
    golden_path_runs=42,
    golden_path_success_rate=0.95,
    t0_to_t5_p50_minutes=9.5,
    t0_to_t5_p95_minutes=18.2,
    platform_tickets=28,
    developer_satisfaction_nps=68,
    new_services_on_golden_path=11,
    total_new_services=12,
)

print(generate_report(sample))
```

## 8. Hands-on lab

There is no technical lab for this lesson. The measurement work is integrated into C23-L25 (platform assembly and operations).

**Design exercise:** For the Brewbase platform as designed in C23, define:
1. The 3 DORA metrics you would instrument first (deployment frequency, lead time, change failure rate, or MTTR)
2. The 3 platform-specific metrics you would track from day one (golden path adoption, ticket deflection, T0→T5, developer onboarding time, self-service success rate)
3. The quarterly SPACE survey questions (5 questions, one per dimension)
4. How you would present these metrics to a CTO who has not heard of DORA or SPACE

## 9. Common mistakes and troubleshooting

| Mistake | Consequence | Fix |
|---|---|---|
| Measuring only deployment frequency | Incentivises deploying small, low-value changes; misses quality and experience | Measure at least deployment frequency + change failure rate + developer satisfaction |
| No baseline measurement before platform launch | Cannot show improvement | Measure DORA and ticket volume in the month before platform launch; create a baseline |
| Developer survey fatigue | Low response rate makes data unreliable | Keep survey to <10 questions; run quarterly, not monthly; share results with the team |

## 10. Best practices

1. **Measure before launch** — establish baselines for DORA and ticket volume before the platform is launched; without a baseline, you cannot show improvement.
2. **Share metrics with leadership monthly** — platform investment decisions are made by people who don't attend standups; a one-page monthly metrics report keeps the platform visible.
3. **Correlate investment with outcomes** — when the platform team ships a new capability (golden path, Crossplane API), measure the impact on DORA and ticket volume in the following month.
4. **Developer surveys are not vanity metrics** — a low satisfaction score on "I can diagnose problems without asking for help" is a direct signal to invest in TechDocs, runbooks, and observability defaults.
5. **T0→T5 is the platform's SLO** — treat the golden path end-to-end time as a service-level objective; alert when it regresses.

## 11. Knowledge check

1. The key distinction between DORA metrics and SPACE metrics is:
   a) DORA measures individual performance; SPACE measures team performance
   b) DORA measures delivery outcomes (how fast and reliably software ships); SPACE measures developer experience across 5 dimensions (satisfaction, performance, activity, communication, efficiency) — SPACE prevents the trap of optimising only for deployment frequency at the expense of developer wellbeing and sustainability
   c) DORA is mandatory; SPACE is optional
   d) DORA applies to SRE teams; SPACE applies to platform teams

2. "Golden path adoption rate" is a platform-specific metric because:
   a) It is derived from DORA
   b) It directly measures whether teams are using the platform's core offering — a platform with 10% adoption is not delivering value regardless of its technical quality; adoption rate is the leading indicator of platform ROI
   c) It is required by the CNCF maturity model
   d) It is calculated from deployment frequency

3. The main risk of measuring only "Activity" (PRs merged, deployments per day) in SPACE is:
   a) Activity metrics are hard to collect
   b) Activity can increase while developer experience worsens — a team can open more PRs by splitting work into smaller, lower-value pieces; measuring activity without satisfaction and efficiency misses quality and sustainability problems
   c) Activity metrics require Backstage integration
   d) Deployment frequency is already a DORA metric

4. T0→T5 time (golden path template run to pod ready) is treated as a platform SLO because:
   a) It is required by the CNCF maturity model
   b) It is the end-to-end developer experience of the platform's core service; a regression in T0→T5 is a regression in what the platform promises developers — just as a web service's P99 latency is its SLO, T0→T5 is the platform's
   c) It is easy to measure
   d) It correlates with deployment frequency

**Answers:** 1-b, 2-b, 3-b, 4-b

## 12. Practical assignment

1. Build the Brewbase platform metrics dashboard in Grafana. Include: T0→T5 P50/P95 (use a custom Prometheus metric pushed by the golden path timing script), golden path success rate (derived from Backstage scaffolder event logs), and platform support tickets (a counter incremented when developers open issues tagged `platform-question`). Write the PromQL for each panel.
2. Write the monthly platform metrics report template (Markdown, 1 page). It should include: DORA summary (4 metrics), platform-specific summary (3 metrics), top 2 highlights, top 2 areas for improvement, and next month's planned changes. Write an example report for the Brewbase platform in November 2026.
3. Research the DORA State of DevOps report (annual, from DORA team at Google Cloud). What are the 2024 elite performer thresholds for all 4 DORA metrics? How do the 2024 results compare to the 2019 results? What new metrics has the DORA team added since the original 4? Do any of the new metrics relate specifically to platform engineering?

## 13. Lesson summary

Platform metrics fall into three categories: DORA (delivery outcomes: frequency, lead time, failure rate, MTTR), SPACE (developer experience: satisfaction, performance, activity, communication, efficiency), and platform-specific (golden path adoption, ticket deflection, T0→T5). Measure DORA baselines before launch; track platform-specific metrics from day one; run SPACE surveys quarterly. Share a one-page monthly report with leadership — the platform that cannot show its impact cannot justify its investment. Treat T0→T5 as a platform SLO: alert when it regresses; optimise it regularly. Developer satisfaction surveys are not vanity metrics — they reveal investment priorities (TechDocs, runbooks, observability) that DORA alone misses.

## 14. Further learning

- [DORA State of DevOps report](https://dora.dev/) — annual research, elite performer thresholds
- [SPACE framework paper](https://queue.acm.org/detail.cfm?id=3454124) — original ACM Queue paper
- [Measuring developer productivity (McKinsey)](https://www.mckinsey.com/industries/technology-media-and-telecommunications/our-insights/yes-you-can-measure-software-developer-productivity) — business-level framing
- [Platform engineering metrics (CNCF)](https://tag-app-delivery.cncf.io/whitepapers/platforms/#measuring-the-success-of-platforms) — white paper reference
