# C20 Multi-Cloud and Hybrid Cloud Engineering

> Status: **draft** (syllabus only; no lessons written, nothing tested) · Version 0.1 · 2026-11-11
> Part D (Cloud engineering) · Level: advanced → specialist · About 75 hours
> Full design: [`syllabus.yaml`](syllabus.yaml) · Generated views: `Course_Syllabus.md`, `Learning_Objectives.md`, `Further_Reading.md`

## In one paragraph

Most organisations end up with more than one environment: an acquisition brings a second cloud, a regulator demands
in-country data, a factory keeps its servers, a customer insists on its own provider. Few of them planned it, and
"multi-cloud" is often sold as a cure for problems it does not solve. This course teaches you to judge when multi-cloud
or hybrid is worth its cost, and then to engineer it properly: plan and execute migrations, connect networks and DNS
across environments, federate people and workloads without long-lived keys, test what is really portable, govern and
observe several providers, and build DNS failover for Brewbase that you have actually tested.

## Who it is for

- Cloud engineers who know one provider well and now face a second provider or an on-premises estate
- Senior DevOps and Cloud DevOps engineers working on migrations, acquisitions or data-residency projects
- Consultants and architects who must advise whether multi-cloud is justified
- Recommended for the **Cloud** and **Cloud DevOps** paths; optional for others

## What you will be able to do

- Write a defensible multi-cloud or single-cloud recommendation for a real scenario
- Plan migrations with the R strategies and run a low-downtime database cutover with rollback
- Build IPsec and BGP connectivity and hybrid DNS, and troubleshoot them
- Federate workforce identity (OIDC, SAML) and workload identity across clouds with tight trust conditions
- Measure the portability of a workload and write an exit plan
- Run a federated cluster fleet and diagnose provider-specific failures
- Apply one governance rulebook and one observability view across providers
- Build and test health-checked DNS failover and report the RTO it really achieves

## How the course is organised

| Module | Title | Lessons | Hours (lessons) |
|---|---|---|---|
| C20-M1 | Multi-cloud and hybrid strategy without hype | 2 | 4.5 |
| C20-M2 | Cloud migration | 3 | 7.5 |
| C20-M3 | Hybrid and cross-cloud networking | 4 | 10.0 |
| C20-M4 | Identity federation | 3 | 8.0 |
| C20-M5 | Portability and multi-cluster operations | 3 | 8.0 |
| C20-M6 | Governing and operating many clouds | 3 | 7.0 |
| C20-M7 | Resilience and DNS failover | 4 | 10.0 |

22 lessons and 20 labs: 17 local, 1 using free cloud IAM features, 2 optional paid cloud labs. Six labs start from a
broken environment.

## Time

About **55 hours** of lessons and labs plus about **20 hours** of assignments: roughly 75 hours, or 9-10 weeks at
8 hours a week. Project P22 is extra.

## Environment you need

- Linux or Windows with WSL2 (containerlab needs a Linux kernel); 16 GB RAM recommended, 8 GB minimum
- Docker Engine or Podman with Compose v2, containerlab, kind or k3d, kubectl, Helm 4, Terraform or OpenTofu
- Keycloak, PostgreSQL, FRRouting and strongSwan/WireGuard images (pulled by the labs)
- **Optional cloud labs**: accounts on two providers (AWS and Google Cloud in the main path; Azure variants noted)
  and a domain you control for the DNS failover lab

## Cost

Core labs are **free**. The optional cross-cloud VPN lab (C20-LAB08) costs about USD 2-4 and the optional cross-cloud
DNS failover lab (C20-LAB21) about USD 1-3 for a same-day run, plus a domain if you need one. Each has a budget alert,
teardown and an "empty resource list" check. The workload identity lab (C20-LAB11) uses free IAM features only.

## How to study it

1. Do module 1 first and keep its decision framework: every later lab ends by asking whether the complexity was worth it.
2. Use the local network and cluster labs to learn the mechanics; use the cloud labs only to see provider specifics.
3. In troubleshooting labs, write the incident note even when the fix was quick; the course validations grade it.
4. Keep your failover measurements: project P22 asks for evidence, not claims.

## Prerequisites in short

Required: C13 Terraform and IaC, C16 Cloud Fundamentals, and one of C17 AWS, C18 Azure or C19 Google Cloud.
Recommended: C15 Kubernetes (modules 5-7), C04 Networking. See [Prerequisites.md](Prerequisites.md).

## Project

- **P22 Multi-cloud infrastructure** (advanced): the same containerised service on two clouds from one codebase,
  with health-checked DNS failover and a documented DR test.

## What changed recently

AWS closed several services (including App Runner) to new customers in 2026, which affects portable designs and
migration targets (DEP-62). New AWS accounts use a credit-based free tier (DEP-17). Azure AD is Microsoft Entra ID
(DEP-18) and Azure Blueprints is deprecated (DEP-67). Google Cloud Deployment Manager is deprecated (DEP-14) and CDK
for Terraform is archived (DEP-74). Karmada graduated in the CNCF (DEP-44). EKS cluster access uses access entries
rather than the aws-auth ConfigMap (DEP-63).

## Status

Draft syllabus written 2026-11-11. No lessons, labs or assessments exist yet, and nothing has been executed or
validated.
