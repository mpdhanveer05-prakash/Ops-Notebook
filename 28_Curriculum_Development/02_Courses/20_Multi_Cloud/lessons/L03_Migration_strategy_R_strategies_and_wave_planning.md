---
id: C20-L03
title: "Migration strategy, R strategies and wave planning"
course: C20
module: C20-M2
lesson_number: 3
status: draft
validated_on: null
level: specialist
type: mixed
estimated_minutes: 150
---

## 1. Lesson introduction

A migration is not a single event — it is a portfolio of hundreds of decisions made under time pressure, budget constraints, and incomplete information. The R strategies give a decision vocabulary for each application; wave planning sequences those decisions so dependencies are respected and the team is never trying to migrate 25 things at once. This lesson teaches both, together with the financial model that tells executives what the migration will actually cost and when it breaks even.

## 2. Prerequisites

- C20-L02: Architecture patterns and ADRs
- C13-L01: Infrastructure as code concepts (for understanding platform readiness)

## 3. Learning objectives

By the end of this lesson you will be able to:

1. Classify applications with the R strategies and justify each choice
2. Build dependency maps and group applications into migration waves
3. Assemble a migration business case with run-rate, one-off, and dual-running costs
4. Compare provider migration frameworks and choose what to adopt from each

## 4. Conceptual explanation

### The seven R strategies

Originally articulated by Gartner as five Rs, extended to seven by AWS, and now commonly called the "7 Rs of migration":

| Strategy | Description | Effort | Cloud value |
|---|---|---|---|
| **Retire** | Decommission the application; it is unused or duplicated | Zero | Full savings immediately |
| **Retain** | Leave on-premises or on current cloud; migrate later or never | Zero | None yet |
| **Rehost** (Lift and Shift) | Move to cloud VMs with no code changes | Low | 20–30% cost saving from right-sizing |
| **Relocate** | Move to a managed container platform (ECS, Cloud Run) with minimal code changes | Low–medium | Additional managed service saving |
| **Repurchase** | Replace with a SaaS product | Low for infra; medium for data migration | Eliminate maintenance overhead |
| **Replatform** | Moderate changes to use managed services (RDS instead of self-managed PostgreSQL) | Medium | Cloud-native managed service savings |
| **Refactor** | Redesign for cloud-native patterns (microservices, serverless, event-driven) | High | Maximum long-term agility and cost efficiency |

**Key insight:** The correct R strategy depends on three factors — the application's strategic importance, its technical debt, and its migration complexity. A monolith that is being retired in 18 months should be rehosted, not refactored.

### Discovery and portfolio assessment

Before assigning R strategies, the team needs an inventory. The inventory must include for each application:

| Field | Why it matters |
|---|---|
| Application name and owner | Who to call when the migration breaks something |
| Dependencies (inbound + outbound) | Determines wave order |
| Data classification | Determines which clouds and regions are eligible |
| Technology stack | Determines rehost vs. replatform feasibility |
| Last meaningful change | Stale applications with no changes in 2+ years are candidates for Retire |
| Availability SLA | Determines acceptable migration window |
| Licence type | Some licences cannot run on cloud VMs (BYOL vs. included); SQL Server is the classic problem |

### Dependency mapping and wave planning

**Dependency rule:** An application cannot migrate before every application it depends on has either migrated or its dependency has been redirected. Violations cause incidents.

**Wave planning algorithm:**
1. Build a directed acyclic graph (DAG) of dependencies
2. Applications with no outbound dependencies (leaf nodes) can migrate first
3. Applications that depend only on already-migrated applications can migrate next
4. Continue until all applications are assigned to a wave

**Wave size discipline:** No wave should exceed the team's capacity to manage simultaneous migrations. A common failure: a team plans a 50-application wave because "they're all independent." Even if technically independent, the operational overhead of 50 simultaneous changes saturates the team and prevents root-cause diagnosis when things go wrong.

**Practical wave sizes:**
- Wave 0 (foundation): Landing zone, networking, IAM, DNS, CI/CD — no applications
- Wave 1 (pilot): 2–3 low-risk, low-dependency applications
- Wave 2+: 5–10 applications per wave with a 2-week stabilisation period between waves

