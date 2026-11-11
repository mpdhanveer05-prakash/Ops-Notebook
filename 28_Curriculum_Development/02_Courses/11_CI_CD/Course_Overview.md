# C11 CI/CD Engineering: Course Overview

> Draft · 2026-11-11 · Companion to `README.md` and `syllabus.yaml`

## The problem this course solves

C10 explained why teams integrate continuously and deliver in small batches. This course is about the machinery that makes that possible, and about the ways it fails in practice:

- A pipeline takes 40 minutes, so developers batch their changes and the benefits of CI disappear.
- Tests are flaky, so people click "re-run" until the build goes green and stop trusting it.
- Every environment gets a fresh build, so production runs something nobody tested.
- A cloud key with administrator rights sits in a CI secret, readable by any workflow, and an attacker gets it through a pull request.
- A deployment "succeeds" but half the users still get the old version, and the rollback pulls a broken image because the tag was overwritten.
- A Jenkins upgrade on a Friday leaves the controller with broken plugins and every agent offline.

Most free CI/CD material teaches a single tool's syntax with a toy application. It rarely covers artifact management, environment promotion, OIDC, deployment strategies, pipeline security or troubleshooting, and it almost never covers Jenkins, Azure Pipelines, Bitbucket and Nexus hands-on together. Our research catalogue has strong references for GitHub Actions and GitLab, but only 5 Jenkins, 3 Azure DevOps, 1 Bitbucket and 2 Nexus/Artifactory resources, and **no** hands-on material for the last three. This course fills that gap with labs of our own.

## Where it sits in the curriculum

| Before | This course | After |
|---|---|---|
| C09 Git and C10 DevOps fundamentals (required) | C11 CI/CD | C13 Terraform (IaC pipelines), C15 Kubernetes (GitOps, Argo Rollouts) |
| C12 Docker (needed from module 2; lesson-level prerequisites point to C12-L07 to C12-L16) | | C21 DevSecOps (signing, provenance, policy) |
| C06 Bash, C05 Python, C04 Networking (recommended) | | C22 SRE, C23 Platform, C25 Observability |

C11 is core on the DevOps, Platform, DevSecOps and Cloud DevOps paths, recommended for SRE and Cloud, and optional for Infrastructure. It owns three projects: **P04** (basic CI pipeline), **P07** (complete CI/CD pipeline) and **P13** (multi-environment deployments). It also prepares **P12** (secure CI/CD, owned by C21).

## What the job market says

From our analysis of 381 postings (276 international, 105 India):

- **Jenkins appears in 36.2% of Indian postings** but rarely in international ones. Indian IT services and enterprises still run large Jenkins estates, so Jenkins gets a full module (C11-M4, 12 hours), including operations and troubleshooting, not just Jenkinsfile syntax.
- **GitHub Actions appears in 21.0% of Indian postings** and is the default at international product companies and startups. It is the "learn one tool deeply" tool in modules 1-2 and the backbone of modules 6-8.
- **Azure is named in 41.0% of Indian postings** (29.3% international), and Azure DevOps comes with it in IT services. Azure Pipelines gets a full module (C11-M5).
- **Troubleshooting appears in 43.8% (international) and 61.0% (India) of postings.** Seven troubleshooting labs plus a skill validation make broken-pipeline diagnosis a core skill rather than an afterthought.
- **IAM, RBAC and least privilege** appear in 17.8% and 31.4%. Pipeline secrets and OIDC (C11-L19) and pipeline hardening (C11-L25) answer that directly.
- **Kubernetes (58.7% / 76.2%) and Argo CD/GitOps (25.7% India)** are where delivery ends up. C11 deliberately stops at containers and VMs and hands Kubernetes-native progressive delivery to C15.
- **Dedicated DevSecOps scanners** are named rarely (1-3 Indian postings each), so C11 runs them as pipeline gates and leaves depth to C21.

The research advice is to "learn one CI tool deeply, plus one enterprise tool". The course therefore teaches GitHub Actions in depth, Jenkins and Azure Pipelines to working-professional level, and GitLab and Bitbucket to a level where a learner can translate their knowledge and fix common faults.

## What learners build

All labs use **Brewbase**, so the pipelines are for a real system with real dependencies rather than a toy:

| Component | Tool | What is built |
|---|---|---|
| `orders-api` (Node.js) | GitHub Actions | Full CI, multi-platform images, environments, OIDC, release automation, blue-green, canary, security gates, the production pipeline with rollback |
| `orders-api` and `inventory-api` | Jenkins | Multibranch CI, shared library, complete CI/CD to staging and production VMs via Nexus |
| `inventory-api` (.NET) | Azure Pipelines | .NET CI with coverage, then multi-stage CD to VM environments with approvals and checks |
| `web` (React) | GitLab CI/CD | Lint, test, bundle, Playwright smoke test, NGINX image in the GitLab registry |
| `worker` (Python) | Bitbucket Pipelines | Parallel lint/type/test steps, image build, deployment environment |
| All | Nexus Repository CE | npm, NuGet, PyPI and Docker proxy/hosted/group repositories |

The final lab, C11-LAB28, is a production-style pipeline: PR checks, security gates, publish by digest, blue-green staging, approval, canary production with Prometheus analysis, automatic rollback and DORA-ready deployment events. It is stage 1 of project P07.

## How it is taught

