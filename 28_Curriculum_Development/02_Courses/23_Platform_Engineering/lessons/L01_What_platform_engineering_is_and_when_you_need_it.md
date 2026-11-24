---
id: C23-L01
title: "What platform engineering is and when you need it"
course: C23
module: C23-M1
lesson_number: 1
status: draft
validated_on: null
level: advanced
type: concept
estimated_minutes: 90
---

## 1. Lesson introduction

Platform engineering emerged from a specific problem: as organisations grew beyond a handful of services, the operational burden on application teams became unsustainable. This lesson establishes what an internal developer platform (IDP) actually is — not a portal, not a collection of shared tools — and when building one is the right investment versus organisational overhead.

## 2. Prerequisites

- C10-L05: Team organisation models in engineering
- C10-L08: Engineering maturity and capability assessment

## 3. Learning objectives

By the end of this lesson you will be able to:

1. Explain the cognitive-load and ticket-queue problems that IDPs address
2. Distinguish an IDP, a developer portal, and a collection of shared tools
3. Map the CNCF platform capability areas to tools a Brewbase platform would use
4. Evaluate whether an organisation of a given size and maturity should build a platform now

## 4. Conceptual explanation

### From "you build it, you run it" to cognitive overload

The "you build it, you run it" model (from Amazon and later Netflix) transferred operational responsibility to development teams. The intent was to increase reliability through ownership. The side effect: each development team now needed to understand Kubernetes, Helm, Terraform, CI pipelines, monitoring, security scanning, secrets management, and cost allocation — in addition to building the product.

For a 5-engineer team building one service, this is manageable. For a 50-engineer organisation with 10 services, every team duplicates the same operational knowledge, makes different decisions, and builds slightly different CI pipelines. This is the **cognitive load problem**.

**Ticket ops and the hidden queue:** Before IDPs, the alternative to self-service infrastructure was tickets to a central ops team. A team needing a new database opened a ticket; a team needing a new namespace opened a ticket. These tickets formed a queue — often invisible to the requester, often taking days or weeks. The queue was the **toil tax** on feature delivery. DORA research consistently shows that lead time for changes is inversely correlated with software delivery performance; ticket-based ops was a primary cause of long lead times in Indian IT services organisations.

### What is an internal developer platform?

An **internal developer platform (IDP)** is the layer between a development team's code and the infrastructure it runs on. It encapsulates operational decisions into self-service abstractions that teams can consume without understanding the underlying complexity.

| Concept | Definition | Example |
|---|---|---|
| **IDP** | The full capability layer: APIs, automation, golden paths, standards | Brewbase's platform (all of C23) |
| **Developer portal** | The user interface to the IDP: catalog, self-service templates, docs | Backstage (C23-L04 through L07) |
| **Shared tools** | A collection of tools that teams use, without encapsulation | "Everyone uses our Jenkins" |

A collection of shared tools is NOT an IDP. The key distinction: shared tools require teams to understand and operate them. An IDP abstracts the tool behind an API or workflow.

### CNCF platform capability areas

The CNCF has mapped the capabilities that a platform should offer:

| Capability area | What it provides | Brewbase example |
|---|---|---|
| **Provisioning** | Infrastructure on request (databases, caches, queues) | Crossplane BrewbaseDatabase API (C23-L13) |
| **APIs** | Self-service interfaces with declarative semantics | XRD for database, cache, namespace |
| **Golden paths** | Opinionated, curated workflows for common tasks | Service template → running service in 15 min (C23-L09) |
| **Observability** | Metrics, logs, traces, dashboards, alerts as defaults | ServiceMonitor + Grafana dashboard in every template |
| **Security** | Scanning, signing, policy enforcement, secrets rotation | Kyverno policies, Trivy scans in CI |
| **Artefacts** | Container and Helm chart registry, dependency proxy | OCI registry (Zot or Forgejo registry) |

The **thinnest viable platform** principle: start with the highest-friction capability (usually provisioning or golden paths), demonstrate value, then expand. Do not build all 6 capabilities before anyone uses the platform.

### Platform anti-patterns

| Anti-pattern | Symptom | Why it fails |
|---|---|---|
| **Rebranded ops team** | The platform team takes operational tickets; nothing changed | Tickets are the problem, not the team name |
| **Mandatory portal** | Teams are required to use Backstage to do anything | Mandates without value cause workarounds |
| **Abstraction for its own sake** | Every infrastructure request goes through 5 abstraction layers | Complexity exceeds the complexity it was meant to remove |
| **Build everything before shipping** | The team spends 12 months building before anyone uses it | No feedback loop; built the wrong thing |

### DORA and platform engineering evidence

