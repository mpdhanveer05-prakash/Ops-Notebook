# C13 Infrastructure as Code with Terraform and OpenTofu: Course Overview

> Draft · 2026-11-11 · Companion to `syllabus.yaml`

## The problem space

In most organisations that are not yet using infrastructure as code, the production network was built by someone
clicking through a cloud console two years ago. Nobody is sure which security group rules are still needed, staging
is "almost" like production, and rebuilding after an accident would take days of archaeology. Every change is a
risk because nobody can see its full effect in advance.

Infrastructure as code (IaC) replaces that with text files in Git. Changes are proposed in pull requests, their
effect is previewed as a plan, reviewed by a colleague and checked by tests and policies, and then applied by a
pipeline. The same code can build a second environment, or rebuild the first.

IaC introduces its own failure modes, and they are what separate a junior from a senior engineer: a state file that
two people change at once, a refactor that silently destroys a database, drift between code and reality, a module
so abstract nobody can change it, and a pipeline that applies something nobody reviewed. This course gives as much
time to those problems as to writing resources.

## Where it sits in the curriculum

| Before | This course | After |
|---|---|---|
| C16 Cloud Fundamentals: networks, compute, IAM, cost concepts | Provisioning infrastructure as code with Terraform and OpenTofu | C17-C19 use Terraform/OpenTofu in their labs |
| C09 Git: branches, pull requests, tags | | C20 Multi-Cloud and C23 Platform Engineering require C13 |
| C17 AWS, C06 Bash, C12 Docker (recommended) | | C21 DevSecOps deepens IaC scanning and org-wide policy |
| | Alongside: C14 Ansible configures what C13 provisions; C11 runs the pipelines | P08 (owned), P13 (co-prepared with C11) |

C13 is **core** on the DevOps, Platform, Cloud and Cloud DevOps paths and **recommended** on SRE, DevSecOps and
Infrastructure.

## What the job market says

From our analysis of 381 postings (276 international, 105 India):

- **Terraform / OpenTofu** appears in **35.9%** of international and **61.9%** of Indian postings: the most requested
  IaC tool by a wide margin, core in India. OpenTofu was named in only two Indian postings, so the course teaches
  Terraform as the employer-facing name while keeping every example runnable on OpenTofu.
- Developer surveys show only about 18% of developers use Terraform, yet infrastructure postings demand it: this is
  a skill learners must build deliberately, not one they pick up on the side.
- **Troubleshooting** appears in **43.8%** and **61.0%** of postings: hence six broken-environment labs built around
  real IaC incidents (failing plans, drift, environment mix-ups, provider breakage, policy gates, tool migration).
- Mid-level postings expect engineers to "write IaC" and own Terraform modules; senior ones expect environment
  design and governance. Modules 4, 6 and 7 target those expectations.
- Pulumi, CloudFormation and Bicep appear mainly in cloud-specific roles; they get comparative lessons rather than
  full courses, as the research recommends.

## What learners build

- Local infrastructure (Docker networks, volumes and the Brewbase containers) managed by Terraform and OpenTofu
- A PostgreSQL-backed remote state with locking, and a reconciled, drift-free estate after a "hand-fix" incident
- A versioned Brewbase service module with tests (`terraform test`, mock providers) and generated docs
- Three environments (dev, staging, prod) of kind clusters with Brewbase deployed through the Helm provider
- Brewbase web on a real cloud VM, created with a budget alert first and destroyed with verification
- A Packer golden image for the Brewbase worker
- A GitHub Actions pipeline with tests, Trivy, Checkov, a Conftest policy, plan comments, approval and drift checks
- The same design in Pulumi (Python), CloudFormation, AWS CDK and Bicep for comparison
- Project **P08 Terraform-based infrastructure** (owned); the multi-environment layout and pipeline feed
  **P13 Multi-environment deployments** (owned by C11)

## How the course is taught

- **Problem first.** Each lesson opens with an incident or a review comment ("this plan destroys the database")
  before the language feature or practice that prevents it.