- **Problem first.** Each lesson opens with an operational failure, such as a release that rolled back to a broken image or a token leaked through a debug log.
- **Build it small, then use the real tool.** Learners run the pipeline by hand with a Makefile before automating it (C11-LAB01), switch traffic with an NGINX include file before automating blue-green, and query Prometheus by hand before writing the canary analysis stage.
- **One tool deeply, then translation.** GitHub Actions first. Then a concept-mapping lesson and diagram (C11-L10, C11-D05) so GitLab, Bitbucket, Jenkins and Azure feel like dialects rather than new subjects.
- **Theory and practice.** About 25% explanation and demonstration, 75% labs and assignments. Every lesson has a lab.
- **Local first.** Jenkins, Gitea (local Git server and webhook source), Nexus CE, OpenBao, NGINX, Prometheus, k6 and all deployment targets run in local containers or VMs (`local-containers`, `local-vm`). Hosted services are used on their free tiers (`cloud-free`), with jobs on self-hosted runners and agents on the learner's machine wherever free minutes are tight. No cloud subscription is required. The optional OIDC-to-AWS stretch creates only IAM objects, which have no charge.
- **Troubleshooting labs.** From module 2 on, every module has a lab that a fault script breaks before the learner starts. The capstone (C11-LAB29) is a timed bank of eight broken pipelines across all five tools.
- **Safety.** Self-hosted runners for deployment labs are ephemeral, live in a VM, and only accept deployment jobs. Fork pull requests cannot reach them. The risk is taught explicitly in C11-L18 and C11-L25.

## Deliberately out of scope (and who owns it)

| Topic | Owner | What C11 does |
|---|---|---|
| Git internals, branching strategies, pull requests, tags, semver | C09 Git | Uses them; refreshers in C11-L03 and C11-L20 |
| Dockerfiles, multi-stage builds, Compose, image hardening | C12 Docker | Builds and publishes images in pipelines; lesson prerequisites C12-L07 to C12-L16 |
| Kubernetes deployments, GitOps (Argo CD/Flux), Argo Rollouts | C15 Kubernetes (C15-L29 to C15-L31) | Strategies on containers and VMs only; points to C15-L31 |
| Scanner depth, triage, SBOM use, signing, SLSA provenance, policy as code, Vault/OpenBao administration | C21 DevSecOps (C21-L04 to C21-L22) | Runs single scanners as gates, generates SBOMs, uses OpenBao as an OIDC target |
| Prometheus, PromQL, alert rules, dashboards | C25 Observability (C25-L03, C25-L04, C25-L06) | Uses a pre-configured Prometheus for canary analysis |
| Cloud IAM design; CodePipeline, Cloud Build, Azure service connections to subscriptions | C17, C18, C19 | OIDC concept and trust conditions; optional AWS IAM stretch |
| Infrastructure-as-code pipelines (plan review, drift) | C13 Terraform | Mentioned; patterns reused |
| Load balancing and reverse-proxy mechanics | C04 Networking | Refresher in C11-L21 |
| DORA metrics definitions | C10 DevOps fundamentals (C10-L09) | The production pipeline emits the data |
| SLOs, error budgets and release policy | C22 SRE | Canary thresholds are chosen per lab, not derived from SLOs |

## Currency notes

- **GitHub Actions (DEP-38, DEP-51).** Actions built on the Node 20 runtime stopped running on 2026-09-23 (Node 24 is the default). `upload-artifact`/`download-artifact` v3 and `cache` v1-v2 stopped working in early 2025, and the `ubuntu-20.04` runner was removed. Use current action majors, `ubuntu-24.04`, and `$GITHUB_OUTPUT` instead of `::set-output`. Older tutorials fail on these, and C11-LAB29 includes them deliberately.
- **Jenkins (DEP-39).** Current LTS releases require Java 21 or 25 (Java 11 and 17 were dropped in 2026). Labs use `jdk21` images, and C11-LAB14 includes an agent left on Java 17.
- **Atlassian Server (DEP-75).** Bitbucket Server is retired. Labs use Bitbucket Cloud; self-managed means Data Center.
- **AWS CodeStar retired (DEP-60); CodeCommit available again (DEP-15).** Mentioned in the tool landscape; GitHub and GitLab remain the mainstream choice.
- **Docker Hub (DEP-53, DEP-42).** Automated Builds are deprecated (removal April 2027): build images in CI. Anonymous pull limits still apply, which is one reason labs pull through a Nexus proxy repository.
- **Compose v1 (DEP-29) and Bitnami images (DEP-27).** Use `docker compose` and upstream images for PostgreSQL, RabbitMQ and others.
- **Security tools (DEP-32, DEP-11a, DEP-52).** Semgrep OSS is now Semgrep Community Edition, with Opengrep as a fork. tfsec became `trivy config`. Docker Content Trust is shutting down, and signing moves to Sigstore (taught in C21).
- **Vault and OpenBao (DEP-36).** The OIDC lab uses OpenBao (open-source fork) and notes the Vault licence change.
- **Azure naming (DEP-18).** Entra ID and workload identity federation replace "Azure AD" and stored service-principal secrets in service connections.
- **Others to re-verify when writing.** Nexus Repository OSS was replaced by Community Edition with usage limits. GitLab runner registration tokens are deprecated in favour of runner authentication tokens. Blue Ocean is no longer developed. New Azure DevOps organisations can disable classic pipelines. These are recorded in `open_questions` because they are not yet in the deprecations data.

## Quality and honesty

This is a draft design. No pipeline, lab or command has been executed. Each lab will record exact tool versions (Jenkins LTS, plugin set, Nexus CE, runner and agent versions, action versions) and the free-tier limits in force on the date it is validated.