Google's DORA research consistently shows that elite-performing organisations have:
- Low change lead time (<1 day for 43% of elites)
- High deployment frequency (multiple times per day)
- Low change failure rate (<5%)
- Fast mean time to restore (<1 hour)

Platform engineering directly accelerates change lead time (by removing self-service friction) and reduces change failure rate (by enforcing policy guardrails in golden paths). The 2023 DORA report introduced a **platform engineering** category: organisations with mature internal platforms outperformed those without on all four DORA metrics.

**Job market reality (India 2025):** Platform engineering is an emerging but fast-growing specialty. CNCF data shows platform-related titles represent 22.9% of cloud-native job postings in India — primarily at product companies and GCCs. Indian IT services companies are beginning to hire platform engineers to productise their internal tooling. Backstage appears in 0 Indian job postings (too new), but Kubernetes, Helm, ArgoCD, and Terraform skills are core to all platform roles.

**CNCF TAG change:** Platform Engineering work moved under TAG Developer Experience in 2025 (previously TAG App Delivery). This consolidates developer-facing platform tooling with developer experience tooling.

### When should an organisation build a platform?

A platform is worth building when:
1. You have ≥3 development teams duplicating operational work
2. Lead time for changes exceeds 1 week (ticket queue evidence)
3. ≥50% of teams experience the same operational problems independently
4. You can staff a dedicated platform team (minimum 2 engineers)

A platform is **not** worth building when:
- You have 1–2 development teams (direct collaboration is more efficient)
- The bottleneck is in product requirements, not operations
- You cannot staff a dedicated platform team

## 5. Architecture and working principles

```mermaid
graph TD
    DEV["Development team\n(builds features)"]
    IDP["Internal Developer Platform\n(golden paths, self-service, guardrails)"]
    INFRA["Infrastructure\n(Kubernetes, databases, cloud)"]
    PORTAL["Developer portal\n(Backstage UI)"]
    API["Platform APIs\n(Crossplane XRDs)"]
    PATHS["Golden paths\n(Backstage templates)"]
    OBS["Observability defaults\n(ServiceMonitor, dashboards)"]
    SEC["Security guardrails\n(Kyverno, Trivy)"]

    DEV --> PORTAL --> IDP
    IDP --> API & PATHS & OBS & SEC --> INFRA

    style IDP fill:#1565c0,color:#fff
    style PORTAL fill:#34a853,color:#fff
```

## 6. Real-world engineering examples

**Swiggy's platform team:** Swiggy (Bengaluru) built an internal platform that reduced onboarding time for a new microservice from 3 weeks (tickets + manual steps) to 2 days (self-service template). The platform team was 8 engineers supporting ~150 application engineers. The key metric: ticket volume to the ops team dropped 70% in 6 months after the platform launched.

**The GCC that rebranded its ops team:** A GCC's ops team was renamed "platform team" without changing their workflow. Teams still opened tickets for database provisioning, namespace creation, and certificate management. After 6 months, developer satisfaction surveys showed no improvement. Post-analysis: they had the name without the product. The fix required a team structure change (stream-aligned teams vs. ops team) and 6 months of building Crossplane APIs.

**The thinnest viable platform at a Bengaluru startup:** An 8-engineer startup team identified their highest-friction problem: every new service required 4–6 hours of CI/CD setup. They built a single Backstage software template that created a repository, CI pipeline, Helm chart, and Argo CD application in 15 minutes. Total platform team: 1 engineer, 3 weeks of work. Adoption: 100% within 2 months (voluntary). This is the thinnest viable platform — one golden path, enormous impact.

## 7. Technical demonstration

```bash
# Measure the current ticket queue (pre-platform baseline)
# This is the measurement step before building a platform

# Count infrastructure tickets in the last 30 days
# (From Jira, Linear, or GitHub Issues — query your tool)
# Example metric categories to measure:
#   new_namespace_requests
#   database_provisioning_requests
#   ci_pipeline_setup_requests
#   certificate_requests
#   secret_management_requests

# Measure average lead time per category:
#   created_at → resolved_at

# This baseline becomes the "before" for your platform impact report (C23-L22)

echo "Platform baseline metrics to collect:"
echo "  1. Ticket volume by category (last 90 days)"
echo "  2. Lead time per category (median + P90)"
echo "  3. Number of teams with identical CI pipeline configurations"
echo "  4. Time from code commit to first production deploy (new service)"
echo "  5. Number of teams using different Kubernetes base images"
echo ""
echo "These metrics define the problem your platform will solve."
echo "Without them, you cannot prove the platform helped (C23-L22)."
```

## 8. Hands-on lab

There is no technical lab for this lesson. The lab work is in C23-L03 (product brief).

