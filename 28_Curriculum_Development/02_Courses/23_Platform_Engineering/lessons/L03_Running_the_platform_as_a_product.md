---
id: C23-L03
title: "Running the platform as a product"
course: C23
module: C23-M1
lesson_number: 3
status: draft
validated_on: null
level: specialist
type: mixed
estimated_minutes: 150
---

## 1. Lesson introduction

A platform that is built without user research serves the platform team's preferences, not the development teams' needs. This lesson teaches how to discover the real friction points through developer interviews and journey mapping, translate them into a platform product brief with personas and success metrics, and build a roadmap that balances new capabilities against adoption and reliability work.

## 2. Prerequisites

- C23-L02: Team Topologies and platform team design

## 3. Learning objectives

By the end of this lesson you will be able to:

1. Plan and run developer interviews and journey mapping to find the highest-friction platform problems
2. Write a platform product brief with personas, problems, capabilities, success metrics, and non-goals
3. Build a prioritised roadmap that balances adoption, reliability, and deprecation work
4. Justify voluntary adoption over mandates and design an adoption strategy

## 4. Conceptual explanation

### Platform product management role

Platform engineering requires product thinking. The platform team has internal customers (stream-aligned teams), a backlog, a roadmap, and release cycles. Without a product manager (PM) role — either a dedicated PM or a technical lead who thinks like one — platforms drift:
- Built based on what the platform team finds interesting
- Not validated with users until after building
- Measured by features shipped, not by problems solved

For a 4–6 engineer GCC platform team, there typically is no dedicated PM. The tech lead takes the PM role: running user research, writing the product brief, maintaining the roadmap, and measuring adoption.

### Developer journey mapping

A developer journey map traces the full path from code commit to production deploy, identifying every step, its owner, its duration, and its friction level.

**Standard Brewbase developer journey:**
```
1. Decide to create a new service [Developer, 0 minutes]
2. Create a Git repository [Developer, 10 minutes]
3. Write Dockerfile [Developer, 30 minutes]
4. Set up CI pipeline [Developer + ops ticket, 2–5 days]
5. Write Helm chart [Developer, 2–3 hours]
6. Request namespace [ops ticket, 1–3 days]
7. Configure RBAC [ops ticket, 1 day]
8. Set up monitoring [Developer + ops ticket, 1–2 days]
9. Deploy to production [Developer + ops approval, 1–2 hours]
   Total: 7–14 days
```

Each step with a ticket is a friction point and a lead time contributor. The journey map makes this visible.

**Journey mapping process:**
1. **Shadow 2–3 developers** as they onboard a new service or deploy a release. Watch, do not help.
2. **Interview 5–8 developers** individually. Ask: "Walk me through the last time you created a new service. What was the hardest part?"
3. **Map the journey** on a whiteboard: steps, duration, friction score (1–5), owner (developer, ops, platform).
4. **Identify the top 5 friction points** by severity (duration × frequency).

### Developer interview script

```markdown
## Platform discovery interview (20–30 minutes)

**Introduction:**
"We're mapping the developer experience to find the highest-friction points. 
Your answers directly shape our platform roadmap. This is not a performance review."

**Questions:**
1. Walk me through the last time you started a new service. What were the steps?
   [Listen for: manual steps, ticket waits, undocumented knowledge]

2. What took longer than it should have?
   [Listen for: CI setup, namespace provisioning, secrets management]

3. What do you have to explain to every new team member that is not documented?
   [Listen for: tribal knowledge — these are documentation gaps]

4. If you could fix one thing about deploying to production, what would it be?
   [Listen for: highest-pain item]

5. What would make you 50% faster?
   [Listen for: the thinnest viable platform for this person]

**Closing:**
"What else should I know about your experience with the current tooling?"
```

### Personas and jobs to be done

After interviews, synthesise into 2–3 personas:

```markdown
## Persona: Priya, Backend Engineer

**Role:** Senior engineer, Brewbase orders team
**Experience:** 5 years Python, 2 years Kubernetes
**Goal:** Ship features fast; don't be blocked by infrastructure
**Frustrations:**
  - Waits 3 days for a namespace every time the team creates a new service
  - Has to remember 15 manual steps to set up CI; writes them down in her notebook
  - Spends 2 hours configuring alerts for every new endpoint

**Jobs to be done:**
  - "When I create a new service, I want it production-ready in < 2 hours
    so I can focus on the feature, not the infrastructure."
  - "When I need a database, I want to provision it myself without
    opening a ticket, so I don't block my sprint."
```

