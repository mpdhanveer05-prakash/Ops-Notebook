---
id: C20-L01
title: "Why, and why not, multi-cloud and hybrid"
course: C20
module: C20-M1
lesson_number: 1
status: draft
validated_on: null
level: advanced
type: conceptual
estimated_minutes: 120
---

## 1. Lesson introduction

The word "multi-cloud" appears on most cloud job postings and in most architecture review documents. It is used to mean almost anything: two providers, an on-premises estate plus one cloud, Kubernetes on managed VMs, or simply "we have not been acquired by our cloud vendor." This lesson cuts through the marketing. By the end, you will be able to classify any real estate correctly, state whether multi-cloud is justified for a given organisation, and quote the hidden costs that proponents rarely mention. These are the foundation of every design and migration decision in C20.

## 2. Prerequisites

- C16-L27: Cloud economics and exit planning (or equivalent cloud fundamentals)
- C13-L01: Infrastructure as code concepts
- Strong working knowledge of one cloud provider (C17, C18, or C19)

## 3. Learning objectives

By the end of this lesson you will be able to:

1. Define multi-cloud, hybrid cloud, distributed cloud and sovereign cloud precisely and classify real estates
2. Separate legitimate drivers (regulation, acquisitions, data residency, capability gaps, exit planning) from weak ones
3. Quantify the hidden costs of multi-cloud: skills, tooling, egress, lowest-common-denominator design
4. Analyse public cloud outage postmortems to judge which failures multi-cloud would and would not have prevented

## 4. Conceptual explanation

### Precise definitions

| Term | Definition | Example |
|---|---|---|
| **Multi-cloud** | Workloads intentionally distributed across two or more public cloud providers, with operational accountability for each | Orders API on AWS, analytics on Google Cloud |
| **Hybrid cloud** | Public cloud connected to an on-premises or private cloud, treated as one estate | On-premises database + AWS compute |
| **Poly-cloud** | Consuming managed services from multiple providers without the full complexity of multi-cloud operations — usually a team decision, not an architectural one | GitHub Actions CI + Google Cloud Run + AWS S3 |
| **Distributed cloud** | A single cloud provider's infrastructure extended to on-premises or edge locations (AWS Outposts, Azure Stack HCI, Google Distributed Cloud) | AWS Outposts rack in a retail store |
| **Sovereign cloud** | Infrastructure architecturally isolated to meet data residency or regulatory requirements, may be run by a third party on a provider's technology | Azure for Operators in Germany |

Most real estates that claim to be multi-cloud are actually poly-cloud: GitHub + Cloudflare + one primary cloud is not multi-cloud.

### Legitimate drivers

| Driver | Why it is real | Brewbase example |
|---|---|---|
| **Regulatory / data residency** | An Indian DPDP or EU GDPR requirement that data not leave a jurisdiction where the primary provider lacks a region | Brewbase wins an Indian enterprise customer requiring data stored in India; primary provider has no India region |
| **Acquisitions** | An acquired company runs a different cloud; migration has a 2-year horizon | Brewbase acquires a competitor running Azure; immediate cutover is too risky |
| **Capability gaps** | A primary provider does not offer a specific service (e.g., a unique ML accelerator, a specific regulatory certification) | Primary cloud lacks a PCI DSS Level 1 managed HSM service |
| **Exit planning / negotiating leverage** | Demonstrated portability reduces lock-in and improves pricing negotiations | Running 20% of workloads on a second cloud as a credible threat and exit proof |
| **Survival architecture** | Critical systems must survive a full cloud provider outage | Financial market infrastructure required by regulation to be independent |

### Weak drivers (do not justify multi-cloud alone)

- "We want to avoid lock-in" — without a runnable second provider, this is not anti-lock-in; it is a plan to have lock-in later
- "Best-of-breed services" — legitimate but rarely worth full multi-cloud operational overhead; poly-cloud with well-defined APIs usually achieves the same at lower cost
- "We got a better discount on a second cloud" — usually dwarfed by the operational costs of running two clouds
- "The job posting says multi-cloud" — reflects aspirational wording, not operational reality

