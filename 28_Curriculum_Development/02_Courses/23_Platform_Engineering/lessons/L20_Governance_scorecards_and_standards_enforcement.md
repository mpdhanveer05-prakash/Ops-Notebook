---
id: C23-L20
title: "Governance, scorecards, and standards enforcement"
course: C23
module: C23-M5
lesson_number: 20
status: draft
validated_on: null
level: specialist
type: concept
estimated_minutes: 90
---

## 1. Lesson introduction

Golden path adoption is not enough — services drift from platform standards after creation. This lesson implements a Backstage scorecard that grades every service against platform standards, and shows how to use the scorecard to drive migration campaigns and prevent new regressions.

## 2. Prerequisites

- C23-L05: The software catalog and ownership model
- C23-L08: Designing golden paths

## 3. Learning objectives

By the end of this lesson you will be able to:

1. Define platform standards as scorecards with graded checks
2. Implement a Backstage Tech Insights scorecard for Brewbase services
3. Use the scorecard to identify and prioritise migration work
4. Distinguish between admission enforcement (Kyverno) and reporting enforcement (scorecard)

## 4. Conceptual explanation

### Two enforcement models

| Model | Mechanism | Enforcement timing | Trade-off |
|---|---|---|---|
| **Admission enforcement** (Kyverno) | Policy webhook blocks non-compliant resources | At deploy time — prevents non-compliance | Strict; can block deployments; teams must fix before deploying |
| **Reporting enforcement** (Scorecard) | Periodic check; score shown in portal | After deployment — detects drift | Visible; motivates; does not block; allows gradual migration |

Both are necessary:
- Kyverno handles security-critical standards (non-root containers, resource limits) — no exceptions.
- Scorecard handles platform-quality standards (TechDocs, ownership, chart version) — visible but not blocking.

### Backstage Tech Insights scorecard

Backstage Tech Insights (a Backstage plugin) allows the platform team to define checks and display them as a scorecard on each service's catalog page.

**Scorecard checks for Brewbase:**

| Check | Category | Pass condition | Grade weight |
|---|---|---|---|
| Has TechDocs | Documentation | `mkdocs.yml` exists in repository | 10% |
| Has owner | Ownership | `spec.owner` is a valid, non-empty group | 10% |
| Owner responds in <2 days | Ownership | Last PR reviewed within 48h | 10% |
| Uses current chart version | Reliability | Helm chart version ≥ platform minimum | 15% |
| Has readiness probe | Reliability | `livenessProbe` and `readinessProbe` defined | 15% |
| Has resource limits | Security | CPU and memory limits defined | 15% |
| Security scan passes | Security | No CRITICAL/HIGH CVEs in last build | 15% |
| Has ServiceMonitor | Observability | `servicemonitor.yaml` exists in Helm templates | 10% |

**Scoring:** 0-100%. Grade A: >90%, B: 75-89%, C: 60-74%, D: <60%.

### Implementing Tech Insights checks

```typescript
// packages/backend/src/plugins/techInsights.ts
import { createRouter } from '@backstage-community/plugin-tech-insights-backend';
import { JsonRulesEngineFactRetrieverRegistration } from '@backstage-community/plugin-tech-insights-backend-module-jsonfc';

const checks = [
  {
    id: 'has-techdocs',
    name: 'Has TechDocs',
    description: 'Service has a mkdocs.yml file',
    factIds: ['entityMetadataFactRetriever'],
    rule: {
      conditions: {
        all: [{
          fact: 'hasAnnotation',
          params: { annotation: 'backstage.io/techdocs-ref' },
          operator: 'equal',
          value: true,
        }]
      }
    }
  },
  {
    id: 'has-owner',
    name: 'Has owner',
    description: 'Service has a valid spec.owner',
    factIds: ['entityOwnershipFactRetriever'],
    rule: {
      conditions: {
        all: [{
          fact: 'hasOwner',
          operator: 'equal',
          value: true,
        }]
      }
    }
  },
  {
    id: 'has-resource-limits',
    name: 'Has resource limits',
    description: 'Helm values.yaml defines CPU and memory limits',
    factIds: ['scmFactRetriever'],
    rule: {
      conditions: {
        all: [{
          fact: 'fileExists',
          params: { path: 'helm/brewbase-service/values.yaml' },
          operator: 'equal',
          value: true,
        }, {
          fact: 'fileContains',
          params: {
            path: 'helm/brewbase-service/values.yaml',
            contains: 'limits:'
          },
          operator: 'equal',
          value: true,
        }]
      }
    }
  }
];
```

### Using the scorecard for migration campaigns

When a new platform standard is introduced (e.g., all services must have a ServiceMonitor), the scorecard shows which services fail the new check. The platform team runs a migration campaign:

```python
# scorecard_migration_campaign.py
import requests

BACKSTAGE_URL = "http://localhost:7007"
TOKEN = "your-backstage-token"

def get_failing_services(check_id: str) -> list:
    """Get all services that fail a specific scorecard check."""
    resp = requests.get(
        f"{BACKSTAGE_URL}/api/tech-insights/checks/{check_id}/results",
        headers={"Authorization": f"Bearer {TOKEN}"}
    )
    results = resp.json().get("results", [])
    return [r["entity"] for r in results if not r["result"]["passed"]]

def open_fix_prs(services: list, fix_description: str):
    """Open a Forgejo PR for each failing service."""
    for entity in services:
        repo_name = entity["metadata"]["name"]
        print(f"Opening fix PR for {repo_name}: {fix_description}")
        # ... call Forgejo API to open PR (see C23-L11 for pattern)

# Run campaign for missing ServiceMonitor
failing = get_failing_services("has-service-monitor")
print(f"Services missing ServiceMonitor: {len(failing)}")
if len(failing) > 0:
    open_fix_prs(failing, "Add ServiceMonitor to Helm chart (platform standard)")
```

### Scorecard deprecation campaigns

When a platform standard is deprecated (e.g., chart v1 is end-of-life, all services must migrate to v2):

1. Add a scorecard check: `chart-version-current` — passes only if chart version ≥ v2
2. Run the scorecard; identify failing services
3. Open PRs to failing services with the migration guide
4. Set a deprecation deadline (e.g., 90 days)
5. After the deadline: convert the check from "reporting" to "admission" (Kyverno blocks chart v1 deploys)

## 5. Architecture and working principles

```mermaid
graph TD
    CATALOG["Backstage catalog\n(all services and their metadata)"]
    FACTS["Fact retrievers\n(scan repositories, check annotations)"]
    CHECKS["Scorecard checks\n(has-techdocs, has-owner, resource-limits...)"]
    SCORES["Scores per service\n(A=90%+ B=75%+ C=60%+ D=<60%)"]
    DASHBOARD["Scorecard dashboard\n(all services, sortable by grade)"]
    CAMPAIGN["Migration campaign\n(open PRs for failing services)"]

    CATALOG --> FACTS --> CHECKS --> SCORES --> DASHBOARD --> CAMPAIGN

    style CATALOG fill:#1565c0,color:#fff
    style CAMPAIGN fill:#34a853,color:#fff
```

## 6. Real-world engineering examples

**The scorecard that revealed 23% compliance:** A platform team launched a Tech Insights scorecard for 85 services. On day one, only 20 services (23%) scored A or B. The most common failure: missing ServiceMonitor (67 services). The platform team ran a migration campaign: opened automated PRs for all 67 services. Within 4 weeks, 54 of 67 had merged the fix. ServiceMonitor coverage went from 23% to 86%. Without the scorecard, the platform team would not have known which services were missing monitoring.

**The admission enforcement that blocked a release:** A platform team converted the `resource-limits-required` check from reporting (scorecard) to admission (Kyverno) with a 90-day migration window. On day 91, a team tried to deploy a service that had not yet added resource limits. The deployment was blocked. The team escalated to the platform team. The platform team reviewed the service (it had been dormant for 2 years), opened the fix PR, and the team deployed 30 minutes later. The enforcement mechanism worked as designed.

**The scorecard that justified the platform team:** A GCC platform team was asked by leadership to quantify the value of the platform investment. They showed the scorecard dashboard: before the platform (inferred from service ages and check results), services had 35% average score. After 6 months of platform adoption: 78% average score. The improvement in observability coverage (ServiceMonitor), security (resource limits, non-root), and documentation (TechDocs) was directly attributable to the platform. Leadership approved 2 more engineers.

## 7. Technical demonstration

```bash
# Install Backstage Tech Insights plugin
# (In packages/backend/package.json, add:)
# "@backstage-community/plugin-tech-insights-backend": "^0.5.0"

# Configure fact retrievers in the backend
# Run the scorecard check manually (via API):
curl http://localhost:7007/api/tech-insights/checks \
  -H "Authorization: Bearer $BACKSTAGE_TOKEN" | python3 -m json.tool

# Get scores for all Component entities:
curl "http://localhost:7007/api/tech-insights/checks/results?kind=Component" \
  -H "Authorization: Bearer $BACKSTAGE_TOKEN" | \
  python3 -c "
import json, sys
results = json.load(sys.stdin)['results']
for r in results:
    passing = sum(1 for c in r['results'] if c['result']['passed'])
    total = len(r['results'])
    print(f\"{r['entity']['metadata']['name']}: {passing}/{total} checks\")
" | sort
```

## 8. Hands-on lab

There is no technical lab for this lesson. The scorecard implementation is part of C23-L25 (platform assembly and operations).

**Design exercise:** For the Brewbase platform, design the full scorecard:
1. List 8-10 checks across documentation, ownership, reliability, security, and observability categories
2. Assign a weight to each check (must sum to 100%)
3. For each check: is it reporting-only (scorecard) or also admission-enforced (Kyverno)?
4. Write the migration campaign plan for one new check being added today

## 9. Common mistakes and troubleshooting

