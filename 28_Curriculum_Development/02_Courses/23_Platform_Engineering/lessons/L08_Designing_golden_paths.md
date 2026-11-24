---
id: C23-L08
title: "Designing golden paths"
course: C23
module: C23-M3
lesson_number: 8
status: draft
validated_on: null
level: specialist
type: mixed
estimated_minutes: 120
---

## 1. Lesson introduction

A golden path is not a template — it is a curated set of decisions about how to build and operate a service. This lesson teaches how to specify the contents and boundaries of a golden path before writing a single template, including how escape hatches work and how existing services stay up to date as the path evolves.

## 2. Prerequisites

- C23-L03: Running the platform as a product

## 3. Learning objectives

By the end of this lesson you will be able to:

1. Define the contents and boundaries of a golden path for a new service
2. Design escape hatches and explain how teams leave the path without losing support
3. Plan template versioning and how existing services receive improvements after creation
4. Evaluate a golden path against cognitive load, security, and operability criteria

## 4. Conceptual explanation

### What is a golden path?

A golden path is the opinionated, curated way to build and deploy a service. It answers all the questions a developer would otherwise need to research:

- What does the Dockerfile look like?
- What CI pipeline runs on every commit?
- How is the Helm chart structured?
- How is the service registered in the catalog?
- How does it get deployed to Kubernetes?
- What monitoring, alerting, and SLO defaults are in place?
- What security scans run?

A team that follows the golden path gets all of these defaults for free — without reading docs, opening tickets, or reinventing decisions.

### Path contents for a Brewbase Node.js service

```
Golden path output (from one template run):
├── src/
│   └── index.js          # Minimal Node.js service skeleton
├── Dockerfile            # Multi-stage, non-root, pinned base image
├── .dockerignore
├── package.json          # With health check endpoint
├── .forgejo/
│   └── workflows/
│       └── ci.yaml       # Build, test, security scan, push image
├── helm/
│   └── brewbase-service/
│       ├── Chart.yaml    # Versioned chart
│       ├── values.yaml   # Default resource limits, probes, security context
│       └── templates/
│           ├── deployment.yaml
│           ├── service.yaml
│           ├── servicemonitor.yaml   # Prometheus scraping
│           ├── grafana-dashboard.yaml # ConfigMap with dashboard JSON
│           └── httproute.yaml        # Gateway API route
├── gitops/
│   └── dev/
│       └── brewbase-new-service.yaml # Argo CD Application
├── catalog-info.yaml     # Backstage catalog descriptor
└── docs/
    ├── mkdocs.yml
    └── index.md          # Documentation skeleton
```

This is the full opinionated output of one template run. A developer gets all of this in 15 minutes without understanding any of the underlying technology.

### Defaults vs. choices

| Decision | Is it a default or a choice? | Why |
|---|---|---|
| Non-root container user | Default (not negotiable) | Security policy requires it |
| Resource limits | Default (can be overridden in values.yaml) | Teams can tune for their workload |
| Helm chart structure | Default (must follow platform conventions) | Scorecard and policies depend on it |
| Programming language | Choice (the template creates different skeletons) | Different teams use different languages |
| PostgreSQL vs. Redis | Choice (request via platform API) | Different services have different data needs |

### Escape hatches

An escape hatch is an explicit, supported way to deviate from the golden path for a specific need. Without escape hatches, teams work around the path by ignoring it entirely.

**Example escape hatches:**

| Escape hatch | Trigger | Support level |
|---|---|---|
| Custom Dockerfile | Service needs a non-standard base image (e.g., GPU image) | Full support (platform team reviews Dockerfile) |
| Custom CI pipeline | Service needs a build step not in the standard pipeline | Full support (platform team provides a reusable action) |
| Custom Helm chart | Service has complex multi-container requirements | Reduced support (team owns chart; platform reviews security context) |
| Off-path deployment | Service deploys to a managed service (not Kubernetes) | No self-service; team opens a support request |

