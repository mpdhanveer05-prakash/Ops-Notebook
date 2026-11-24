---
id: C20-L02
title: "Architecture patterns and decision records"
course: C20
module: C20-M1
lesson_number: 2
status: draft
validated_on: null
level: specialist
type: mixed
estimated_minutes: 150
---

## 1. Lesson introduction

Knowing why multi-cloud might be justified is not enough — you also need to know which architectural pattern to apply and how to document your reasoning so the team and future engineers understand the decision. This lesson surveys the main multi-cloud and hybrid architecture patterns, provides a structured way to evaluate each with well-architected pillars, and teaches the architecture decision record (ADR) format used throughout C20. The lesson ends with a lab: a Brewbase expansion scenario where you must apply the decision framework and write an ADR with a recommendation.

## 2. Prerequisites

- C20-L01: Multi-cloud definitions and the decision framework

## 3. Learning objectives

By the end of this lesson you will be able to:

1. Compare multi-cloud patterns (workload partitioning, primary plus recovery provider, cloud bursting, hybrid edge, SaaS deployed into many clouds)
2. Evaluate a pattern with well-architected pillars and a cost and skills model
3. Write an architecture decision record recommending a pattern for a Brewbase expansion scenario
4. Justify a single-cloud answer when the evidence supports it

## 4. Conceptual explanation

### The five multi-cloud and hybrid patterns

| Pattern | Description | When to use |
|---|---|---|
| **Workload partitioning** | Different workloads run on different clouds based on capability or regulation | Analytics best on Cloud A, transactional on Cloud B; data residency requires separation |
| **Primary plus recovery provider** | All workloads run on Cloud A; Cloud B is a standby for disaster recovery only | Low RTO/RPO required; Cloud A outage is a credible risk |
| **Cloud bursting** | Baseline on Cloud A (or on-premises); overflow to Cloud B during peak demand | Workloads have predictable, rare, very large peaks that cannot be handled by autoscaling alone |
| **Hybrid edge** | Latency-sensitive or data-sovereign processing on-premises or in distributed cloud; heavy compute in cloud | Retail stores, industrial sites, regulated data that must not leave a location |
| **SaaS deployed into customers' clouds** | A product vendor deploys their SaaS into the customer's cloud account or private cloud | Enterprise SaaS sold to customers who require data sovereignty or control |

**Cloud bursting in practice:** Theoretically attractive; rarely implemented successfully. Prerequisites: identical application configuration on both clouds, shared state management (databases, queues), network connectivity with sub-second latency, and a load-balancer that can route to either cloud. Most organisations find it cheaper to right-size autoscaling on a single cloud.

### Well-architected evaluation across providers

Each major provider publishes a well-architected framework. The five pillars (operational excellence, security, reliability, performance efficiency, cost optimisation) are common to all three. For multi-cloud evaluation, two additional pillars matter:

- **Portability** — how much of the workload can move without re-engineering?
- **Operational complexity** — what does the runbook look like when an incident spans providers?

**Evaluation checklist for a pattern:**
1. Which provider owns each workload?
2. Which shared dependencies remain? (IDP, DNS, CI/CD, CDN, certificate authority)
3. What is the operational complexity during an incident?
4. What is the full 3-year TCO?
5. What is the exit plan from this design?

### Control plane and data plane placement

A common failure mode in multi-cloud designs: the control plane (Kubernetes API server, CI/CD, identity provider, DNS) is on Cloud A, while data plane workloads run on Cloud B. When Cloud A fails, the data plane on Cloud B cannot be managed. The rule: **control planes must be as distributed as the data planes they manage, or operations must be designed to continue without the control plane during a primary outage.**

### Architecture decision records (ADRs)

An ADR is a short, structured document that captures a significant architectural decision. The format used in this course:

```markdown
# ADR-NNN: [Short decision title]

**Date:** YYYY-MM-DD
**Status:** Proposed | Accepted | Deprecated | Superseded by ADR-NNN

## Context
[What is the problem or opportunity? What are the constraints?]

## Decision
[What was decided? State it in one sentence.]

## Pattern chosen
[Which of the five patterns applies?]

## Drivers
[Which of the legitimate drivers (regulation, acquisition, capability gap, exit plan) apply?]

## Options considered

| Option | Cost | Complexity | Risk |
|---|---|---|---|
| [A] | ... | ... | ... |
| [B] | ... | ... | ... |

## Consequences

**Positive:**
- [What becomes easier?]

**Negative:**
- [What becomes harder or more expensive?]

## Shared dependencies that remain
- [List every dependency that is not distributed]

## Exit plan
[How would you undo this decision? Estimated effort?]
```

## 5. Architecture and working principles