### The hidden costs

| Cost category | Description | Typical magnitude |
|---|---|---|
| **Skills** | Engineers proficient in two or more clouds cost more to hire and retain; certifications across providers multiply | 20–40% premium on cloud engineering salaries |
| **Tooling** | Terraform modules, monitoring, security scanners, IAM governance tools all need provider-specific paths | 1–3 additional FTE equivalent |
| **Egress** | Data moving between providers costs both for egress and for ingress (or processing) | $0.08–0.09/GB egress + receiving provider data transfer |
| **Lowest-common denominator** | Portable abstractions (Kubernetes, OpenTelemetry, PostgreSQL) prevent using the best managed service on each cloud | Reduced team velocity; higher operational burden for managed-by-you replacements |
| **Dual running** | During any transition, both environments run simultaneously | 1.5–2× cost for the transition period |
| **Support** | Two cloud support contracts; incidents that cross providers fall between support teams | Additional cost and incident response complexity |

### What multi-cloud would and would not prevent

Analysing the five largest cloud provider outages of 2021–2024 (AWS us-east-1 2021, Azure East US 2021, Google Cloud multi-region 2022, AWS us-east-1 routing 2023, Cloudflare global 2023):

| Shared dependency | Multi-cloud prevents? | Notes |
|---|---|---|
| Provider availability zone failure | Yes | Covered by any second provider or second region |
| Provider region failure | Yes | A second provider is equivalent to a second region |
| Provider global DNS failure (Route 53, Azure DNS) | Yes, if DNS is not on the same provider | But DNS itself may still be a single point of failure |
| Provider-specific software bug (control plane) | Partially | Only if workloads are actively running on the second provider |
| Shared BGP/internet peering failure | No | Affects all providers simultaneously |
| CDN / DDoS mitigation failure | No if CDN is shared | Multi-cloud with one Cloudflare is not resilient to Cloudflare failures |
| IAM / identity provider failure | No if IDP is on the same cloud | Workforce identity often shared even in multi-cloud designs |
| Third-party dependency (Stripe, Twilio) | No | Third-party failures hit all providers |

**Key insight:** Most real-world outages are either regional (solved by multi-region, not multi-cloud) or affect shared third-party dependencies (not solved by multi-cloud at all). Multi-cloud mainly protects against a full primary cloud provider outage — a rare event.

### Regulatory context

**EU Data Act (2024):** Requires cloud providers to allow customers to switch providers; mandates egress waivers for switching; prohibits technical lock-in. Providers must support data portability.

**India DPDP Act (2023):** Requires personal data of Indian citizens to be processed in India. Cloud providers with India regions: AWS (Mumbai, Hyderabad), Azure (Pune, Chennai), Google Cloud (Mumbai, Delhi). Providers without may force multi-cloud.

**Sector regulations:** Financial services regulators in multiple markets require operational resilience plans demonstrating the ability to exit a cloud provider within a defined time horizon.

## 5. Architecture and working principles

```mermaid
%% Multi-cloud and hybrid estate types
graph TD
    subgraph "Single cloud (most common)"
        SC_P[Primary cloud\nAll workloads]
    end

    subgraph "Poly-cloud (common)"
        PC_SaaS[SaaS: GitHub\nCloudflare\nStripe]
        PC_P[Primary cloud\nMost workloads]
        PC_SaaS -.->|API calls| PC_P
    end

    subgraph "Hybrid cloud"
        H_P[Primary cloud\nCompute / apps]
        H_OP[On-premises\nData / legacy]
        H_P <-->|VPN / Interconnect| H_OP
    end

    subgraph "Multi-cloud (intentional)"
        MC_A[Cloud A\nOrders / web]
        MC_B[Cloud B\nAnalytics / ML]
        MC_A <-->|Cross-cloud| MC_B
    end

    style SC_P fill:#34a853,color:#fff
    style PC_P fill:#4285f4,color:#fff
    style H_P fill:#4285f4,color:#fff
    style MC_A fill:#4285f4,color:#fff
    style MC_B fill:#ea4335,color:#fff
```