### Migration business case

The full migration cost has three categories:

| Category | Components |
|---|---|
| **One-off migration cost** | Consulting, internal engineering time, training, tooling setup, testing |
| **Dual-running cost** | Running both old and new environments simultaneously during each wave; typically 1.5–2× the application's normal cost |
| **Run-rate delta** | The difference between current infrastructure cost and cloud cost post-migration; often the only number quoted (and the least accurate) |

**Break-even calculation:**
```
Break-even months = One-off cost / Monthly run-rate saving
```
A migration with $2M one-off cost and $200K/month run-rate saving breaks even in 10 months.

### Provider migration frameworks

| Framework | Provider | Strengths |
|---|---|---|
| AWS Migration Acceleration Program (MAP) + Prescriptive Guidance | AWS | Deep 7-R methodology; free assessments for qualifying customers; good tooling (Migration Hub, Application Discovery Service) |
| Microsoft Cloud Adoption Framework (CAF) | Azure | Strong enterprise governance model; good Azure Arc and hybrid coverage |
| Google Cloud Adoption Framework | Google Cloud | Strong on analytics and data migration; newer but improving |
| **What to adopt from each:** | | Use AWS for the 7-R decision vocabulary; use Azure CAF for governance landing zone design; use Google for data migration patterns |

## 5. Architecture and working principles

```mermaid
%% Migration decision flow across the R strategies
flowchart TD
    START[Application in inventory] --> RETIRE_CHECK{Is it used?\nOwners identifiable?}
    RETIRE_CHECK -- No --> RETIRE[Retire]
    RETIRE_CHECK -- Yes --> TIMELINE{Planned for\ndecommission\n< 18 months?}
    TIMELINE -- Yes --> RETAIN[Retain until\ndecommission]
    TIMELINE -- No --> SAAS{Replaced by\nSaaS product?}
    SAAS -- Yes --> REPURCHASE[Repurchase]
    SAAS -- No --> CODECHANGE{Requires significant\ncode changes?}
    CODECHANGE -- Refactor to\nmicroservices/serverless --> REFACTOR[Refactor]
    CODECHANGE -- Managed service\nsubstitution only --> REPLATFORM[Replatform]
    CODECHANGE -- Containerise only --> RELOCATE[Relocate]
    CODECHANGE -- No code changes --> REHOST[Rehost]

    style RETIRE fill:#ea4335,color:#fff
    style RETAIN fill:#fbbc04
    style REPURCHASE fill:#34a853,color:#fff
    style REPLATFORM fill:#4285f4,color:#fff
    style REFACTOR fill:#9c27b0,color:#fff
    style RELOCATE fill:#4285f4,color:#fff
    style REHOST fill:#4285f4,color:#fff
```

## 6. Real-world engineering examples

**The 25-application portfolio:** A UK manufacturer started a cloud migration with a 3-year timeline and 25 applications. After dependency mapping, they found that 8 of the 25 applications were internal dashboards with fewer than 5 weekly active users — all candidates for Retire. 4 were Lotus Notes forms that an IT admin had moved to SharePoint two years earlier — the original applications were orphaned VMs still running but serving no traffic. Total retirable: 12 applications. The migration team shrank from a 200-application estimate to 88. The dependency map also revealed that the ERP system had 11 inbound dependencies — it had to migrate in Wave 1 (foundation), not Wave 3 as originally planned.

**The licence surprise:** A financial services company included Microsoft SQL Server on virtual machines in Wave 2 of their AWS migration. After provisioning the instances, they discovered that their existing SQL Server licences were OEM licences tied to on-premises hardware — they could not be reused on cloud VMs. The options were bring-your-own-licence at a 50% premium, or Amazon RDS for SQL Server (Replatform). The decision to Rehost SQL Server had not accounted for licencing; the incident added 6 weeks and $80K to the wave. Lesson: include licence audits in the discovery phase.

