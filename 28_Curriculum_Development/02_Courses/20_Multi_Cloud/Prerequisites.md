# C20 Multi-Cloud and Hybrid Cloud Engineering: Prerequisites

> Draft · 2026-11-11 · Lesson IDs in other courses are given as course IDs until those syllabuses are final.

## Required prior knowledge

| You need to be able to... | Taught in | Used first in |
|---|---|---|
| Explain shared responsibility, regions and zones, HA and DR (RTO/RPO) | C16 | C20-L01, C20-L19 |
| Build networks, IAM roles and compute in one provider | C17, C18 or C19 (one of them) | C20-L06, C20-L11 |
| Write Terraform or OpenTofu with modules, variables and remote state; export a plan as JSON | C13 | C20-L08, C20-L16 |
| Plan CIDR ranges and read routing tables | C04 (via C16) | C20-L06 |
| Explain DNS records, TTL and recursive resolution | C04 (via C16) | C20-L07 |

## Recommended prior knowledge

| Knowledge | Taught in | Needed for |
|---|---|---|
| Kubernetes workloads, Helm, Kustomize overlays, Gateway API | C15 | **Modules 5-7** (C20-L13 onward) |
| BGP and IPsec basics, packet captures | C04 | C20-L06, C20-L09 |
| Pipeline OIDC to a cloud provider | C11 | C20-L11 |
| Containers and Compose | C12 | C20-L04, C20-L10 |
| PostgreSQL basics | C01 (data basics) or prior experience | C20-L04 |
| A second cloud provider | C17, C18, C19 | Optional cloud labs C20-LAB08 and LAB21 |

## Self-assessment (10 questions)

1. Two networks use 10.0.0.0/16 and 10.0.128.0/17. Can they be connected with simple routing? Why or why not?
2. What is the difference between an availability zone failure and a region failure, and which DR strategy covers each?
3. Define RTO and RPO and give one design choice that improves each.
4. In an IAM trust policy (or equivalent), what is the difference between who may assume a role and what the role may do?
5. What does `terraform plan -out p && terraform show -json p` produce and why is it useful for policy checks?
6. A DNS record has a TTL of 3600. You change it. Roughly how long may some clients keep using the old value?
7. What problem does BGP solve between two sites that static routes do not?
8. What is an OIDC ID token, and which claim says who it was issued to (the audience)?
9. In Kubernetes, how do you make the same manifests deploy differently to two clusters without copying them?
10. Name two things that make a managed database hard to move to another provider.

### Answer key

1. No: 10.0.128.0/17 is inside 10.0.0.0/16, so the address spaces overlap and routes are ambiguous; you need re-addressing or NAT.
2. A zone failure affects one data centre group in a region (covered by multi-zone design); a region failure needs a multi-region strategy such as pilot light or warm standby.
3. RTO: maximum acceptable downtime (improve with warm standby, automation). RPO: maximum acceptable data loss (improve with more frequent or continuous replication).
4. The trust policy controls who may assume the role; the permissions policies control what the role may do once assumed.
5. A machine-readable JSON plan of intended changes, which policy tools such as Conftest can evaluate before apply.
6. Up to about an hour after the change (plus any extra caching by clients that ignore TTL).
7. Dynamic exchange of routes and automatic failover when a path or prefix changes, without manual route edits.
8. A signed JWT asserting the authenticated identity; the `aud` claim is the audience.
9. Kustomize overlays (or Helm values files) per cluster on top of a shared base.
10. Examples: provider-specific engines or extensions, proprietary backup formats, data size and egress cost, IAM-based authentication, replication features tied to the provider.

**Scoring:** 9-10: start the course. 7-8: start, and read the refresher paragraphs.
**Fewer than 7:** if you missed 1, 6 or 7, review C04 (subnetting, DNS, routing); if you missed 2 or 3, review C16;
if you missed 4 or 8, finish the IAM lessons of your provider course; if you missed 5, review C13; if you missed only 9,
start the course but complete C15 before module 5.

## Hardware, software and accounts

- **Hardware:** 16 GB RAM recommended (8 GB minimum; run one topology or cluster pair at a time), 4 CPU cores,
  40 GB free disk.
- **Operating system:** Linux, or Windows 11 with WSL2 (containerlab and IPsec labs need a Linux kernel).
- **Software:** Docker Engine or Podman with Compose v2; containerlab; kind or k3d; kubectl; Helm 4; Terraform or
  OpenTofu; Python 3; `dig`, `tcpdump` or Wireshark. Images for Keycloak, PostgreSQL, FRRouting, strongSwan or
  WireGuard, Karmada and k8gb are pinned per lab.
- **Accounts:** none for core labs. For C20-LAB11: a free GitHub account and accounts on two providers (IAM features
  only, no charges if followed as written). For optional C20-LAB08 and LAB21: AWS and Google Cloud accounts with budget
  alerts, and a domain you control for LAB21.
- **Cost:** core labs free; optional cloud labs about USD 2-4 (LAB08) and USD 1-3 (LAB21) for same-day runs.

## Skip guidance for experienced learners

| If you can already... | You may test out of | How to prove it |
|---|---|---|
| Lead migration assessments and wave planning | C20-L03 | Pass the planning half of C20-SV1 |
| Build and debug IPsec/BGP hybrid connectivity | C20-L06, C20-L07 | Complete C20-LAB09 within 60 minutes |
| Configure OIDC/SAML federation and cloud workload identity federation | C20-L10, C20-L11 | Complete C20-LAB12 and pass C20-SV2 |
| Operate multi-cluster fleets | C20-L14 | Complete C20-LAB15 |

Do not skip module 1 or C20-L19: the decision framework and resilience analysis are what C20-SV4 assesses, and they are
the reason this course is at specialist level.
