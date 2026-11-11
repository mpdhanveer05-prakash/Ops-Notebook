# C20 Multi-Cloud and Hybrid Cloud Engineering: Course Overview

> Draft · 2026-11-11 · Companion to [`syllabus.yaml`](syllabus.yaml)

## The problem space

Multi-cloud is usually something that happens to an organisation rather than something it chooses. A company buys
another company that runs on a different provider. A bank's regulator wants critical data in the country. A retail
chain keeps point-of-sale servers in its stores. A software vendor must deploy into whichever cloud its customers use.
Each case creates real engineering work: networks that must connect without overlapping, identities that must be
trusted across boundaries, data that must move without losing orders, operations teams that must see everything at
once, and governance that must mean the same thing in three different consoles.

There is also a lot of hype. Running the same workload active-active across two providers to survive a provider outage
is expensive, slow to build and frequently defeated by a dependency both sides share: DNS, the identity provider, the
CI system, a certificate authority. Recent large provider outages show both sides of this argument, and the course
uses their public postmortems as case material.

This course takes a sceptical, engineering-first position. Learners first build a decision framework and are allowed,
even encouraged, to conclude "stay single-cloud" when the evidence supports it. Then they learn to do the work well
when the decision is to go hybrid or multi-cloud.

## Where the course sits

- **Before:** C16 (vendor-neutral cloud, including DR concepts and RTO/RPO), C13 (Terraform and OpenTofu) and one
  provider course in depth (C17, C18 or C19). C15 Kubernetes and C04 Networking are recommended.
- **This course owns:** multi-cloud and hybrid strategy, migration strategy and execution, cross-cloud and hybrid
  networking, identity federation across providers (OIDC, SAML, workload identity federation), portability and its
  limits, multi-cluster federation, multi-cloud governance and operations, and cross-provider resilience and DNS
  failover.
- **After:** project P22. Learners targeting platform roles continue with C23; cost depth is in C27.

## What the job market says

- **Multi-cloud is mostly aspirational wording** in the 381 analysed postings: most anchor on a single cloud. AWS
  appears in **49.3%** of international and **58.1%** of Indian postings, Azure in **29.3% / 41.0%** and Google Cloud
  in **33.3% / 31.4%**. That is why this course is optional on most paths, recommended only for Cloud and Cloud DevOps,
  and placed after one provider course.
- What the market does ask for, and this course reinforces: **networking** (69.5% of Indian postings), **Terraform**
  (35.9% / 61.9%), **IAM and least privilege** (17.8% / 31.4%), **Kubernetes** (58.7% / 76.2%) and
  **troubleshooting** (43.8% / 61.0%). Most lessons are those skills applied across boundaries.
- Senior roles in India (7-11 years) "lead migrations" and own DR; migration (module 2) and resilience (module 7)
  get full modules for that reason.
- The research rates multi-cloud as most valuable for consulting and senior cloud roles, which matches the
  specialist exit level and the architecture-review skill validation (C20-SV4).

## What learners build

1. An ADR deciding whether Brewbase should go multi-cloud (M1)
2. A migration wave plan for a 25-application portfolio and a measured low-downtime database cutover (M2)
3. A containerlab hybrid network with redundant IPsec tunnels, BGP and two-way DNS forwarding; optionally a real
   AWS-Google Cloud VPN (M3)
4. Keycloak federation for Brewbase tools and a pipeline that reaches two clouds with no stored secrets (M4)
5. A portability scorecard and exit plan, and a Karmada-federated Brewbase fleet (M5)
6. One policy rulebook enforced on three providers' Terraform plans and a cross-environment dashboard (M6)
7. Measured DNS failover locally and, optionally, across two clouds, with a DR test report (M7)

## How it is taught

- **Decide before you build.** Every module returns to the module 1 framework: what did this capability cost, and
  which failure does it really cover?
- **Local simulation of hard-to-reach infrastructure.** containerlab topologies with FRRouting stand in for
  on-premises routers and cloud gateways; two kind clusters configured differently stand in for two providers;
  Keycloak and a local token-exchange service stand in for cloud identity endpoints. This keeps 17 of 20 labs free.
- **Real clouds where they matter, always optional and costed.** One lab uses free IAM features for workload
  identity federation (real provider trust policies are the point). Two paid labs (VPN, DNS failover) show provider
  specifics, with budget alerts and teardown checks.
- **Theory/practice balance.** About 35% concepts and design, 65% hands-on. Concept-only lessons: C20-L01, C20-L19.
- **Troubleshooting.** From module 2 on, every module has a lab that starts broken (C20-LAB05, LAB09, LAB12, LAB15,
  LAB17, LAB22), each ending with an incident note.
- **Specialist judgement.** Each module has at least one specialist-level lesson focused on design decisions.

## Out of scope (and who owns it)

| Topic | Owner |
|---|---|
| Single-provider services (VPCs, IAM, managed Kubernetes, DNS services) in depth | C17, C18, C19 |
| DR concepts, RTO and RPO basics | C16 |
| Protocol fundamentals (IP, BGP basics, DNS, TLS) | C04 |
| Terraform language and state | C13 |
| GitOps tools and ApplicationSets | C15, C23 |
| Policy engines and pipeline OIDC basics | C21, C11 |
| Observability tooling | C25 |
| DR testing practice and game days | C22 |
| FinOps depth and FOCUS | C27 |
| Service mesh across clusters | C26 |
| Physical data-centre design and enterprise virtualisation | C24 |

## Currency notes

- **AWS service closures (DEP-62):** App Runner and several other services were closed to new customers in 2026;
  migration and portability lessons treat provider service lifecycle as a risk, and LAB21 uses Lambda or ECS on
  Fargate instead of App Runner.
- **Free tiers (DEP-17):** new AWS accounts receive credits and a time-limited Free plan; budget alerts come first.
- **Identity (DEP-18, DEP-63, DEP-48):** Microsoft Entra ID naming; EKS access entries instead of aws-auth;
  Kubernetes ServiceAccount tokens are projected and time-limited, which is what makes them usable for federation.
- **IaC (DEP-09, DEP-14, DEP-74):** Terraform is BSL-licensed and OpenTofu is the open alternative; Google Cloud
  Deployment Manager is deprecated and CDKTF is archived, which narrows the realistic cross-provider IaC choices.
- **Governance (DEP-67):** Azure Blueprints is deprecated; use Azure Policy, management groups and template specs or
  deployment stacks.
- **CNCF (DEP-44):** Karmada graduated in 2026; Crossplane graduated in 2025.
- **Ingress and PSP (DEP-04, DEP-03):** portable manifests use Gateway API and Pod Security Admission.
- **Telemetry agents (DEP-21a, DEP-21b):** Grafana Agent and Promtail are retired; use OpenTelemetry Collector or
  Grafana Alloy.
- **Regulation:** EU Data Act switching provisions and India's DPDP Act are summarised for engineers, not lawyers;
  lessons point to the official texts and must be re-checked when written.