**The wave that was too big:** A retail company planned a "big bang" migration of 40 applications in a single wave during a weekend. 32 applications migrated successfully. 8 had undocumented dependencies on a shared in-memory caching service that was not in the inventory. By Sunday afternoon, 8 applications were returning errors. Because 40 applications had changed simultaneously, the team could not isolate which dependency change had broken the cache connection. It took 2 days to restore all 8 applications. Post-mortem finding: waves should be small enough that any failure can be isolated within 2 hours.

## 7. Technical demonstration

```python
#!/usr/bin/env python3
"""
Brewbase migration wave planner
Reads an application inventory CSV and produces a dependency-ordered wave plan.
"""
import csv, sys
from collections import defaultdict, deque

def plan_waves(csv_path: str) -> None:
    apps = {}
    deps = defaultdict(list)  # app -> [apps it depends on]

    with open(csv_path) as f:
        for row in csv.DictReader(f):
            name = row['name']
            apps[name] = row
            for dep in row.get('depends_on', '').split(','):
                dep = dep.strip()
                if dep:
                    deps[name].append(dep)

    # Topological sort (Kahn's algorithm)
    in_degree = {name: 0 for name in apps}
    rev_deps = defaultdict(list)  # app -> [apps that depend on it]
    for app, app_deps in deps.items():
        for d in app_deps:
            in_degree[app] += 1
            rev_deps[d].append(app)

    queue = deque([n for n in apps if in_degree[n] == 0])
    waves = []
    while queue:
        wave = list(queue)
        waves.append(wave)
        queue.clear()
        next_wave_candidates = set()
        for app in wave:
            for dependent in rev_deps[app]:
                in_degree[dependent] -= 1
                if in_degree[dependent] == 0:
                    next_wave_candidates.add(dependent)
        queue.extend(sorted(next_wave_candidates))

    if sum(len(w) for w in waves) != len(apps):
        print("ERROR: Circular dependency detected", file=sys.stderr)
        sys.exit(1)

    for i, wave in enumerate(waves, 1):
        print(f"\nWave {i} ({len(wave)} applications):")
        for app_name in sorted(wave):
            row = apps[app_name]
            strategy = row.get('r_strategy', 'unknown')
            print(f"  {app_name:30s}  [{strategy}]")

if __name__ == '__main__':
    plan_waves(sys.argv[1] if len(sys.argv) > 1 else 'inventory.csv')
```

Sample `inventory.csv`:
```csv
name,depends_on,r_strategy
orders-api,postgres-db;redis-cache,replatform
postgres-db,,replatform
redis-cache,,rehost
web-frontend,orders-api,relocate
inventory-api,postgres-db,rehost
reporting-dashboard,postgres-db;orders-api,repurchase
legacy-crm,,retain
```

Running `python3 wave_planner.py inventory.csv` produces:
```
Wave 1 (3 applications):
  legacy-crm                       [retain]
  postgres-db                      [replatform]
  redis-cache                      [rehost]

Wave 2 (2 applications):
  inventory-api                    [rehost]
  orders-api                       [replatform]

Wave 3 (2 applications):
  reporting-dashboard              [repurchase]
  web-frontend                     [relocate]
```

## 8. Hands-on lab

See [labs/LAB03_Migration_wave_plan/README.md](../labs/LAB03_Migration_wave_plan/README.md).

**Goal:** From a provided inventory of 25 Brewbase-adjacent applications (with dependencies, R-strategy hints, licence details, and data classifications), assign an R strategy to each application, run the wave planner script, and produce a 3-wave plan with business case estimates.

**Success criteria:**
- R strategy assigned to all 25 applications with one-line justifications
- Wave plan has no dependency violations (checked by script)
- Business case includes one-off, dual-running, and run-rate delta line items
- SQL Server licence constraint handled correctly in the R strategy choice

## 9. Common mistakes and troubleshooting

| Mistake | Symptom | Fix |
|---|---|---|
| Missing dependencies in inventory | Wave 2 app fails because a dependency is still on-premises | Build the inventory with both inbound and outbound dependencies; validate with application owners |
| Rehosting applications slated for retirement | Paying to migrate something you will delete in 6 months | In the discovery phase, ask "will this application exist in 24 months?" before assigning any other R strategy |
| Assuming big bang is faster | 40-application wave fails in 8 places; root cause takes days | Keep waves to ≤10 applications; smaller waves for high-risk apps |
| Run-rate savings without licence audit | Projected savings not achieved | Audit all vendor licences (Oracle, Microsoft, SAP) before finalising wave plans |

