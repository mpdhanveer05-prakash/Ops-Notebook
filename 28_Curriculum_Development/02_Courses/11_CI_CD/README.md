# C11 CI/CD Engineering

> Status: **draft** syllabus (v0.1, 2026-11-11). Lessons, labs and assessments are not written yet. Nothing in this course has been tested.
> Part C, DevOps engineering core · Core on DevOps, Platform, DevSecOps and Cloud DevOps paths; recommended on SRE and Cloud · Level: beginner → advanced · About 120 hours

Every change a team makes reaches users through a pipeline. A good one is fast, trustworthy and boring; a bad one is slow, flaky, leaks secrets and ships the wrong thing. In this course you design, build, secure, speed up and troubleshoot delivery pipelines for Brewbase, a realistic multi-language system. You will work in all five tools employers ask for: GitHub Actions, GitLab CI/CD, Jenkins, Azure Pipelines and Bitbucket Pipelines. You will run your own artifact repository (Nexus Repository Community Edition), promote one artifact through dev, staging and production, replace stored credentials with OIDC, and release with blue-green and canary deployments that roll back on their own.

## Who this course is for

- Learners on the DevOps, Platform, DevSecOps and Cloud DevOps paths, where CI/CD is core.
- Engineers targeting Indian IT services and enterprises, where Jenkins and Azure DevOps dominate.
- Developers who maintain pipelines informally and want to design them deliberately and fix them quickly.
- SREs who own release safety and need deployment strategies and automated rollback.

You need C09 (Git) and C10 (DevOps fundamentals). C12 (Docker) is needed before module 2. C06 (Bash) and C05 (Python) are strongly recommended.

## What you will be able to do

- Design a pipeline architecture for a multi-component system and justify every stage.
- Build CI for Node.js, .NET, React and Python services with caching, reports, coverage gates and versioned artifacts.
- Implement and translate pipelines across GitHub Actions, GitLab CI/CD, Jenkins, Azure Pipelines and Bitbucket Pipelines.
- Run Nexus CE as a proxy and hosted repository for npm, NuGet, PyPI and images, and compare it with Artifactory.
- Install, configure as code, secure, operate and troubleshoot Jenkins.
- Promote one immutable artifact through environments with approvals, variables and secrets.
- Replace long-lived credentials with OIDC workload identity.
- Release with rolling, blue-green and canary strategies, and roll back automatically.
- Harden pipelines against the OWASP CI/CD Top 10 and gate releases on security checks.
- Optimise pipelines with measured caching, parallelism and selective execution.
- Diagnose broken pipelines, runners, repositories and deployments systematically.

## How the course is organised

| Module | Title | Lessons | Hours (lessons + labs) |
|---|---|---|---|
| C11-M1 | Pipeline foundations and a first real CI pipeline | C11-L01 to C11-L03 | 6.5 |
| C11-M2 | Build, test and artifact management | C11-L04 to C11-L07 | 10.0 |
| C11-M3 | GitLab CI/CD and Bitbucket Pipelines | C11-L08 to C11-L10 | 7.0 |
| C11-M4 | Jenkins in depth | C11-L11 to C11-L14 | 12.0 |
| C11-M5 | Azure Pipelines | C11-L15 to C11-L17 | 9.5 |
| C11-M6 | Environments, secrets and release management | C11-L18 to C11-L20 | 8.5 |
| C11-M7 | Deployment strategies on containers and VMs | C11-L21 to C11-L24 | 11.5 |
| C11-M8 | Secure, fast, production-grade pipelines | C11-L25 to C11-L29 | 16.0 |

29 lessons, each with a lab. The brief's ten practical items each have a dedicated lab:

| # | Practical item | Lab |
|---|---|---|
| 1 | CI pipeline for a Node.js application | C11-LAB03 (orders-api, GitHub Actions) |
| 2 | CI pipeline for a .NET application | C11-LAB16 (inventory-api, Azure Pipelines) |
| 3 | React front-end pipeline | C11-LAB08 (web, GitLab CI/CD) |
| 4 | Complete CI/CD pipeline using Jenkins | C11-LAB13 (orders-api, Jenkins + Nexus + VMs) |
| 5 | Azure DevOps pipeline | C11-LAB17 (multi-stage YAML with environments and approvals) |
| 6 | Environment-based deployments | C11-LAB18 (dev, staging, production with promotion by digest) |
| 7 | Blue-green deployment | C11-LAB22 |
| 8 | Canary deployment | C11-LAB23 (with Prometheus analysis and self-rollback) |
| 9 | Automated security checks | C11-LAB26 (secrets, dependencies, SAST, images, SBOM) |
| 10 | Production-style pipeline with rollback | C11-LAB28 (stage 1 of project P07) |

From module 2 on, every module has a lab that starts from a broken environment and a symptom: C11-LAB07, C11-LAB10, C11-LAB14, C11-LAB16, C11-LAB19, C11-LAB24 and the eight-scenario capstone C11-LAB29.

The full lesson-by-lesson design is in `Course_Syllabus.md`, generated from `syllabus.yaml`.

## Time

About 120 hours: 81 hours of lessons with labs, about 28 hours of practical assignments and knowledge checks, about 3 hours of account and environment setup, and about 9 hours of skill validations. Projects P04, P07 and P13 are extra. Suggested pace: 10 hours a week for 12 weeks.

## Environment you need

- An Ubuntu 24.04 LTS host or WSL2. 16 GB RAM is recommended (8 GB is the minimum; the Jenkins + Gitea + Nexus stack needs about 6 GB).
- Docker Engine or Podman with Compose v2; Multipass, VirtualBox or Hyper-V for two or three Ubuntu 24.04 VMs.
- Git, Node.js LTS, the .NET LTS SDK and Python 3.12+ for local builds.
- Free accounts on GitHub, GitLab.com, Bitbucket Cloud and Azure DevOps Services. No cloud subscription is needed.

Cost: free. Jenkins (LTS on Java 21), Nexus CE, Gitea, OpenBao, NGINX, Prometheus and every deployment target run locally. Hosted CI services run your jobs on self-hosted runners and agents on your machine wherever their free minutes are tight. Each lab states the free-tier limits it relies on.

## How to study it

1. Learn one tool deeply first (GitHub Actions, modules 1-2), then translate. Keep the concept-mapping diagram (C11-D05) open in modules 3-5.
2. Keep Brewbase in one repository and grow its pipelines lesson by lesson. Later labs build on earlier ones.
3. Do every troubleshooting lab without hints first, and always write the incident note.
4. Never "fix" a pipeline by disabling a test, check or scanner. The skill validations fail you for it.
5. Tear down local stacks between sessions (`docker compose down`) to keep your machine responsive. Keep volumes when a later lab reuses them.
6. Start project P04 after module 1, P13 after module 6 and P07 after module 8.

## Assessment

- Knowledge checks in every lesson, including "read this pipeline" and log-reading questions.
- Five skill validations: CI for an unfamiliar service (junior), Jenkins from an empty controller (intermediate), broken pipelines under time pressure (intermediate), progressive delivery with automated rollback (senior), and securing a delivery workflow (intermediate).
- Projects P04, P07 and P13 (owned by this course) and P12 (owned by C21, continues from C11-L26).

## Where this course leads

- C15 Kubernetes: GitOps and Argo Rollouts take progressive delivery into the cluster.
- C21 DevSecOps: signing, provenance, SLSA and policy build on C11-L25 and C11-L26.
- C13 Terraform: infrastructure pipelines reuse the patterns from modules 6 and 8.
- C22 SRE and C25 Observability: release safety, deployment markers and metric analysis.
- C23 Platform Engineering: reusable pipeline templates and golden paths.

## Status

Draft syllabus written 2026-11-11. Nothing has been written or tested beyond this design. Open questions for the coordinator are listed at the end of `syllabus.yaml`.