## 6. Real-world engineering examples

**The acquisition that forced multi-cloud:** A European logistics company acquired a competitor in 2022. The acquirer ran AWS; the acquired company ran Azure. Rather than immediately migrating 80 applications, the team inventoried all systems, identified which could retire, and planned a 24-month migration. During the transition, they operated both clouds. The cost was 60% higher than steady-state single-cloud — but significantly cheaper than a rushed migration. By month 18, all business-critical systems were consolidated to AWS.

**The India regulation surprise:** A UK SaaS company won its first Indian enterprise customer in 2024. The contract required personal data to be stored in India. Their primary cloud (AWS) had been using eu-west-1 (Ireland) for all data. They had two options: add an AWS ap-south-1 (Mumbai) region (single-cloud, regional expansion) or deploy the data tier to Google Cloud India (multi-cloud). They chose ap-south-1. The lesson: data residency requirements are almost always solved by adding a region on the same provider, not by adding a provider.

**The lowest-common-denominator trap:** A scale-up decided to be "cloud-agnostic" and refused to use any managed database service. They ran PostgreSQL on Kubernetes with Helm across AWS EKS and GKE. Within 18 months they had three full-time engineers maintaining the PostgreSQL operator, handling failover, monitoring replication, and dealing with PVC resize issues — work that RDS or Cloud SQL would have done for $200/month. The portability cost was three engineers.

## 7. Technical demonstration

This is a conceptual lesson. The technical work is in L02 (architecture decision records) and L03 (migration planning). The key analytical tool is the decision framework:

```
Multi-cloud decision framework:

1. DRIVER  — What is the specific, named driver?
             (Regulation / acquisition / capability gap / exit plan)
   
2. EVIDENCE — Does the driver require a second cloud, or is it solved by:
              a) A second region on the primary cloud?
              b) A specific SaaS or API service?
              c) A contractual term change?

3. COST    — Total cost of multi-cloud over 3 years:
              Run cost × 1.4 (skills premium)
            + Egress between clouds
            + Tooling and governance overhead
            + Dual-running cost during any transition
              Divided by: "What does failure of primary cloud cost per hour?"

4. CORRELATED DEPENDENCIES — List every shared dependency:
              Identity provider, DNS, CDN, CI/CD, certificate authority, 
              third-party services. Count how many are on the primary cloud.

5. VERDICT — Multi-cloud is justified if:
              Driver is regulatory or survival-critical AND
              Cost of multi-cloud < cost of primary outage over 3 years AND
              Correlated dependencies can be distributed
```

## 8. Hands-on lab

This lesson has no lab. The design exercise is in C20-L02 (LAB02).

**Reflection exercise:** For your current organisation (or Brewbase), apply the five-step decision framework above. Write a one-paragraph answer to "Is multi-cloud justified for this organisation?" including the strongest argument for and against. Keep the answer for review when you complete C20-L02.

## 9. Common mistakes

| Mistake | Consequence | Correction |
|---|---|---|
| Treating poly-cloud as multi-cloud | Over-engineering for a risk that does not exist | Classify the estate accurately before designing for it |
| Assuming multi-cloud prevents all outages | False sense of resilience when shared dependencies remain | List every shared dependency; correlated failures defeat multi-cloud |
| Calculating hardware cost only | 50-60% of multi-cloud cost is in skills and tooling, not cloud bills | Build a full 3-year TCO model including staff |
| Ignoring egress | Egress at scale ($0.08–0.09/GB) can exceed compute costs | Model data flows between providers before committing |

## 10. Best practices