```mermaid
%% Multi-cloud architecture patterns compared
graph TD
    subgraph "Pattern 1: Workload partitioning"
        WP_A[Cloud A\nOrders / web\nEU data]
        WP_B[Cloud B\nML / analytics\nGlobal]
    end

    subgraph "Pattern 2: Primary + recovery"
        PR_A[Cloud A ACTIVE\nAll workloads]
        PR_B[Cloud B STANDBY\nData replica\nIdle compute]
        PR_A -.->|async replication| PR_B
    end

    subgraph "Pattern 3: Cloud bursting"
        CB_A[Cloud A BASELINE\nAutoscaling group]
        CB_B[Cloud B BURST\nActivated at peak]
        GLB[Global LB] --> CB_A
        GLB -.->|at capacity| CB_B
    end

    subgraph "Pattern 4: Hybrid edge"
        HE_OP[On-premises / edge\nSensitive data processing]
        HE_C[Cloud\nHeavy compute / analytics]
        HE_OP <-->|low latency| HE_C
    end

    style WP_A fill:#4285f4,color:#fff
    style WP_B fill:#ea4335,color:#fff
    style PR_A fill:#34a853,color:#fff
    style PR_B fill:#fbbc04
```

## 6. Real-world engineering examples

**The acquisition ADR:** When a European logistics company (from L01) acquired a competitor on Azure, the architecture team wrote ADR-001: "Operate two cloud environments during the 24-month migration." The ADR clearly stated the driver (acquisition in progress), the pattern (primary plus recovery, temporarily dual active during migration), the shared dependencies that remained (Okta IDP on neither cloud, shared CloudFlare DNS), and the exit plan (consolidate to AWS by month 24). Three engineers who joined after the acquisition understood the multi-cloud setup in one day by reading the ADR, rather than reconstructing it from Terraform state.

**The rejected cloud bursting ADR:** A retail company proposed cloud bursting to handle Black Friday traffic. The architecture team wrote the ADR — and rejected the proposal in it. The documented reasons: burst traffic at 10:00 AM lasts 4 hours; EKS autoscaling to 10× baseline takes 8 minutes; a Spot Fleet can be provisioned in 3 minutes; cloud bursting requires a network overlay across AWS and Azure adding 12ms latency to all requests during the burst. The single-cloud autoscaling option was faster, cheaper, and simpler. The ADR justified the decision to stakeholders who had seen a competitor announce "multi-cloud agility."

**The control plane failure:** A fintech deployed transaction processing on GKE but kept the GitHub Actions CI and ArgoCD on AWS. During a targeted DDoS on the AWS control plane (not a provider outage — the customer's own AWS account was targeted), ArgoCD could not deploy. The GKE workloads continued serving, but no new code could be deployed for 3 hours. The lesson became a new ADR: control planes must be distributed or operable without the primary control plane during an incident.

## 7. Technical demonstration

This lesson is primarily a design and documentation exercise. The key deliverable is an ADR. The technical implementation begins in L03.

**ADR template walkthrough for Brewbase's India expansion:**

```markdown
# ADR-001: Brewbase India — data residency architecture

**Date:** 2026-11-24
**Status:** Proposed

## Context
Brewbase has signed a contract with an Indian enterprise customer requiring personal
data to be stored and processed in India under the DPDP Act 2023. The current 
estate uses a single AWS provider in eu-west-1 (Ireland). AWS has regions in 
ap-south-1 (Mumbai) and ap-south-2 (Hyderabad).

## Decision
Extend Brewbase to AWS ap-south-1 (Mumbai) for Indian customer data, remaining 
single-cloud. Do not add a second cloud provider.

## Pattern chosen
Single-cloud multi-region (not multi-cloud).

## Drivers
Regulation (DPDP Act 2023) — resolved by an AWS India region.

## Options considered

| Option | Cloud bill (3yr) | Complexity | Risk |
|---|---|---|---|
| AWS eu-west-1 + ap-south-1 (chosen) | $X | Low — same provider, existing skills | Contract breach if not complete before go-live |
| AWS eu-west-1 + Google Cloud Mumbai | $X × 1.4 | High — two control planes, two IAM systems | Egress cost, 2× operational overhead |
| On-premises India data centre | $X × 2.2 | Very high | Capital cost, 12-month lead time |

## Consequences

**Positive:**
- No new provider skills required
- Existing Terraform modules reused with region override
- Single IAM and observability stack
- Egress within AWS (inter-region) rather than cross-provider

**Negative:**
- Data must be partitioned by customer region at the application layer
- Cross-region latency for India customer accessing EU analytics (~180ms)

## Shared dependencies that remain
- Route 53 (global DNS) — AWS single-cloud; not a residency risk
- Okta IDP — not provider-bound; acceptable
- PagerDuty alerting — not provider-bound; acceptable

## Exit plan
Migrate Indian customer data to another provider's India region. Effort: 3 months
(primarily data migration; application code is already region-parameterised).
```

## 8. Hands-on lab

See [labs/LAB02_Should_Brewbase_go_multi_cloud/README.md](../labs/LAB02_Should_Brewbase_go_multi_cloud/README.md).

**Scenario:** Brewbase wins two new contracts simultaneously. Contract A: an Indian enterprise customer requiring personal data in India (AWS has ap-south-1). Contract B: an EU franchise requiring EU data residency for all EU customers (AWS has eu-west-1 and eu-central-1). The board asks whether this requires multi-cloud.

**Task:** Using the decision framework and ADR template, evaluate three options: (1) AWS multi-region only, (2) AWS + Google Cloud for India, (3) AWS + Azure for EU. Write an ADR recommending one option with cost, risk, and an exit plan.

**Success criteria:**
- ADR has all eight sections completed
- Driver is correctly classified
- Shared dependencies identified
- A single-cloud multi-region option is considered (and accepted or rejected with reasoning)
- Cost model includes at least cloud bill, one skills line item, and egress estimate

## 9. Common mistakes

| Mistake | Consequence | Correction |
|---|---|---|
| ADR written to justify a decision already made | Decision not revisited when evidence changes | Write the ADR before the decision; include the strongest argument against your recommendation |
| Pattern chosen without exit plan | Locked in by complexity, not by necessity | Every ADR must include an exit plan with an effort estimate |
| Control plane not included in dependency mapping | Control plane outage prevents managing data plane | Explicitly list every control plane component and its cloud |
| Cloud bursting chosen before autoscaling analysis | Architecture complexity without benefit | Show that autoscaling (single-cloud) cannot meet the need before choosing bursting |

## 10. Best practices

1. **Write the ADR before provisioning anything** — the decision is cheaper to change on paper than in Terraform state.
2. **Include the strongest argument against your recommendation** — if you cannot state the opposing case, you have not understood the decision.
3. **Assign an owner and review date to every ADR** — the decision context changes; an ADR with no review date becomes stale and misleads future engineers.
4. **Use ADRs to explain "why we chose single-cloud"** — the decision to stay on one provider is as important to document as the decision to go multi-cloud; it explains deliberate choice rather than inaction.
5. **Keep ADRs short** — an ADR longer than one page is a design document; they serve different purposes.

## 11. Knowledge check

1. Cloud bursting (using a second cloud for overflow capacity) is rare in practice because:
   a) Cloud providers prohibit it in their terms of service
   b) It requires identical configuration on both clouds, shared state management, and sub-second cross-cloud latency — rarely achievable
   c) It is only available to enterprise customers
   d) Autoscaling on a single cloud is always slower