### Platform product brief format

```markdown
## Brewbase Platform — Product Brief v1.0

**Problem statement:**
Stream-aligned teams spend 7–14 days (mean) onboarding a new service.
30% of this is waiting for ops tickets. CI setup alone takes 2–5 days.

**Personas:**
- Priya (backend engineer): blocked by ticket waits, wants self-service
- Arjun (new joiner): doesn't know the steps; needs documentation + guardrails

**Top 5 friction points (from 8 developer interviews):**
1. CI pipeline setup: 2–5 day wait, ticket-based, no standard (3/3 teams report)
2. Kubernetes namespace provisioning: 1–3 day wait (3/3 teams report)
3. Monitoring setup: 2 hours manual, undocumented (2/3 teams report)
4. Helm chart creation: 2–3 hours, every team starts from scratch (3/3 teams)
5. RBAC configuration: 1-day ticket, different each time (3/3 teams report)

**Proposed capabilities (by friction point):**
1. Golden path template → resolves CI + Helm + catalog in 15 minutes
2. Crossplane BrewbaseNamespace API → resolves namespace + RBAC in < 1 minute
3. ServiceMonitor + dashboard defaults in template → resolves monitoring setup

**Success metrics:**
- Lead time: new service from code to running in dev < 2 hours (vs. 7–14 days)
- Ticket volume: ops tickets for namespace/CI/RBAC < 5/month (vs. 23/month)
- Adoption: ≥80% of new services use the golden path after 6 months
- Developer satisfaction: ≥7/10 on quarterly survey ("How easy was it to deploy this week?")

**Non-goals:**
- Application code review
- Cloud cost management
- Security vulnerability remediation (enforcement yes; remediation: dev team)

**Roadmap:**
- Q1: Golden path template (CI + Helm + catalog), Backstage portal
- Q2: Crossplane namespace API, database API
- Q3: GitOps platform (Argo CD ApplicationSets), multi-tenancy
- Q4: Metrics, scorecard, deprecation campaign
```

### Adoption strategy: voluntary vs. mandates

The most reliable adoption strategy is making the platform the **path of least resistance**:
- The golden path is faster than starting from scratch
- The self-service API is faster than opening a ticket
- The docs are better than tribal knowledge

If the platform requires a mandate to achieve adoption, the platform does not add enough value.

**The adoption funnel:**
1. **Awareness**: teams know the platform exists (announcement, demo in all-hands)
2. **Trial**: one team tries the golden path (office hours support, embed an engineer)
3. **Adoption**: team uses the golden path for all new services
4. **Advocacy**: the team recommends the platform to others

Design for the trial: the first experience must be frictionless. If the first use of the golden path fails, the team will not try again.

### Deprecation policy and migration campaigns

Every platform decision creates future technical debt. When the platform deprecates a capability (old Helm chart version, old CI template), it must:
1. **Announce the deprecation** at least 90 days in advance
2. **Provide a migration path** (automated PR, runbook, office hours support)
3. **Set a hard cutoff** (the old capability stops working on date X)
4. **Track migration** via scorecard (C23-L23)

A deprecation without a migration path is an ambush. A migration without a cutoff never completes.

## 5. Architecture and working principles

```mermaid
graph TD
    RESEARCH["User research\n(interviews, shadowing, journey map)"]
    FRICTIONS["Friction points\n(ranked by severity)"]
    PERSONAS["Personas + jobs to be done"]
    BRIEF["Product brief\n(problems, capabilities, metrics, roadmap)"]
    BUILD["Build the capabilities\n(ordered by impact)"]
    MEASURE["Measure adoption + lead time"]
    ITERATE["Iterate based on data"]

    RESEARCH --> FRICTIONS & PERSONAS --> BRIEF --> BUILD --> MEASURE --> ITERATE --> RESEARCH

    style BRIEF fill:#1565c0,color:#fff
    style MEASURE fill:#34a853,color:#fff
```

## 6. Real-world engineering examples

**The interview that changed the roadmap:** A platform team was planning to build a secrets management API. They ran 6 developer interviews. Finding: secrets management was not in the top 5 friction points. The highest friction was CI setup (taking 2–5 days). The team pivoted to a CI golden path before the secrets API. Adoption of the golden path: 80% in 3 months. The secrets API was deprioritised to Q2. Without the interviews, they would have built the wrong thing first.

