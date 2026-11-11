# Curriculum Design Principles

> Phase 3 input · Written 2026-11-11 · Binding for everyone writing syllabuses, lessons, labs, projects and assessments in `28_Curriculum_Development`.
> Based on: `Existing_Research_Analysis.md`, `Curriculum_Gap_Analysis.md`, `Reference_Website_Analysis.md`, and the master prompt.

## 1. Educational principles

1. **Original teaching, researched foundations.** We study the verified resources, cross-check at least two authoritative sources per technical claim, and then explain in our own words with our own examples, diagrams, labs and questions. External resources appear only in *Further Learning*, and a learner never needs them to understand a lesson.
2. **Problem first.** Every lesson opens with a real operational problem and only then introduces the technology that solves it.
3. **How it works, why, how to build it, how to break it, how to run it.** Each lesson covers mechanism, motivation, implementation, troubleshooting and production operation.
4. **Build it small, then use the real tool** (reference pattern P1). Where it teaches the mechanism, learners first do the job by hand (a shell loop, a raw `curl`, a hand-written manifest) and then with the industry tool (systemd timer, SDK, Helm).
5. **Assume nothing, define everything.** Terms are defined before use. Analogies are allowed, but must be followed by the accurate technical explanation.
6. **Depth over count.** No artificial lesson counts. One lesson = one meaningful capability, usually 60-180 minutes including its lab. Split only when a topic has two separable outcomes.
7. **Evidence of skill.** Knowledge checks (quizzes) are separate from skill validation (working systems checked by scripts and rubrics). Completing lessons alone never marks a learner job-ready.
8. **Job-market weighted.** Topics that the 381 postings rank as core (Kubernetes, Python, a cloud, Terraform, Linux, networking, troubleshooting, incident response, Docker, CI/CD, observability) get the most depth and practice. Hype topics are specialisations.
9. **Currency is part of correctness.** Use current, supported technologies. When something was retired or renamed (see `00_Master_Research/Deprecated_And_Changed_Technologies.md`), teach the replacement and add a short "What changed" note so learners can read older tutorials safely.
10. **Vendor-neutral voice.** Our material is not endorsed by AWS, Microsoft, Google, the CNCF, HashiCorp or anyone else, and never implies it.

## 2. Structure

```
Part (A-F) → Course (C01-C28) → Module (Cnn-Mk) → Lesson (Cnn-Lxx) → Lab (Cnn-LABxx)
                                                     ↘ Diagram (Cnn-Dxx)
Projects (P01-P24) and Assessments sit across courses. Career paths are views over courses and projects.
```

### 2.1 Parts

| Part | Courses | Role |
|---|---|---|
| A. IT foundations | C01 | Shared by everyone; zero-knowledge entry |
| B. Technical foundations | C02-C09 | Shared core (Linux, networking, Python, Bash, Git) plus Microsoft track (C03, C07) and Go (C08) |
| C. DevOps engineering core | C10-C15 | DevOps fundamentals, CI/CD, Docker, IaC, Ansible, Kubernetes |
| D. Cloud engineering | C16-C20 | Vendor-neutral fundamentals, AWS, Azure, GCP, multi/hybrid |
| E. Specialisations | C21-C27 | DevSecOps, SRE, Platform, Infrastructure, Observability, Distributed Systems, FinOps |
| F. Emerging | C28 | MLOps, AI infrastructure, advanced cloud-native. Never a prerequisite for a first job |

### 2.2 Identifiers (never renumber)

| Item | Format | Example |
|---|---|---|
| Course | `Cnn` (folder `nn_Name`) | `C15` → `02_Courses/15_Kubernetes` |
| Module | `Cnn-Mk` | `C15-M3` |
| Lesson | `Cnn-Lxx` (sequential through the course, not reset per module) | `C15-L07` |
| Lab | `Cnn-LABxx` (normally matches its lesson number) | `C15-LAB07` |
| Diagram | `Cnn-Dxx` | `C15-D02` |
| Course skill validation | `Cnn-SVk` | `C15-SV2` |
| Project | `Pnn` | `P10` |
| Deprecation reference | `DEP-nn` (from the research data) | `DEP-04` |
| Further-reading resource | research `key` | `k8s_docs` |

If a lesson is removed, its ID is retired, never reused. New lessons append (`C15-L23`) and are placed in sequence by their module.

### 2.3 Levels

| Lesson level | Learner can... |
|---|---|
| **Foundation** | follow along with no prior IT knowledge |
| **Beginner** | use the tool for standard tasks with guidance |
| **Intermediate** | build and troubleshoot it independently |
| **Advanced** | design and operate it in production, handle failure modes |
| **Specialist** | make architecture and organisation-level decisions; niche depth |

