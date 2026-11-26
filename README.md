# Ops Notebook — DevOps, SRE, Cloud & Platform Engineering

A complete, free learning library covering everything from IT fundamentals to advanced platform engineering. 28 structured courses, 600+ lessons, hands-on labs, career roadmaps, and a full-featured learning website — all in one repo.

**[Live Website →](https://mpdhanveer05-prakash.github.io/Ops-Notebook/)**

---

## Quick Start

| I want to... | Go here |
|---|---|
| **Browse the website** | [mpdhanveer05-prakash.github.io/Ops-Notebook](https://mpdhanveer05-prakash.github.io/Ops-Notebook/) |
| **Jump to a specific course** | [28_Curriculum_Development/02_Courses/](28_Curriculum_Development/02_Courses/) |
| **Follow a career path** | [28_Curriculum_Development/07_Career_Roadmaps/](28_Curriculum_Development/07_Career_Roadmaps/) |
| **Do hands-on labs** | [28_Curriculum_Development/03_Practical_Labs/](28_Curriculum_Development/03_Practical_Labs/) |
| **Prep for interviews** | [28_Curriculum_Development/08_Interview_Preparation/](28_Curriculum_Development/08_Interview_Preparation/) |
| **Choose a certification** | [27_Certifications/](27_Certifications/README.md) |
| **See all 250+ resources** | [00_Master_Research/Complete_Resource_Catalogue.md](00_Master_Research/Complete_Resource_Catalogue.md) |
| **Run the site locally** | [Site setup](#running-the-site-locally) |

---

## 28 Courses — Full Map

All courses live in [`28_Curriculum_Development/02_Courses/`](28_Curriculum_Development/02_Courses/). Each folder contains numbered lesson files with concepts, examples, exercises, and lab references.

| # | Course | Level | Topics |
|---|---|---|---|
| C01 | [IT Fundamentals](28_Curriculum_Development/02_Courses/01_IT_Fundamentals/) | Beginner | Hardware, OS basics, networking concepts, cloud intro |
| C02 | [Linux Administration](28_Curriculum_Development/02_Courses/02_Linux_Administration/) | Beginner–Mid | Shell, filesystem, users, processes, systemd, scripting |
| C03 | [Windows Server](28_Curriculum_Development/02_Courses/03_Windows_Server/) | Beginner–Mid | AD, DNS, DHCP, PowerShell, Group Policy, IIS |
| C04 | [Networking](28_Curriculum_Development/02_Courses/04_Networking/) | Beginner–Mid | TCP/IP, routing, switching, VPN, load balancing, DNS |
| C05 | [Python for DevOps](28_Curriculum_Development/02_Courses/05_Python/) | Beginner–Mid | Scripting, automation, APIs, data processing, testing |
| C06 | [Bash Scripting](28_Curriculum_Development/02_Courses/06_Bash/) | Beginner–Mid | Shell scripting, cron, pipelines, text processing |
| C07 | [PowerShell](28_Curriculum_Development/02_Courses/07_PowerShell/) | Beginner–Mid | Automation, remoting, DSC, Azure CLI integration |
| C08 | [Go for DevOps](28_Curriculum_Development/02_Courses/08_Go/) | Intermediate | CLI tools, concurrency, cloud-native tooling, testing |
| C09 | [Git & Version Control](28_Curriculum_Development/02_Courses/09_Git/) | Beginner | Branching, merging, rebasing, workflows, GitHub/GitLab |
| C10 | [DevOps Fundamentals](28_Curriculum_Development/02_Courses/10_DevOps_Fundamentals/) | Beginner | Culture, DORA metrics, pipelines, agile, SLOs |
| C11 | [CI/CD](28_Curriculum_Development/02_Courses/11_CI_CD/) | Intermediate | GitHub Actions, GitLab CI, Jenkins, ArgoCD, pipelines |
| C12 | [Docker & Containers](28_Curriculum_Development/02_Courses/12_Docker/) | Intermediate | Images, networking, volumes, Compose, security, registry |
| C13 | [Terraform & IaC](28_Curriculum_Development/02_Courses/13_Terraform_And_IaC/) | Intermediate | HCL, state, modules, workspaces, Pulumi, CDK |
| C14 | [Ansible](28_Curriculum_Development/02_Courses/14_Ansible/) | Intermediate | Playbooks, roles, inventory, Vault, AWX, collections |
| C15 | [Kubernetes](28_Curriculum_Development/02_Courses/15_Kubernetes/) | Intermediate–Adv | Workloads, networking, storage, security, Helm, GitOps |
| C16 | [Cloud Fundamentals](28_Curriculum_Development/02_Courses/16_Cloud_Fundamentals/) | Beginner | Compute, storage, networking, pricing, shared model |
| C17 | [AWS](28_Curriculum_Development/02_Courses/17_AWS/) | Intermediate | EC2, EKS, IAM, VPC, RDS, Lambda, CDK, well-architected |
| C18 | [Azure](28_Curriculum_Development/02_Courses/18_Azure/) | Intermediate | AKS, Azure DevOps, Entra ID, Bicep, networking |
| C19 | [Google Cloud](28_Curriculum_Development/02_Courses/19_Google_Cloud/) | Intermediate | GKE, Cloud Run, Anthos, BigQuery, IAM, Terraform |
| C20 | [Multi-Cloud](28_Curriculum_Development/02_Courses/20_Multi_Cloud/) | Advanced | Strategy, Crossplane, service mesh, cost, governance |
| C21 | [DevSecOps](28_Curriculum_Development/02_Courses/21_DevSecOps/) | Intermediate–Adv | SAST/DAST, supply chain, secrets, policy-as-code, SBOM |
| C22 | [Site Reliability Engineering](28_Curriculum_Development/02_Courses/22_SRE/) | Advanced | SLOs/SLIs/error budgets, toil, incident response, chaos |
| C23 | [Platform Engineering](28_Curriculum_Development/02_Courses/23_Platform_Engineering/) | Advanced | IDPs, Backstage, golden paths, Crossplane, self-service |
| C24 | [Infrastructure Engineering](28_Curriculum_Development/02_Courses/24_Infrastructure_Engineering/) | Advanced | Bare metal, cgroups, eBPF, networking stack, storage |
| C25 | [Observability](28_Curriculum_Development/02_Courses/25_Observability/) | Advanced | OpenTelemetry, tracing, metrics, logs, Grafana, profiling |
| C26 | [Distributed Systems](28_Curriculum_Development/02_Courses/26_Distributed_Systems/) | Advanced | Consensus, CRDTs, event sourcing, CAP, service mesh |
| C27 | [FinOps](28_Curriculum_Development/02_Courses/27_FinOps/) | Intermediate–Adv | Cloud cost, unit economics, tagging, OpenCost, chargeback |
| C28 | [Advanced Engineering](28_Curriculum_Development/02_Courses/28_Advanced_Engineering/) | Expert | Compilers, kernel internals, WASM, hardware/software co-design |

---

## Career Paths

Pre-mapped learning sequences for specific roles:

| Role | Path |
|---|---|
| DevOps Engineer | C01 → C02 → C09 → C10 → C11 → C12 → C13 → C15 → C17/C18 |
| Site Reliability Engineer | C10 → C15 → C22 → C25 → C26 |
| Platform Engineer | C15 → C13 → C23 → C11 → C21 |
| Cloud Architect | C16 → C17 → C18 → C19 → C20 → C13 |
| DevSecOps Engineer | C10 → C11 → C21 → C15 → C13 |
| Infrastructure Engineer | C02 → C04 → C15 → C24 → C22 |
| FinOps Analyst | C16 → C17/C18/C19 → C27 |

Full roadmaps with week-by-week breakdowns: [28_Curriculum_Development/07_Career_Roadmaps/](28_Curriculum_Development/07_Career_Roadmaps/)

---

## Hands-On Labs

All labs in [`28_Curriculum_Development/03_Practical_Labs/`](28_Curriculum_Development/03_Practical_Labs/). Lab scenarios cover real-world tasks — Kubernetes troubleshooting, Terraform provisioning, CI pipeline debugging, incident response, and more.

---

## Research Library

The underlying research that produced these courses (250+ verified resources, job market analysis, deprecation tracking):

| Resource | Description |
|---|---|
| [Executive Summary](00_Master_Research/Executive_Summary.md) | Key findings in one page |
| [Complete Resource Catalogue](00_Master_Research/Complete_Resource_Catalogue.md) | All 250+ resources with ratings and notes |
| [Job Market Analysis](00_Master_Research/Job_Market_Skills_Analysis.md) | Most-demanded skills by role, 2025–2026 |
| [Deprecated Technologies](00_Master_Research/Deprecated_And_Changed_Technologies.md) | What to avoid and what replaced it |

Subject research folders: `01_Foundations` through `27_Certifications` — each has a README, curated resources, and cross-references.

---

## Running the Site Locally

```bash
cd site
npm install
npm run data        # generates data files from curriculum
npm run dev         # dev server at http://localhost:3000
```

For a production build:

```bash
npm run build       # outputs to site/out/
npm run serve       # serves the static output at http://localhost:4173
```

Requires Node.js 20+ and Python 3.11+ (for `npm run data`).

---

## Repo Structure

```
Ops-Notebook/
├── 00_Master_Research/        # Research findings, resource catalogue, job market data
├── 01_Foundations/            # Subject-area research modules (01–27)
│   ...
├── 27_Certifications/
├── 28_Curriculum_Development/ # All courses, labs, projects, assessments
│   ├── 02_Courses/            # 28 course folders (C01–C28)
│   ├── 03_Practical_Labs/     # Scenario-based lab exercises
│   ├── 04_Projects/           # Portfolio project guides
│   ├── 06_Assessments/        # Quizzes and skill checks
│   ├── 07_Career_Roadmaps/    # Role-specific learning paths
│   └── 08_Interview_Preparation/
└── site/                      # Next.js learning website (GitHub Pages)
```

---

## License

Content is for educational use. All referenced tools and technologies belong to their respective owners.