**The adoption mandate that backfired:** A GCC's platform team mandated that all new services must go through their portal. The portal was slow, documentation was incomplete, and the first use required 3 manual steps not in the docs. Teams found workarounds (bypassing the portal entirely by directly editing Kubernetes manifests). Post-analysis: the mandate increased resentment without increasing adoption. Fix: reverted the mandate, invested in portal quality, used voluntary adoption with an incentive (the portal was the only way to get a database in < 5 minutes vs. 3-day ticket).

**The deprecation that worked:** A platform team deprecated their old Helm chart base (`brewbase-chart:v1`) and replaced it with a new one that passed Kyverno policies. The process: 90-day notice, automated PR created for every service using `v1`, office hours for migration support, cutoff date enforced (CI failed for services still on `v1` after the cutoff). Migration completion: 100% by cutoff. No manual escalations.

## 7. Technical demonstration

```python
# journey_map_analyzer.py — analyze developer journey data to find top friction points

import json
from dataclasses import dataclass
from typing import List

@dataclass
class JourneyStep:
    name: str
    owner: str          # developer, ops-ticket, platform
    duration_hours: float
    frequency_per_quarter: int  # how often teams do this step
    friction_score: int  # 1-5

BREWBASE_JOURNEY = [
    JourneyStep("Create Git repository", "developer", 0.2, 12, 1),
    JourneyStep("Write Dockerfile", "developer", 0.5, 12, 2),
    JourneyStep("Set up CI pipeline", "ops-ticket", 40, 4, 5),  # 5 day wait × 4 new services/quarter
    JourneyStep("Write Helm chart", "developer", 2.5, 12, 4),
    JourneyStep("Request Kubernetes namespace", "ops-ticket", 24, 8, 5),
    JourneyStep("Configure RBAC", "ops-ticket", 8, 8, 4),
    JourneyStep("Configure monitoring", "developer", 2, 12, 3),
    JourneyStep("Request database", "ops-ticket", 32, 6, 5),
    JourneyStep("Configure secrets", "developer", 1, 12, 3),
    JourneyStep("Deploy to production", "developer", 2, 24, 2),
]

def friction_impact(step: JourneyStep) -> float:
    return step.duration_hours * step.frequency_per_quarter * step.friction_score

def analyze_journey(steps: List[JourneyStep]):
    scored = sorted(steps, key=friction_impact, reverse=True)
    total = sum(friction_impact(s) for s in steps)
    ticket_hours = sum(s.duration_hours * s.frequency_per_quarter
                       for s in steps if s.owner == "ops-ticket")
    dev_hours = sum(s.duration_hours * s.frequency_per_quarter
                    for s in steps if s.owner == "developer")

    print("=== Developer Journey Analysis ===")
    print(f"\nQuarterly hours: {sum(s.duration_hours * s.frequency_per_quarter for s in steps):.0f}h total")
    print(f"  Developer time: {dev_hours:.0f}h")
    print(f"  Ops-ticket wait: {ticket_hours:.0f}h")
    print(f"\nTop 5 friction points (impact = hours × frequency × friction):")
    for i, s in enumerate(scored[:5], 1):
        impact = friction_impact(s)
        print(f"  {i}. [{s.owner}] {s.name}: {impact:.0f} impact ({100*impact/total:.0f}% of total)")

if __name__ == "__main__":
    analyze_journey(BREWBASE_JOURNEY)
```

## 8. Hands-on lab

**Lab C23-LAB03: A product brief for the Brewbase platform**

Using the provided interview transcripts and pipeline data from three Brewbase teams, map the journey from idea to production, identify the top five friction points, and write a one-page product brief and a two-quarter roadmap.

**Success criteria:**
- Journey map with ≥10 steps, each with owner, duration, and friction score
- Top 5 friction points ranked by `duration × frequency × friction_score`
- Product brief includes: 2 personas, 5 friction points, 3 proposed capabilities, 4 success metrics with baselines
- Roadmap: 2 quarters, each with 2–3 deliverables tied to friction points

The brief is reused in later modules and assessed in C23-SV4.

## 9. Common mistakes and troubleshooting