Assessment competency levels (master prompt §13) map to these: Beginner ↔ Foundation/Beginner, **Junior Engineer** ↔ Beginner-Intermediate, **Intermediate Engineer** ↔ Intermediate, **Senior Engineer** ↔ Advanced, **Specialist / Advanced Engineer** ↔ Specialist.

## 3. Lesson standard

Every lesson file follows the 14-section template in `01_Master_Curriculum/Lesson_Template.md`, in this order: 1 Introduction · 2 Prerequisites · 3 Learning objectives · 4 Conceptual explanation (with Key terms table) · 5 Architecture and working principles · 6 Real-world engineering examples · 7 Technical demonstration · 8 Hands-on lab · 9 Common mistakes and troubleshooting · 10 Best practices · 11 Knowledge check · 12 Practical assignment (hints and solution in separate collapsible sections or files) · 13 Summary · 14 Further learning.

Learning objectives use measurable verbs (explain, compare, configure, deploy, diagnose, design, justify), never "understand" or "learn about".

## 4. Topic ownership

One course **owns** each topic: it teaches it in depth. Other courses **use** it, with a one-paragraph refresher and a link to the owning lesson. This prevents 28 courses re-teaching the same thing and lets learners on different paths skip what they know.

| Topic | Owner | Others use it as |
|---|---|---|
| Computer architecture, OS concepts, processes/threads, virtualisation concepts, client-server, SDLC, data and databases basics | C01 | refresher |
| Linux administration, Linux security/hardening basics, systemd, Linux performance tools, Linux boot | C02 | C24 adds fleet-scale hardening (CIS) |
| Windows Server administration, AD DS/DNS/DHCP/IIS as an administrator, Windows hardening basics | C03 | C24 adds enterprise design (multi-site AD, HA, DR) |
| Protocols (OSI/TCP-IP, IP, subnetting, DNS, DHCP, TCP/UDP, HTTP, TLS, SSH), routing/switching/NAT/firewalls/VPN, load balancing and reverse proxies (NGINX/HAProxy), CDN concepts, packet analysis, network troubleshooting | C04 | C15 owns cluster networking; C16-C19 own cloud network implementations |
| Python programming, REST API clients, webhooks, Python testing, cloud SDK basics | C05 | everywhere automation is needed |
| Bash scripting, regex, text processing (grep/sed/awk), command-line JSON/YAML (`jq`/`yq`), **YAML and JSON syntax primer** | C06 | C11, C14, C15 rely on the YAML primer |
| PowerShell (language, remoting, modules, Az module) | C07 | C03, C18, C24 |
| Go (language, CLIs, HTTP services, concurrency for tooling) | C08 | C23, C26 optional extensions |
| Git, branching strategies, pull/merge requests, tags, semantic versioning, GitHub/GitLab/Bitbucket Cloud repository features | C09 | C11 builds pipelines on it |
| DevOps culture, CALMS, flow, feedback, **DORA metrics**, value-stream thinking | C10 | C23 owns developer productivity measurement (SPACE, platform metrics) |
| CI/CD design, pipeline tools (Jenkins, GitHub Actions, GitLab CI, Azure Pipelines, Bitbucket Pipelines), artifact repositories (Nexus, Artifactory), **pipeline secrets and OIDC**, release management, **deployment strategies (blue-green, canary, rollback) on VMs/containers** | C11 | C15 adds Kubernetes-native progressive delivery |
| Containers, images, Dockerfiles, Compose, registries, **image hardening basics** (non-root, minimal base, a first scan) | C12 | C21 owns supply-chain security |
| IaC principles, Terraform/OpenTofu (deep), Pulumi/CloudFormation/Bicep (comparative), state, modules, drift, Packer images, **IaC testing and static scanning in pipelines** | C13 | C17-C19 use Terraform in labs; C21 owns org-wide policy as code |
| Configuration management with Ansible (inventories, playbooks, roles, Vault, Molecule, AWX status) | C14 | C24 |
| Kubernetes (everything in-cluster): objects, cluster networking (CNI, Services, Gateway API), storage, Helm, Kustomize, RBAC, Pod Security Admission, NetworkPolicy, scheduling, autoscaling, operators/CRDs, **GitOps with Argo CD/Flux**, Kubernetes progressive delivery (Argo Rollouts), cluster administration and troubleshooting, **managed Kubernetes compared** | C15 | C17-C19 own vendor-specific managed-cluster provisioning; C23 uses GitOps at platform scale |
| Vendor-neutral cloud: service/deployment models, regions/AZs, shared responsibility, cloud network architecture, IAM concepts, HA, **DR concepts (RTO/RPO)**, cloud cost concepts, Well-Architected-style reviews | C16 | C17-C20 |
| AWS / Azure / GCP services, including their managed Kubernetes, IAM, networking, serverless, managed databases, monitoring, cost tools | C17 / C18 / C19 | C20, C27 |
| Multi-cloud and hybrid: strategy, migration, cross-cloud networking, identity federation, portability, governance | C20 | |
| Secure SDLC, SAST/DAST/SCA, secret scanning, SBOM, signing, SLSA, vulnerability management, OWASP, Zero Trust, **policy as code (OPA/Gatekeeper, Kyverno, Conftest)**, Vault/OpenBao, runtime security (Falco), compliance, **security incident response** | C21 | C11, C12, C13, C15 run single scanners in their pipelines |
| SRE principles, SLIs/SLOs/SLAs, error budgets, toil, alerting philosophy, **incident management and postmortems**, on-call, capacity planning, **DR testing and game days**, chaos engineering, performance engineering (USE/RED, load testing) | C22 | C25 implements the alerts; C26 owns system design |
| Platform engineering, IDPs, platform as a product, Backstage, golden paths, self-service infra (Crossplane), multi-tenancy, platform governance, developer productivity metrics | C23 | |
| Enterprise infrastructure: hypervisors (Hyper-V, KVM/Proxmox, VMware concepts), storage (RAID, LVM, SAN/NAS, object), **backup and restore engineering**, enterprise AD/DNS/DHCP design, HA clustering, fleet hardening (CIS), enterprise operations | C24 | C22 uses backups in DR drills |
| Observability: metrics, logs, traces, OpenTelemetry, Prometheus, Grafana, Loki, Elastic/OpenSearch, Jaeger v2/Tempo, alert rule mechanics, dashboards, commercial platforms compared (Datadog, New Relic) | C25 | C22 defines what to alert on |
| Distributed systems theory, microservices, event-driven design, Kafka, RabbitMQ, Redis/Valkey, API gateways, service mesh (Istio, Linkerd), caching, fault tolerance, **system design** | C26 | C22 uses NALSD practice |
| FinOps: framework, allocation, budgets, commitments (RIs, savings plans, CUDs), rightsizing, Kubernetes cost (OpenCost), unit economics, cost-aware architecture | C27 | C16-C19 teach their native cost tools |
| MLOps, AI/LLM infrastructure, GPU scheduling, model serving and monitoring, data platform infrastructure, advanced Kubernetes operations, modern platform architecture | C28 | |