1. **Default to single-cloud; require a named driver to go multi-cloud** — the burden of proof is on multi-cloud, not on single-cloud.
2. **Distinguish multi-cloud from multi-region** — most resilience, latency and compliance requirements are solved by adding a region on the primary provider.
3. **Treat correlated dependencies as single points of failure** — a multi-cloud design sharing one DNS provider, one IDP, and one CDN is not resilient to those services' failures.
4. **Model full TCO including skills and tooling** — cloud bills are the visible part; staff costs and tooling sprawl are where multi-cloud surprises organisations.
5. **Write an exit plan before committing** — a provider exit should be a documented procedure with an estimated effort, not a plan to have a plan.

## 11. Knowledge check

1. A company uses GitHub Actions, Cloudflare, AWS S3 and Google Cloud Run. This estate is best described as:
   a) Multi-cloud
   b) Hybrid cloud
   c) Poly-cloud
   d) Distributed cloud

2. The EU Data Act (2024) primarily requires cloud providers to:
   a) Store EU data in EU regions only
   b) Allow customers to switch providers and waive egress fees for switching
   c) Use open-source software for all managed services
   d) Publish their availability SLAs publicly

3. The "lowest-common denominator problem" in multi-cloud refers to:
   a) Using the cheapest service from each provider
   b) Avoiding provider-specific managed services in favour of portable abstractions, increasing operational burden
   c) Negotiating the lowest possible discount from each provider
   d) Selecting only services that all providers offer at the same price

4. Which of the following is a legitimate driver for multi-cloud?
   a) "We want to avoid vendor lock-in" (no specific migration plan exists)
   b) An acquired company runs a different cloud and migration would take 24 months
   c) "The job posting says multi-cloud"
   d) "Best-of-breed services" across providers

**Answers:** 1-c, 2-b, 3-b, 4-b

## 12. Practical assignment

1. Find the postmortem for one major cloud provider outage from 2021–2024. Answer: (a) which layer of the stack failed; (b) which workloads would have been protected by a second provider; (c) which shared dependencies would have remained a single point of failure.
2. Apply the five-step decision framework to the following scenario: Brewbase is expanding to Australia. The CEO says "we should go multi-cloud to be resilient." Your primary provider has an ap-southeast-2 (Sydney) region. Write a one-page recommendation.
3. Calculate the break-even point for multi-cloud for Brewbase: assume current AWS costs are $5,000/month; a primary outage costs $50,000 per hour of downtime; AWS has historically had two us-east-1 outages lasting 4 hours each per year; a second cloud adds 40% to the cloud bill and 1 FTE. At what annual outage frequency does multi-cloud break even?

## 13. Lesson summary

Multi-cloud means workloads intentionally distributed across two or more public cloud providers with full operational accountability for each — most estates claiming this are actually poly-cloud. Legitimate drivers are regulation, acquisitions, capability gaps, and exit planning; "avoiding lock-in" and "best-of-breed" alone are not sufficient. The hidden costs — skills, tooling, egress, lowest-common-denominator design — typically exceed the visible cloud bill increase. Most real outages are regional or involve shared third-party dependencies; multi-cloud mainly protects against full provider failure, which is rare. The decision framework requires a named driver, evidence that a second cloud (not a second region) is needed, a full 3-year TCO model, and a correlated dependency analysis.

## 14. Further learning

- [AWS Cloud Adoption Framework](https://aws.amazon.com/professional-services/CAF/) — migration strategy and R strategies
- [Google Cloud Adoption Framework](https://cloud.google.com/adoption-framework) — organisational readiness and maturity model
- [Microsoft Cloud Adoption Framework](https://learn.microsoft.com/en-us/azure/cloud-adoption-framework/) — landing zones and governance
- [EU Data Act](https://digital-strategy.ec.europa.eu/en/policies/data-act) — switching rules and egress waivers
- [NIST SP 800-207 Zero Trust Architecture](https://csrc.nist.gov/publications/detail/sp/800-207/final) — identity-centric design across environments
- Public cloud provider status pages and postmortems: status.aws.amazon.com, status.azure.com, status.cloud.google.com