**Reflection exercise:** Read the DORA 2023 report's platform engineering section (Further Learning). For your current organisation (or Brewbase), answer the 4 questions from the "when to build" section. Write a one-paragraph recommendation: should this organisation build a platform now? If yes, what is the highest-friction capability to start with?

## 9. Common mistakes and troubleshooting

| Mistake | Consequence | Fix |
|---|---|---|
| Treating a developer portal as an IDP | Teams have a catalog with no self-service; Backstage shows what exists but cannot change anything | Build the capabilities first (APIs, golden paths); the portal is a UI over them, not the platform |
| Measuring platform adoption by portal logins | A team can be forced to log in and hate it; logins measure compliance, not value | Measure ticket reduction, lead time improvement, and developer satisfaction surveys |
| Starting with the platform team's preferred technology | Built something teams do not need | Start with user research (C23-L03) to find actual friction |

## 10. Best practices

1. **Start with the highest-friction problem** — user research (interviews, ticket analysis) must come before building; the thinnest viable platform addresses one problem well.
2. **Voluntary adoption beats mandates** — the best evidence a platform adds value is that teams choose to use it; a mandate without value produces resentful workarounds.
3. **Measure before and after** — establish baseline metrics (lead time, ticket volume) before building; this becomes the impact report (C23-L22).
4. **Platform team staffing minimum** — 2 dedicated engineers for the thinnest viable platform; 4+ for a mature platform serving multiple teams.
5. **Treat the platform as a product** — it has a roadmap, personas, user research, and a support model (C23-L03); a platform without product thinking becomes a collection of tools.

## 11. Knowledge check

1. The key difference between an IDP and a collection of shared tools is:
   a) An IDP is built on Kubernetes; shared tools may use any technology
   b) An IDP abstracts operational complexity behind self-service APIs and workflows; shared tools require teams to understand and operate the tools themselves
   c) An IDP is built by a dedicated team; shared tools are built by development teams
   d) An IDP requires a developer portal; shared tools do not

2. The "ticket ops" problem is best described as:
   a) Too many tickets in the support queue for user-facing bugs
   b) Development teams waiting for a central ops team to provision infrastructure (databases, namespaces, CI pipelines) through a manual ticket process, adding days or weeks to lead time
   c) The overhead of tracking work in a ticket system
   d) The cost of running a central operations team

3. The thinnest viable platform principle recommends:
   a) Building all CNCF capability areas before launching the platform
   b) Starting with the single highest-friction capability (identified through user research), proving value, and expanding from there — not building everything before anyone uses it
   c) Using the simplest possible technology stack for the platform
   d) Keeping the platform team under 3 engineers to minimise overhead

4. A platform team should NOT build a platform when:
   a) The organisation has 3+ development teams
   b) The organisation has 1–2 development teams where direct collaboration is more efficient, or when the bottleneck is in product requirements rather than operational friction
   c) The organisation cannot afford Backstage licenses
   d) The organisation already uses Kubernetes

**Answers:** 1-b, 2-b, 3-b, 4-b

## 12. Practical assignment

1. Survey 3 development teams in your organisation (or use the Brewbase scenario): How long does it take to provision a new database? How long to set up CI for a new service? How many steps are manual? Produce a table of friction points, ranked by severity (time × frequency).
2. Read the CNCF Platform Engineering White Paper (Further Learning). Map each of the 6 CNCF capability areas to: (a) what currently provides it in your organisation, (b) whether it is self-service or ticket-based, (c) whether it is consistent across teams.
3. Research the difference between Backstage and alternatives (Port, Cortex, OpsLevel, Compass). What are the trade-offs of building on the open-source reference implementation (Backstage) versus a commercial platform? For a 20-engineer GCC team, which approach would you recommend and why?

## 13. Lesson summary

Platform engineering addresses cognitive overload and ticket-based operational friction by building an IDP — a self-service layer between development teams and infrastructure. An IDP is not a portal (that is the UI), not a collection of shared tools (which require teams to understand them), but a system of abstractions that encapsulate operational knowledge. The CNCF defines 6 capability areas: provisioning, APIs, golden paths, observability, security, artefacts. Build the thinnest viable platform first: address the highest-friction problem, prove value, expand. Measure before and after, make adoption voluntary, and treat the platform as a product with a roadmap and user research.

## 14. Further learning

- [CNCF Platform Engineering White Paper](https://tag-app-delivery.cncf.io/whitepapers/platforms/) — definitive reference
- [DORA 2023 State of DevOps Report](https://dora.dev/) — platform engineering section
- [Team Topologies book (Skelton & Pais)](https://teamtopologies.com/) — foundational text for platform team design
- [Backstage.io](https://backstage.io/) — the CNCF reference developer portal