**Rule:** if you need a topic you do not own, write `Refresher: <one paragraph>` and link to the owner lesson ID. If the owner course doesn't yet teach what you need, record it under `open_questions` in your syllabus. Don't teach it yourself.

## 5. Practical lab standard

### 5.1 Environment tiers (declare one per lab)

| Tier | Code | Examples | Cost |
|---|---|---|---|
| Browser only | `browser` | Online playgrounds that exist today (e.g. Killercoda, iximiuz free tier), packet-capture files we provide | Free |
| Local machine | `local` | Terminal on the learner's OS, WSL2 | Free |
| Local VM | `local-vm` | Ubuntu Server 24.04 LTS / Rocky Linux 9 in VirtualBox, Hyper-V, UTM or Multipass; Windows Server evaluation VM | Free |
| Local containers | `local-containers` | Docker Engine or Podman, Compose v2 | Free |
| Local Kubernetes | `local-k8s` | kind, k3d or minikube | Free |
| Free SaaS developer platform | `saas-free` | GitHub, GitLab.com, Bitbucket Cloud, Azure DevOps Services on free plans (repositories, hosted CI minutes) | Free within plan limits; **state the limits and the date checked** |
| Cloud free tier | `cloud-free` | AWS / Azure / GCP free tiers and always-free services | Free if cleaned up; **cost box required** |
| Cloud paid | `cloud-paid` | Anything that can't fit the free tier (managed K8s control planes, NAT gateways, GPUs) | **Cost estimate and cleanup required; always optional** |

**Browser practice.** Separately from the lab tier, a lesson may carry a `browser:` field: a zero-setup version that runs entirely in the learner's browser with no servers, accounts or cost (in-browser Linux terminal, Python, SQL, checkers, simulations, drills). It is `full` when the whole lab can be done there and `practice` when it is a companion to the real lab. See `01_Master_Curriculum/Browser_Practice_Strategy.md`.

**Local first.** If a lab can run locally, it must. Cloud labs include: an estimated cost, a budget-alert step, and cleanup commands with a verification step ("the resource list is empty").