The key: document which paths have full platform support, which have reduced support, and which have none. Teams can still build off-path services — they just take on more operational work.

### Day-2 problem: template drift

When a template is updated (new security policy, new chart defaults, updated base image), services created with the old template do not automatically update. This is the **day-2 problem** (day 1: create the service; day 2: keep it current).

**Approaches:**

1. **Renovate presets**: Configure Renovate to open PRs for base image updates, chart version bumps, and dependency updates in all services created from the template.
2. **Shared CI workflows**: Store the CI workflow as a reusable Forgejo Action (`uses: brewbase-platform/actions/build-and-push@v2`). Updating the action updates all services that use it without touching their workflow files.
3. **Template update tools**: Tools like `@backstage/plugin-scaffolder-backend-module-git-providers` can open PRs across repositories to apply template updates (experimental).
4. **Scorecard**: Track which services are on the current chart version; deprecate old versions with a migration campaign (C23-L23).

**Recommended approach for Brewbase:** Shared CI workflow (reusable action) for the CI pipeline. Renovate for base image and dependency updates. Scorecard for chart version compliance.

### Golden path review checklist

Before publishing a golden path, evaluate against:

| Criterion | Check |
|---|---|
| **Cognitive load** | Can a new engineer use the template without reading platform docs? |
| **Security** | Does the default Dockerfile run as non-root? Do resources have limits? Does the chart pass Kyverno policies? |
| **Operability** | Does the service have health checks, readiness probes, and a ServiceMonitor? |
| **Day-2** | Is there a Renovate preset? Is the CI workflow reusable? |
| **Escape hatches** | Are ≥2 escape hatches documented with support levels? |
| **Template output size** | Does the template output overwhelm with files the team will never use? (> 20 files = too many) |

## 5. Architecture and working principles

```mermaid
graph TD
    SPEC["Golden path specification\n(contents, defaults, escapes)"]
    REVIEW["Review checklist\n(cognitive load, security, ops)"]
    TEMPLATE["Backstage template\n(C23-L09)"]
    OUTPUT["Generated service\n(repo, CI, chart, catalog, docs)"]
    DAY2["Day-2 tools\n(Renovate, shared CI workflow)"]
    SCORECARD["Scorecard\n(chart version compliance)"]

    SPEC --> REVIEW --> TEMPLATE --> OUTPUT --> DAY2 & SCORECARD

    style SPEC fill:#1565c0,color:#fff
    style TEMPLATE fill:#34a853,color:#fff
```

## 6. Real-world engineering examples

**The 23-file template:** A platform team created a template that generated 23 files. Developers were overwhelmed. They couldn't tell which files were important and which were boilerplate. Adoption: 30% in 6 months. After redesign: template generated 11 files, the rest were owned by the platform (reusable CI action, shared chart library). Adoption: 85% in 3 months.

**The escape hatch that became the standard:** A team needed GPU support in their container. The platform team built the escape hatch: a GPU base image variant. Within 3 months, 4 other teams requested the same escape hatch. The platform team promoted it to a first-class path variant: the template now asks "does your service need GPU?" at creation time.

**The chart drift that caused an incident:** 6 months after a golden path was launched, 8 services were still on chart `v0.1` which lacked readiness probes. During a deployment, one of these services was considered ready by Kubernetes (no readiness probe → immediately ready) but was still initialising. Load was sent to it, causing errors. If the scorecard had tracked chart version compliance, the drift would have been caught before the incident.

## 7. Technical demonstration