| Mistake | Consequence | Fix |
|---|---|---|
| Product brief written without user research | Built the wrong thing; low adoption | Run ≥5 developer interviews before writing the brief |
| Success metrics without baselines | Cannot prove the platform helped; no accountability | Measure current state (lead time, ticket volume) before building |
| Roadmap only has new capabilities | Technical debt accumulates; existing users lose trust when capabilities degrade | Roadmap must include: new capabilities, adoption work, reliability, deprecation |

## 10. Best practices

1. **User research before design** — developer interviews and journey mapping must come before the first line of platform code; the brief documents what was found.
2. **Measure before and after** — establish baselines for lead time, ticket volume, and developer satisfaction before building; these become the impact report (C23-L22).
3. **Design the first experience** — the first time a developer uses a golden path must be frictionless; it sets the adoption trajectory.
4. **Write the deprecation policy before the first deprecation** — teams need advance notice, a migration path, and a hard cutoff; a deprecation without all three fails.
5. **Review the brief quarterly** — user needs change as the platform matures; the brief should be a living document, not a one-time artefact.

## 11. Knowledge check

1. The primary purpose of developer journey mapping is:
   a) To document the current deployment process for compliance
   b) To identify specific friction points (steps with high duration × frequency × friction) that the platform should eliminate, ranked by severity — before building anything
   c) To create a Gantt chart of the deployment process
   d) To satisfy the CNCF maturity model requirements

2. The platform adoption strategy of "voluntary adoption" is preferred over mandates because:
   a) Mandates are illegal in most organisations
   b) If the platform genuinely reduces friction (faster than the alternative), teams will choose it without being forced; a mandate without value produces resentful workarounds and undermines trust in the platform team
   c) Voluntary adoption requires less platform team time
   d) DORA research shows voluntary adoption is always faster

3. A platform product brief success metric must include:
   a) Lines of code written by the platform team
   b) A baseline (measured before the platform) and a target (the desired state after); without a baseline, you cannot prove the platform helped
   c) The number of developer portal logins per week
   d) The number of Backstage plugins installed

4. A deprecation campaign that runs indefinitely without a cutoff fails because:
   a) Teams prefer to stay on old versions
   b) Without a hard cutoff date, there is no urgency to migrate — the campaign does not complete; the old capability becomes permanent technical debt alongside the new one
   c) Automated migration PRs do not work without a cutoff
   d) The CNCF maturity model requires cutoff dates

**Answers:** 1-b, 2-b, 3-b, 4-b

## 12. Practical assignment

1. Run 3 developer interviews using the script from this lesson (with colleagues, friends in engineering, or a fictional Brewbase scenario). Produce a journey map with ≥8 steps. Rank the top 3 friction points by severity. What is the highest-friction capability the platform should build first?
2. Write a full platform product brief for Brewbase using the template from this lesson. Include: 2 personas (with jobs to be done), 5 friction points, 3 proposed capabilities, 4 success metrics with baselines, non-goals, and a 2-quarter roadmap.
3. Research how Spotify runs their internal platform (Backstage originated there). What is Spotify's adoption strategy for Backstage? How did they measure platform adoption? What was their first capability (the thinnest viable platform)? How does their approach differ from organisations that build Backstage as a compliance requirement?

## 13. Lesson summary

Running a platform as a product requires the same practices as any product: user research, personas, journey mapping, a product brief, success metrics, and a roadmap. Developer interviews and journey mapping surface the real friction points — not what the platform team assumes is friction. The product brief commits to specific problems, capabilities, and measurable success metrics with baselines. Voluntary adoption beats mandates: build something that is faster than the alternative. The roadmap must include not just new capabilities but adoption work, reliability, and deprecation with a hard cutoff. The brief from this lesson drives the remaining modules of C23.

## 14. Further learning

- [Jobs to be done (Clayton Christensen)](https://hbr.org/2016/09/know-your-customers-jobs-to-be-done) — framework for understanding user needs
- [Developer experience: what is it and why should you care? (Nicole Forsgren)](https://queue.acm.org/detail.cfm?id=3595878) — ACM Queue paper
- [Backstage user research (Spotify)](https://engineering.atspotify.com/2021/03/how-we-use-backstage-at-spotify/) — case study
- [CNCF platform maturity model](https://tag-app-delivery.cncf.io/whitepapers/platform-eng-maturity-model/) — structured assessment