| Mistake | Consequence | Fix |
|---|---|---|
| Too many scorecard checks (>15) | Teams feel overwhelmed; ignore the scorecard | Start with 5-7 high-impact checks; add more after the first migration campaign succeeds |
| Admission enforcement without warning | Teams blocked unexpectedly; loss of trust | Always use reporting (scorecard) for 90 days before converting to admission enforcement |
| No scorecard action items for teams | Teams see the score but don't know how to fix it | Each failing check must link to a TechDocs page with the fix steps |

## 10. Best practices

1. **Start reporting before enforcing** — always introduce a new standard as a scorecard check for 90 days before Kyverno enforcement; teams need time to understand and comply.
2. **Link each failing check to a fix guide** — the scorecard is useless if teams don't know how to fix a failing check; every check links to a TechDocs how-to.
3. **Run migration campaigns, don't just show scores** — a low score without automated fix PRs just creates guilt; automate the fix as a campaign that opens PRs.
4. **Show the scorecard to leadership** — the scorecard is a platform ROI story: "78% of services are now compliant with platform standards, up from 23% six months ago."
5. **Celebrate A grades** — recognise teams that maintain an A score; create a leaderboard in Backstage; this motivates the behaviour you want.

## 11. Knowledge check

1. The difference between scorecard (Tech Insights) enforcement and Kyverno admission enforcement is:
   a) Scorecard checks are automated; Kyverno checks are manual
   b) Kyverno blocks non-compliant resources at deploy time (preventing deployment); scorecard checks run periodically and report compliance without blocking — scorecard is used for gradual adoption of new standards; Kyverno is used for security-critical requirements that have no exceptions
   c) Scorecard is a Backstage plugin; Kyverno is a Kubernetes plugin
   d) They are equivalent mechanisms for different teams

2. A migration campaign triggered by a scorecard finding is most effective when:
   a) The platform team fixes all failing services manually
   b) Automated fix PRs are opened for all failing services at once — teams can review and merge the PR without understanding the platform standard; the platform team supplies both the diagnostic (failing scorecard check) and the remedy (automated PR)
   c) Teams are given 30 days to fix on their own
   d) The check is converted to Kyverno admission enforcement immediately

3. The recommended timeline for introducing a new platform standard (e.g., all services must have a ServiceMonitor) is:
   a) Announce and immediately enforce with Kyverno
   b) Introduce as a scorecard check; run a migration campaign with automated PRs; set a 90-day migration window; convert to Kyverno enforcement after the window; grandfathering existing services as exceptions harms the standard
   c) Announce at the quarterly all-hands; enforce at year-end
   d) Enforce immediately in dev; allow exceptions in production

4. The scorecard check weight system (e.g., security checks weighted 15%, documentation 10%) is used to:
   a) Prioritise which checks run first
   b) Compute a weighted score (0-100%) that reflects the relative importance of each category — a service that fails all security checks scores lower than one that only fails documentation checks; this guides teams to fix high-impact failures first
   c) Determine how often each check runs
   d) Control who can see which check results

**Answers:** 1-b, 2-b, 3-b, 4-b

## 12. Practical assignment

1. Design and write the Backstage Tech Insights scorecard configuration for Brewbase: 8 checks, weights, categories (documentation, ownership, reliability, security, observability). For each check, write the check name, description, fact retriever it uses, and the rule condition in pseudocode. Write the TypeScript configuration snippet.
2. Write the migration campaign script for the failing `has-service-monitor` check. The script: (a) queries the Tech Insights API for failing services, (b) opens a fix PR for each one (via Forgejo API), (c) posts a summary message to the platform Slack channel (or Forgejo Issue). Write the Python script.
3. Research how Spotify's Backstage implementation handles scorecard governance at scale (hundreds of services). What is their "Golden Path" vs "Paved Road" terminology? How do they handle services that cannot comply with a standard (legitimate exceptions vs. undocumented workarounds)? How do they communicate scorecard changes to hundreds of service teams?

## 13. Lesson summary

Platform governance uses two enforcement mechanisms: Kyverno admission control (blocks non-compliant deploys at admission time, used for security-critical standards) and Tech Insights scorecards (reports compliance without blocking, used for quality standards). The scorecard grades every service on documentation, ownership, reliability, security, and observability checks. When a new standard is introduced, the scorecard is the reporting mechanism during the 90-day migration window; Kyverno is the enforcement mechanism after the window closes. Migration campaigns automate fix PRs for failing services, turning a governance problem into an automated workflow. The scorecard is also a platform ROI story: compliance percentage improvements are tangible evidence of platform value.

## 14. Further learning

- [Backstage Tech Insights plugin](https://backstage.io/docs/plugins/tech-insights/) — official reference
- [Backstage Tech Insights community plugin](https://github.com/backstage/community-plugins/tree/main/workspaces/tech-insights) — open-source implementation
- [Kyverno policies library](https://kyverno.io/policies/) — ready-made policies for scorecard conversion