```python
# golden_path_spec.py — golden path specification as code

from dataclasses import dataclass, field
from typing import List, Optional

@dataclass
class EscapeHatch:
    name: str
    trigger: str
    support_level: str  # "full", "reduced", "none"
    documentation_url: str

@dataclass
class GoldenPathSpec:
    name: str
    service_type: str  # "nodejs-api", "python-worker", "go-api"
    generated_files: List[str]
    defaults: dict
    choices: List[str]
    escape_hatches: List[EscapeHatch]
    day2_tools: List[str]

BREWBASE_NODEJS_PATH = GoldenPathSpec(
    name="Brewbase Node.js API service",
    service_type="nodejs-api",
    generated_files=[
        "src/index.js",
        "Dockerfile",
        ".dockerignore",
        "package.json",
        ".forgejo/workflows/ci.yaml",
        "helm/brewbase-service/Chart.yaml",
        "helm/brewbase-service/values.yaml",
        "helm/brewbase-service/templates/",
        "gitops/dev/app.yaml",
        "catalog-info.yaml",
        "docs/mkdocs.yml",
        "docs/index.md",
    ],
    defaults={
        "base_image": "node:22-alpine3.20",
        "non_root_user": True,
        "resource_limits": {"cpu": "200m", "memory": "256Mi"},
        "readiness_probe": "/health",
        "metrics_endpoint": "/metrics",
    },
    choices=[
        "service_name",
        "owner_team",
        "namespace",
    ],
    escape_hatches=[
        EscapeHatch(
            "custom-dockerfile",
            "Non-standard base image (GPU, proprietary runtime)",
            "full",
            "https://platform.brewbase.internal/docs/escape-hatches/custom-dockerfile"
        ),
        EscapeHatch(
            "custom-ci",
            "Build step not in standard pipeline (native compilation, etc.)",
            "full",
            "https://platform.brewbase.internal/docs/escape-hatches/custom-ci"
        ),
        EscapeHatch(
            "custom-chart",
            "Multi-container workload, init containers, complex networking",
            "reduced",
            "https://platform.brewbase.internal/docs/escape-hatches/custom-chart"
        ),
    ],
    day2_tools=[
        "Renovate (base image updates, npm dependency bumps)",
        "Shared CI workflow: brewbase-platform/actions/build-and-push@v2",
        "Scorecard: chart version compliance tracked quarterly",
    ]
)

def review_golden_path(spec: GoldenPathSpec):
    print(f"=== Golden Path Review: {spec.name} ===")
    print(f"Files generated: {len(spec.generated_files)}")
    if len(spec.generated_files) > 15:
        print("  WARNING: Too many files; consider reducing to core files only")
    print(f"Escape hatches: {len(spec.escape_hatches)}")
    print(f"Day-2 tools: {len(spec.day2_tools)}")
    for hatch in spec.escape_hatches:
        print(f"  Hatch: {hatch.name} → support: {hatch.support_level}")
    print(f"Non-root default: {spec.defaults.get('non_root_user')}")
    print(f"Resource limits: {spec.defaults.get('resource_limits')}")

review_golden_path(BREWBASE_NODEJS_PATH)
```

## 8. Hands-on lab

**Lab C23-LAB08: A golden-path specification for Brewbase services**

Write the golden-path specification for a new Node.js Brewbase service: the files and resources it creates, defaults, escape hatches, and update strategy. Review against the checklist.

**Success criteria:**
- Specification lists ≤15 generated files with justification for each
- ≥2 non-negotiable defaults (non-root user, resource limits) documented with rationale
- ≥2 escape hatches with support level documented
- Day-2 update strategy covers: base image, CI workflow, chart version
- Specification passes the golden path review checklist

## 9. Common mistakes and troubleshooting

| Mistake | Consequence | Fix |
|---|---|---|
| Template generates too many files | Developers are overwhelmed; adoption drops | Reduce to ≤15 files; move reusable logic to shared platform assets |
| No escape hatches documented | Teams work around the entire path when they hit one edge case | Write escape hatches for the top 3 most likely deviation reasons |
| No day-2 plan for existing services | Services drift from the golden path; scorecard shows non-compliance | Add Renovate and shared CI workflow from day one |

## 10. Best practices

