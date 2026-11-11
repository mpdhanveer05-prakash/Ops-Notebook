# C16 Cloud Computing Fundamentals: Course Overview

> Status: **draft** · 2026-11-11 · Companion to `syllabus.yaml` (the source of truth)

## The problem space

Almost every DevOps, SRE, platform and cloud role now assumes the employer's systems run, at least partly, in a public
cloud. Yet most cloud learning starts inside one vendor's console: learners memorise service names, click through
wizards and end up able to create resources but not to explain why an architecture is fragile, insecure or expensive.
When they meet a second provider, or a design interview, they start again.

The concepts underneath are shared. Every provider sells capacity through an API, isolates customers in virtual
networks, decides access with policies, offers block, file and object storage, groups data centres into regions and
zones, and charges by measured use. An engineer who understands those mechanisms can learn any provider's names in
days and, more importantly, can reason about failure, security and cost before writing any infrastructure code.

This course teaches those mechanisms through one evolving scenario. Brewbase, the curriculum's reference coffee-shop
ordering system (React web, Node.js orders API, .NET inventory API, Python worker, PostgreSQL, Valkey, RabbitMQ), starts
on a single back-office server. Over seven modules the learner designs its move to the cloud: which service model each
component uses, which region it lives in, how its network is laid out, who and what may access what, where its data
lives, how it survives the loss of an instance or a zone, how it recovers from disaster and what it costs. The course
ends with a vendor-neutral architecture package that C17, C18 and C19 then implement with real services.

## Where it sits in the curriculum

- **Before:** C01 IT Fundamentals (virtualisation, client-server, OS basics) and C04 Networking (subnetting, DNS, NAT,
  firewalls, load balancing, TLS). C02 Linux is recommended because labs use Ubuntu VMs and log files.
- **After:** one vendor course (C17 AWS, C18 Azure or C19 Google Cloud), and C13 Terraform, which requires C16. Later,
  C20 Multi-Cloud, C21 DevSecOps, C22 SRE and C27 FinOps build on its concepts.
- **Paths:** core for the DevOps, SRE, Platform, Cloud, DevSecOps and Cloud DevOps paths; recommended for the
  Infrastructure path.

## What the job market says

Our analysis of 381 postings (276 international, 105 India) shows that a cloud is part of the mandatory core on every
path except Infrastructure. AWS appears in 49% of international and 58% of Indian postings, Azure in 29% and 41%, and
Google Cloud in 33% and 31%. Most postings anchor on one cloud; "multi-cloud" is usually aspirational wording.
Networking (69.5% of Indian postings) and troubleshooting (44% international, 61% India) are core and heavily
interviewed. IAM/RBAC appears in 18% and 31%.

We therefore spend most depth on cloud network architecture (5 lessons), identity and security (3 lessons) and
reliability (5 lessons), and put a troubleshooting lab in every module from M2 onwards. The final lesson uses the
posting data to help learners choose their first vendor course: AWS by default, Azure for Microsoft-centric and Indian
IT-services employers, Google Cloud usually as a second cloud.

## What learners build

- A service-model and responsibility matrix for Brewbase (L02) and a measured region decision (L03)
- A safe cloud account with MFA and a budget alert, created before anything billable (L04, optional)
- A cloud-init bootstrap that works identically on a local VM and a real cloud VM (L05, L12)
- A miniature VPC built from Linux network namespaces with NAT and emulated security groups and network ACLs (L08-L09)
- A local S3-compatible object store with versioning and lifecycle, and a replicated PostgreSQL (L13-L14)
- Least-privilege policies verified by a small local policy evaluator (L16)
- A tiny autoscaler, a two-zone Brewbase that loses a zone, and a timed backup-and-restore (L20-L22)
- Cost estimates in three provider calculators and a bill-spike investigation (L24-L25)
- A well-architected review and the Brewbase cloud architecture package (L26-L27), which seeds project P06

## How it is taught

- **Problem first.** Every lesson opens with a Brewbase decision or incident, then introduces the concept that
  resolves it.
- **Build it small, then name the real service.** Learners build the mechanism locally (namespaces for subnets,
  nftables for security groups, a shell loop for autoscaling, pg_basebackup for a managed replica) and then see the
  equivalent AWS, Azure and Google Cloud services side by side. This is why the course can be free.
- **Theory and practice.** Roughly 35% concept and 65% hands-on time. 26 of 27 lessons have a lab.
- **Lab tiers.** `local`, `local-vm` and `local-containers` for almost everything; `browser` for pricing calculators;
  `cloud-free` for two optional labs (an account with a budget alert, and one VM deployment), each with a cost box,
  a budget step and verified cleanup.
- **Troubleshooting.** Six "break the machine" labs (L07, L11, L15, L18, L23, L25) start from a symptom and end with an
  incident note: a failed VM bootstrap, a broken network path, broken data access, access denials, a failover that did
  not happen, and a surprise bill.
- **Assessment.** Knowledge checks per lesson; three skill validations (a design task, a timed troubleshooting task and
  a safe deployment with cleanup).

## Out of scope, and who owns it

| Topic | Owner |
|---|---|
| Subnetting, DNS, NAT, TLS, load-balancer and CDN mechanics | C04 (refreshed here) |
| Any provider's services in depth, consoles, CLIs, managed Kubernetes provisioning | C17 AWS, C18 Azure, C19 Google Cloud |
| Terraform/OpenTofu and infrastructure as code | C13 |
| Kubernetes inside the cluster | C15 |
| Multi-cloud strategy, migration, cross-cloud networking, identity federation depth | C20 |
| Policy as code, supply-chain security, Zero Trust depth, security incident response | C21 |
| SLOs, game days, chaos engineering, load testing | C22 |
| Backup engineering (3-2-1 implementation, restore testing at scale) | C24 |
| Observability tooling (Prometheus, OpenTelemetry, Grafana) | C25 |
| Distributed-systems theory, consistency models, system design practice | C26 |
| FinOps framework, commitments, allocation, unit economics in depth | C27 |

## Currency notes

- **AWS Free Tier (DEP-17):** accounts created since 2025-07-15 get a credit-based Free plan (up to 6 months, at most
  USD 200 in credits) instead of "12 months free". Older tutorials quoting 750 free hours a month for 12 months
  describe the legacy model.
- **Microsoft Learn sandboxes (DEP-69):** retired; Azure practice needs your own subscription.
- **Azure AD is Microsoft Entra ID (DEP-18); Cloud Functions is Cloud Run functions (DEP-68); Google Container Registry
  is replaced by Artifact Registry (DEP-12).** The service-mapping table in L27 uses current names.
- **AWS Cloud9 (DEP-16)** is closed to new customers; use provider cloud shells or a local terminal.
- **Amazon Linux 2 (DEP-58) and Ubuntu 20.04 (DEP-40a)** are out of support; labs use Ubuntu Server 24.04 LTS.
- **MinIO community edition (DEP-55)** is archived; the local object-storage lab uses another S3-compatible server.
- **Let's Encrypt (DEP-73)** no longer sends expiry emails and is moving to shorter certificates: automate renewal.
- **Redis/Valkey (DEP-25):** Brewbase uses Valkey as its cache.
- **LocalStack** now requires an account for its community image; we do not depend on it (recorded as an open question).
- All prices in this course are ranges with a "verify current pricing" note; provider prices and free-tier terms change.