- **Both tools, always.** Labs run on Terraform and OpenTofu unless a difference is the lesson (state encryption,
  migration). Learners see that most skills transfer and where the tools diverge.
- **Local first.** Labs use the Docker, kind, Helm and local providers and a PostgreSQL state backend, so learners can
  break and rebuild freely. One lab (L11) uses a real cloud with free-tier sizing, a budget alert as the first
  resource, and a mandatory destroy-and-verify step. Optional stretches carry cost notes.
- **Theory/practice balance.** About 30% explanation and plan-reading, 70% hands-on. 16 of 19 lessons are hands-on and 3 are mixed.
- **Broken-environment labs.** One per module from module 2: the learner starts from a CI log or symptom, fixes the
  problem and records a decision log.
- **Brewbase.** Its containers, network and database are the resources in early labs; its cloud deployment is the
  target in module 5 and P08.
- **Assessment.** Plan-prediction questions in every knowledge check; three skill validations (two intermediate,
  one senior) including a drift-reconciliation troubleshooting task; project P08.

## Deliberately out of scope (and who owns it)

| Topic | Owner | What C13 does instead |
|---|---|---|
| Server configuration management (Ansible) | C14 | Explains the boundary (L01) and the handoff (L19); C14 teaches Terraform-to-Ansible integration |
| Cloud services in depth (VPC design, IAM policies, managed databases) | C16-C19 | Provisions a minimal network and VM; links to C16-L05, C16-L08 and C17-L06 |
| Pipeline platforms, OIDC trust configuration, environment approvals | C11 | Uses them in the IaC pipeline (L16) |
| Custom scanner policies, org-wide policy as code, Gatekeeper/Kyverno | C21 | First scans, plan-JSON scanning, suppressions and one Conftest policy (L15) |
| GitOps with Argo CD/Flux for applications | C15 | Concepts of GitOps for infrastructure (L16); bootstraps a GitOps agent only (L12) |
| Crossplane and self-service infrastructure platforms | C23 | Positioned in the tool decision map (L16, L19) |
| FinOps and cost optimisation | C27 | Infracost estimates on plans (L15) and cost tags (L11) |
| Chef, Puppet, Salt | C14 | Not covered |

## Currency notes (what changed)

- **HashiCorp licence change and OpenTofu** (DEP-09): Terraform has been under the Business Source License since
  August 2023 and HashiCorp is now part of IBM; OpenTofu is the MPL-licensed fork, now a CNCF project. Do not call
  Terraform "open source" in the OSI sense.
- **Terraform Cloud is now HCP Terraform** (DEP-10): the legacy free plan ended on 2026-03-31; the current free tier
  caps managed resources. The course uses local and self-hosted backends so no SaaS account is required.
- **tfsec merged into Trivy** (DEP-11a): use `trivy config`. **Terrascan archived** (DEP-11c): use Trivy, Checkov or
  KICS. **driftctl in maintenance mode** (DEP-11b): use `plan -refresh-only` and scheduled `-detailed-exitcode` checks.
- **CDK for Terraform archived** (DEP-74): write HCL, or use Pulumi or AWS CDK.
- **Azure Blueprints retiring** (DEP-67): Deployment Stacks with Bicep. **Google Deployment Manager end of support**
  (DEP-14): Infrastructure Manager or Terraform/OpenTofu.
- **OPA ecosystem change** (DEP-35): Styra's commercial sites are gone; OPA remains a CNCF graduated project. Use the
  OPA docs and Rego Playground.
- **AWS Free Tier changed** (DEP-17): accounts opened since 2025-07-15 get a credit-based free plan; the cloud lab
  stays within it and starts with a budget alert.
- Language features to know: `import` blocks, `moved`/`removed` blocks, `terraform test` with mock providers, S3
  native state locking (DynamoDB locking deprecated), ephemeral values and write-only arguments (support differs
  between tools and versions), OpenTofu state encryption and provider `for_each`.

Each lab will pin and record the exact Terraform, OpenTofu and provider versions when written. This syllabus is a
draft and has not been tested.