1. **Specify before implementing** — write the golden path spec and get user feedback before writing the Backstage template; it is cheaper to change a spec than a template.
2. **Fewer files is better** — aim for ≤15 generated files; extract reusable logic to shared platform assets (reusable CI action, shared Helm library chart).
3. **Document escape hatches** — teams will deviate; make deviation explicit, documented, and supported at the right level.
4. **Plan day-2 from day one** — shared CI workflow and Renovate presets before the first service is created.
5. **Test with real developers** — before publishing, have 2–3 non-platform engineers use the template; observe where they get confused.

## 11. Knowledge check

1. The day-2 problem in golden paths refers to:
   a) The second day after a service is created, when deployment issues occur
   b) The challenge of keeping services that were created from an old template version up to date as the golden path evolves — a service created 6 months ago has an outdated Dockerfile, CI workflow, or chart unless a day-2 update mechanism exists
   c) The two-day lead time for infrastructure provisioning
   d) The second version of the Backstage software template

2. An escape hatch in a golden path design:
   a) Removes a service from platform support permanently
   b) Is an explicitly documented, supported way to deviate from the path for a specific legitimate reason (custom base image, complex networking) — with a clear support level so teams know what help they can expect
   c) Is a workaround that teams use when the template fails
   d) Is only available to teams with platform team approval

3. The recommended number of files a golden path template should generate is:
   a) As many as needed to cover all edge cases
   b) ≤15 files — enough to get a service production-ready, with reusable logic extracted to shared platform assets; too many files overwhelm developers and reduce adoption
   c) Exactly 7 files (the minimum viable service)
   d) The same number as the existing hand-crafted service structure

4. Shared CI workflow (reusable Forgejo Actions) solves the day-2 problem for CI because:
   a) The platform team runs the CI on behalf of all services
   b) All services reference the shared action by version (`uses: platform/actions/ci@v2`); when the platform team updates the action, all services get the update without touching their workflow files
   c) Shared CI workflows automatically update `package.json` dependencies
   d) Forgejo Actions support automated PR creation for workflow updates

**Answers:** 1-b, 2-b, 3-b, 4-b

## 12. Practical assignment

1. Write the complete golden path specification for a Brewbase Python worker service (not a web API — a background worker that processes queue messages). Include: generated files, defaults (base image, resource limits, logging configuration), choices (service name, queue endpoint), escape hatches (custom Python dependencies, different queue type), and day-2 update strategy.
2. Compare two golden path designs: (a) one template that generates everything including monitoring, security scans, and GitOps registration; (b) separate templates for "create service skeleton" and "configure monitoring" and "register in GitOps." What are the trade-offs? Which produces lower cognitive load for a developer creating their first service? Which is easier to maintain for the platform team?
3. Research how Spotify manages template drift at scale. Backstage originated at Spotify with hundreds of services. How do they keep services aligned with the latest golden path? Do they use Renovate, shared CI workflows, or something else? What is their deprecation policy for old templates?

## 13. Lesson summary

A golden path is a specification before it is a template: the files it creates, the defaults it enforces, the choices it offers, and the escape hatches it documents. The golden path review checklist ensures the path is opinionated on security (non-root, resource limits, security scanning), operable (health checks, metrics, SLO stub), and sustainable (day-2 tools, Renovate, shared CI workflow). Template drift is the highest long-term risk — services created 6 months ago drift from the current path unless day-2 update mechanisms are in place from day one. Fewer generated files, more shared platform assets: aim for ≤15 generated files.

## 14. Further learning

- [Spotify engineering culture: golden paths](https://engineering.atspotify.com/2020/08/how-we-use-golden-paths-to-solve-fragmentation-in-our-software-ecosystem/) — original blog post
- [Platform engineering golden paths (CNCF)](https://tag-app-delivery.cncf.io/whitepapers/platforms/#golden-paths) — white paper reference
- [Score specification](https://score.dev/) — workload specification as an alternative golden path abstraction