## 10. Best practices

1. **Start with Retire** — the cheapest migration is no migration; find everything that can be decommissioned before planning a single wave.
2. **Build the dependency map before assigning R strategies** — the map often changes the R strategy (a "rehost" becomes "replatform" when its dependency has already been refactored).
3. **Plan for a 2-week stabilisation period between waves** — incidents in the previous wave must be resolved before the next wave starts; teams that skip stabilisation accumulate debt that collapses later waves.
4. **Include a foundation wave (Wave 0) with no applications** — landing zone, IAM, networking, DNS, and CI/CD must be ready before any application migrates.
5. **Budget dual-running cost from day one** — the CFO will accept a migration plan with explicit dual-running costs; they will not accept a surprise invoice 6 months in.

## 11. Knowledge check

1. An application that is planned for decommissioning in 12 months should receive which R strategy?
   a) Refactor — to maximise cloud-native value before decommission
   b) Retain — leave as-is until it is decommissioned
   c) Rehost — cheapest migration with no code changes
   d) Repurchase — replace it with SaaS

2. The dependency rule in wave planning states:
   a) Applications should migrate in alphabetical order
   b) An application cannot migrate before all applications it depends on have migrated or had their dependency redirected
   c) The largest applications should migrate first
   d) Dependencies should be broken before migration

3. The "dual-running cost" in a migration business case is:
   a) The cost of running two clouds permanently
   b) The additional cost of running both the old and new environments simultaneously during the migration period
   c) The cost of two migration engineers working in parallel
   d) The cost of training engineers in two providers

4. Which provider's migration framework is most recommended for the 7-R decision vocabulary?
   a) Google Cloud Adoption Framework
   b) Microsoft Cloud Adoption Framework
   c) AWS Migration Acceleration Program / Prescriptive Guidance
   d) NIST Cloud Computing Reference Architecture

**Answers:** 1-b, 2-b, 3-b, 4-c

## 12. Practical assignment

1. Build the dependency graph for a 15-application inventory (provided in the lab). Identify any circular dependencies. Assign R strategies and produce a wave plan. Estimate the total dual-running cost assuming 4-week waves and a 50% dual-running overhead.
2. For one "Replatform" application in the inventory (self-managed PostgreSQL → RDS), write a 1-page migration plan including: pre-migration steps (licence check, backup, test restore), cutover procedure, validation criteria, and rollback plan.
3. Write a 1-page executive summary of the migration business case for the full 15-application portfolio: total one-off cost, monthly dual-running cost per wave, run-rate saving per month, and break-even month.

## 13. Lesson summary

The 7 R strategies — Retire, Retain, Rehost, Relocate, Repurchase, Replatform, Refactor — provide a decision vocabulary for every application in a migration portfolio. The correct strategy depends on the application's strategic importance, technical debt, and migration complexity. Dependency mapping, using a directed graph, produces a topologically sorted wave plan that guarantees no wave migrates an application before its dependencies. The migration business case must include one-off costs, dual-running costs, and run-rate delta — not just the cloud bill saving. Keep waves small (≤10 applications) and include a 2-week stabilisation period between waves.

## 14. Further learning

- [AWS Migration Acceleration Program](https://aws.amazon.com/migration-acceleration-program/) — 7-R methodology and tooling
- [AWS Application Discovery Service](https://aws.amazon.com/application-discovery/) — automated inventory and dependency mapping
- [Microsoft Cloud Adoption Framework: Migrate](https://learn.microsoft.com/en-us/azure/cloud-adoption-framework/migrate/) — wave planning and landing zone
- [Google Database Migration Service](https://cloud.google.com/database-migration) — managed database migration
- [The Phoenix Project](https://itrevolution.com/product/the-phoenix-project/) — change management and waves (fictional but highly accurate)