2. The "control plane and data plane placement" consideration in multi-cloud means:
   a) Data processing should always be on the primary cloud
   b) The control plane (CI/CD, IDP, Kubernetes API) must be as distributed as the data plane, or operations must continue without it during a primary failure
   c) Control planes should always be on the cheapest cloud
   d) Data planes should be on the cloud with the highest bandwidth

3. An architecture decision record (ADR) must include:
   a) Implementation code and Terraform modules
   b) Context, decision, options considered, consequences, shared dependencies, and exit plan
   c) Only the chosen option, to avoid confusion
   d) A cost breakdown at the resource level

4. For the Brewbase India expansion scenario, the recommended pattern was:
   a) Workload partitioning across AWS and Google Cloud
   b) Single-cloud multi-region (AWS India region)
   c) Cloud bursting to Google Cloud during peak hours
   d) Hybrid edge with an on-premises data centre in India

**Answers:** 1-b, 2-b, 3-b, 4-b

## 12. Practical assignment

1. Write an ADR for the following scenario: Brewbase's CI/CD pipeline runs on GitHub Actions. The VP of Engineering proposes moving it to AWS CodePipeline for "single-cloud simplicity." Write an ADR evaluating both options and recommending one.
2. Find an example of a public ADR from an open-source project (e.g., the Kubernetes decision records at github.com/kubernetes/enhancements). Identify: the driver, the pattern, the strongest argument against the chosen option, and whether an exit plan was included.
3. For each of the five patterns in this lesson, identify one real company or system that uses it (from public case studies or your own knowledge). For each, state the driver and whether a single-cloud alternative would have met the need.

## 13. Lesson summary

The five multi-cloud and hybrid patterns are: workload partitioning, primary plus recovery, cloud bursting, hybrid edge, and SaaS deployed into customers' clouds. Cloud bursting is theoretically attractive but rarely worth its prerequisites; evaluate single-cloud autoscaling first. Control planes must be as distributed as the data planes they manage. Architecture decision records document the context, options, decision, consequences, shared dependencies, and exit plan — they are as important for single-cloud decisions as for multi-cloud ones. A well-written ADR with the strongest opposing argument explicitly stated is the best defence against an ill-justified multi-cloud strategy.

## 14. Further learning

- [ADR GitHub project](https://github.com/joelparkerhenderson/architecture-decision-record) — ADR templates and examples
- [Thoughtworks Technology Radar](https://www.thoughtworks.com/radar) — current industry patterns and their adoption status
- [AWS Well-Architected Framework](https://docs.aws.amazon.com/wellarchitected/latest/framework/welcome.html) — reliability, security, cost optimisation pillars
- [Google Cloud Architecture Framework](https://cloud.google.com/architecture/framework) — multi-cloud and reliability guidance
- [Michael Nygard: Documenting Architecture Decisions](https://cognitect.com/blog/2011/11/15/documenting-architecture-decisions) — the original ADR blog post