### 5.2 Reference baseline (pin and record versions in each lab)

- Host: 8 GB RAM minimum, 16 GB recommended, 40 GB free disk. Low-spec learners get a browser alternative where one exists.
- Linux: **Ubuntu Server 24.04 LTS** (primary), Rocky Linux 9 (RHEL family). Never CentOS 7/Stream 8 or Ubuntu 20.04 (retired).
- Windows: Windows Server 2025 (or 2022) **evaluation** ISO; Windows 11 client for RSAT.
- Containers: Docker Engine / Docker Desktop alternatives (Podman, Rancher Desktop) noted; Compose v2 (`docker compose`).
- Kubernetes: a currently supported minor release (record it); kind for most labs.
- IaC: Terraform and OpenTofu; examples must run on both unless a difference is the point.
- Every lab lists the exact versions it was written against.

### 5.3 Lab sections (required)

Objective · Environment tier and cost · Prerequisites · Tools (with versions) · Architecture sketch · Steps (each with command, expected output, explanation) · Validation (a command or script whose output proves success) · Troubleshooting (symptom → cause → fix) · Cleanup (with verification) · Stretch goals.

### 5.4 Troubleshooting labs ("break the machine")

At least one lab per technical course starts from a **deliberately broken environment** and a symptom ("the site returns 502"), not from instructions. We provide a setup script that introduces the fault. The learner diagnoses it, fixes it and writes a short incident note.

## 6. The reference application

To keep examples coherent across courses, labs and projects use one original sample system, specified in `01_Master_Curriculum/Reference_Application.md`: **Brewbase**, a coffee-shop ordering system made of a React web front end, a Node.js orders API, a .NET inventory API, a Python worker, PostgreSQL, Valkey (Redis-compatible) cache and a RabbitMQ queue. Courses use the parts they need: one service for Docker basics, the whole system for Kubernetes, observability, SRE incidents and distributed-systems labs. Writing the application code is a separate later deliverable; syllabuses may reference its components.

## 7. Diagrams

- Source in **Mermaid** (`.mmd`) where possible, otherwise SVG we draw ourselves. Never copied or traced from books, vendor docs or other sites.
- Each diagram has: ID, title, what it represents, labelled components, a numbered flow explanation, alt text (one or two sentences), the lessons that use it.
- Use consistent names (the same component has the same label everywhere).

## 8. Assessments

| Type | Where | Purpose |
|---|---|---|
| Knowledge check | Each lesson §11 | Multiple-choice, conceptual, scenario and practical questions with explained answers |
| Practical assignment | Each lesson §12 | Independent task with requirements and acceptance criteria; hints and solution kept separate |
| Course skill validation | `Cnn-SVk` in each course | Timed, environment-based task checked by a script or rubric at a stated competency level |
| Project acceptance | `04_Projects/Pnn` | Staged acceptance tests and a portfolio review rubric |
| Job-readiness gate | `07_Career_Roadmaps/*` Stage 7 | Combination of skill validations, projects, troubleshooting scenarios, system design and interview practice |

## 9. Originality and copyright rules

1. Do not copy or closely paraphrase books, courses, documentation, blog posts or other sites, including sentence-by-sentence paraphrase of a single source.
2. Short quotations (under 15 words) only when the exact wording matters (e.g. a spec term), with attribution.
3. Code examples are written by us. Where an official minimal example is the only correct form (e.g. a required config key), write it from understanding, not by pasting, and keep it minimal.
4. Respect licences: Apache/MIT examples may be adapted with attribution; CC BY-SA material is not adapted into our content.
5. Vendor names are used descriptively. No vendor logos.
6. Mark anything that needs licensing before redistribution (fonts, images, datasets) in the content's quality record.

## 10. Content status workflow

| Status | Meaning | Who/what moves it forward |
|---|---|---|
| `planned` | Listed in a syllabus; no content | Author starts writing |
| `draft` | Written; not reviewed | Peer or self review against the checklist in `10_Content_Quality_Reviews` |
| `reviewed` | Accuracy, structure and originality checked | Someone executes every command and lab |
| `validated` | **Every command and lab was actually run**, with the date, OS and tool versions recorded | Final editorial pass |
| `ready` | Ready for publication | — |

**Never mark content `validated` unless it was executed.** Syllabuses produced in this phase are `draft`.

## 11. Costs and accessibility of learning

- Total required spend to complete the core curriculum: **zero** (local labs and free tiers). Paid options are always optional and flagged.
- Plain English, short sentences, terms defined; content structured so it can later be translated.
- Every diagram has alt text; no information conveyed by colour alone.
