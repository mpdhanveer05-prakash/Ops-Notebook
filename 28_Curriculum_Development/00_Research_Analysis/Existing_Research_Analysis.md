# Existing Research Analysis

> Phase 1 deliverable · Written 2026-11-11 · Source: `C:\Users\dhanveerp\Pictures\DevOps` (folders `00`-`27`, `_build` data and scripts)
> Purpose: understand what the research library contains, so the original curriculum in `28_Curriculum_Development` builds on it instead of repeating it.

## 1. What the library is, and what it is not

The library is a **verified map of the free learning ecosystem**. It is not teaching material.

| It contains | It does not contain |
|---|---|
| 250 core resources + 69 verified reserves, each with 27 metadata fields (type, level, theory/practice, cost, stage, outcomes, why recommended, caveats, verification evidence) | Explanations written by us |
| 20 module guides (`01`-`20`): overview, concept list, ordered resource table, 5-6 exercise one-liners, related project IDs, career relevance, core vs optional, outdated-tutorial warnings | Lessons, worked examples, diagrams, labs with steps, expected output or troubleshooting |
| 7 career paths × 7 stages, each stage with a focus line, resource keys, project IDs and one exit-criteria sentence | Assessments that test whether exit criteria were met |
| 25 portfolio project briefs (B1-B6, I1-I9, A1-A10), each with skills, prerequisites, a one-paragraph build description, time, cost and value | Architecture, repository structure, staged implementation, acceptance tests, failure scenarios |
| Job-market analysis of 381 postings (276 international, 105 India) with per-skill frequencies by company group and role family | Mapping from skills to measurable competencies |
| 93 certifications checked against official pages; 85 deprecations and 35 platform-status checks | Practice questions |
| 10 interview topic areas with "what is tested" and a six-week plan | A question bank, model answers or scenarios |

**Implication:** every artefact the master prompt asks for (lessons, labs, diagrams, projects, assessments) has to be newly written. The research gives us scope, sequence, priorities, technical currency and further-reading links.

## 2. Inventory

### 2.1 Resource catalogue (`Complete_Resource_Catalogue.csv`, `_build/data/res_*.txt`)

| Measure | Value |
|---|---|
| Core resources | 250 (227 completely free, 3 free content with possible cloud cost, 19 freemium, 1 paid) |
| Reserve (verified, outside the core) | 69 |
| Excluded (retired or unverifiable) | 10 |
| Nature | 80 theoretical · 82 practical · 88 combined |
| Level | 42 Beginner · 70 Beginner-Intermediate · 55 Intermediate · 67 Intermediate-Advanced · **14 Advanced** · 2 all levels |
| Types | 91 official docs · 18 standards · 22 courses · 7 video courses · 14 books · 9 papers · 19 lab platforms · 20 repos/projects · 14 blogs/conference/community, plus tutorials and references |
| Verification | HTTP GET with title capture, GitHub API, YouTube oEmbed; 9 bot-blocking sites corroborated through the search index; certificate validation never disabled |

Each resource has a **stable key** (e.g. `k8s_docs`), a counter-based display ID (`M08-001`), a primary module and "also relevant" modules.

### 2.2 Coverage by curriculum topic

Keyword match over name, technology, topics and description of the 250 core resources. Matches overlap (one resource can count for several topics), and keyword matching is approximate, so treat these as indicative.

| Topic | Resources | With hands-on practice | Comment |
|---|---|---|---|
| Kubernetes | 64 | 34 | Strongest area; many intermediate-advanced |
| Networking | 64 | 18 | Broad, strong theory |
| Docker / containers | 52 | 22 | Strong |
| Linux | 40 | 12 | Strong; troubleshooting labs (SadServers, Bandit) |
| CI/CD (generic) | 38 | 16 | GitHub Actions / GitLab well covered |
| Observability | 35 | 14 | Prometheus, Grafana, OpenTelemetry, Loki |
| DevSecOps | 31 | 15 | OWASP, Trivy, Semgrep, Checkov, Vault, Sigstore |
| Infrastructure (storage, backup, DR, VMware) | 30 | 4 | Mostly theory; few labs |
| SRE | 29 | 6 | Google SRE books; few hands-on incident drills |
| Distributed systems | 29 | 9 | Strong theory (Raft, DDIA notes, Builders' Library); few labs |
| AWS / Azure / GCP | 27 / 22 / 16 | 10 / 5 / 7 | Azure practice is weak since the Microsoft Learn sandboxes ended |
| Git | 24 | 7 | Good |
| Terraform / OpenTofu | 16 | 10 | Good |
| FinOps | 15 | 7 | Adequate |
| Python | 14 | 9 | Generic Python; little DevOps-specific automation |
| Go | 13 | 8 | Generic Go; little infrastructure tooling |
| Platform engineering | 11 | 2 | Mostly theory |
| GitOps (Argo CD / Flux) | 11 | 5 | Adequate |
| Bash scripting | 10 | 4 | Adequate |
| Windows Server / PowerShell / AD | 8 | 1 | **Thin** |
| Cloud fundamentals (vendor-neutral) | 8 | 0 | **No practice** |
| Ansible | 6 | 3 | Thin |
| DevOps culture / DORA | 5 | 0 | Theory only |
| Jenkins / Azure DevOps / Bitbucket / Nexus+Artifactory | 5 / 3 / 1 / 2 | 3 / 0 / 0 / 0 | **Thin** for tools the master prompt names |
| Pulumi / CloudFormation / Bicep | 1 / 2 / 1 | 0 / 1 / 0 | **Thin** |
| Multi / hybrid cloud | 9 | 2 | Mostly theory |
| MLOps / AI infrastructure | 1 | 1 | **Gap** (already flagged by the research) |

### 2.3 Career paths (`26_Career_Learning_Paths`)

- Seven paths: DevOps, SRE, Platform, Cloud, DevSecOps, Infrastructure, Cloud DevOps.
- **Stages 1-2 are identical across all seven** (`COMMON_S1`, `COMMON_S2` in `content_paths.py`): computer fundamentals, then Linux + Bash, networking, Python and Git.
- Stages 3-7 differ by role. Stage 5 = portfolio projects, Stage 6 = production readiness, Stage 7 = interviews and optional certification.
- Each stage has exactly one exit-criteria sentence. These are good competency statements but have no assessment attached.
- Expectations by level (junior / mid / senior) are documented once and shared.

### 2.4 Projects (`22_GitHub_Projects`, `content_projects.py`)

25 briefs: **B1-B6** beginner, **I1-I9** intermediate, **A1-A10** advanced. (Earlier summaries said 24; the data has 25.) Each has skills, prerequisites, reference keys, a build paragraph, time, cost and portfolio value. These map closely onto the 24 projects the master prompt lists, so they become the seed for `04_Projects` (§5 of the gap analysis gives the mapping).

### 2.5 Job-market evidence (`Job_Market_Skills_Analysis.md`, `_build/job_market_*.json`)

Skills that should anchor the mandatory core (share of postings, international / India):

| Skill | Intl | India | Curriculum consequence |
|---|---|---|---|
| Kubernetes | 58.7% | 76.2% | Core for DevOps, SRE, Platform, Cloud DevOps |
| Python | 59.8% | 66.7% | Core language for every path |
| Go | 55.1% | 36.2% | Recommended for SRE / Platform |
| AWS | 49.3% | 58.1% | Default first cloud |
| Azure | 29.3% | 41.0% | First cloud for IT-services / Microsoft-centric targets |
| GCP | 33.3% | 31.4% | Optional second cloud |
| Terraform / OpenTofu | 35.9% | 61.9% | Core IaC |
| Networking | (generic) | 69.5% | Core, heavily interviewed |
| Distributed systems / system design | 46.0% / 38.4% | 69.5% | Required from mid level |
| Troubleshooting | 43.8% | 61.0% | Core; must be practised, not read |
| Incident response / on-call | 47.1% / 38.8% | 55.2% | Core at product companies |
| Docker | 37.3% | 40.0% | Assumed baseline |
| Linux / Bash | 26.8% (38% of SRE) / – | 41.0% / 39.0% | Under-counted because assumed; mandatory |
| Jenkins | low | 36.2% | Needed for Indian IT services |
| Prometheus / Grafana | ~14% / ~12% | 35.2% / 36.2% | Observability baseline |
| Argo CD / GitOps | ~12% | 25.7% | Common at product companies |
| Helm / Ansible / GitHub Actions | – | 23.8% / 22.9% / 21.0% | Learn with the related core |
| IAM / RBAC | 17.8% | 31.4% | Security baseline in every path |
| SLOs / error budgets | 14.1% | 24.8% | SRE specialisation |
| Internal developer platforms | 35.5% | 22.9% | Platform specialisation |
| AI-assisted engineering / GPU infra | 31.2% | 33.3% | Emerging; keep separate from the core |
| OpenTelemetry, service mesh, chaos, policy-as-code, eBPF | rare | ≤11% | Specialisation only |
| DevSecOps scanners | rare | 1-3 postings | Matter for DevSecOps roles only |

Other findings that shape design:
- **No posting made a certification mandatory.** Certifications become optional, after projects.
- **Junior roles are scarce** and are tested on fundamentals and troubleshooting, not tool lists. That argues for depth in Linux, networking and debugging before breadth in tools.
- India: "DevOps Engineer" is the services title and leans on Jenkins, Azure, Ansible; "SRE" is the product/GCC title.

### 2.6 Currency (`Deprecated_And_Changed_Technologies.md`, `_build/deprecations.json`)

85 verified changes. The ones that most affect what we teach:

| Area | Change | What we teach instead |
|---|---|---|
| Kubernetes ingress | Community **ingress-nginx retired** (no patches after March 2026) | Gateway API with a maintained implementation; mention other maintained Ingress controllers |
| Kubernetes | dockershim, PodSecurityPolicy retired; Endpoints API deprecated; cgroup v1 deprecated; Dashboard archived; IPVS mode deprecated; `k8s.gcr.io` and `apt/yum.kubernetes.io` replaced | containerd/CRI, Pod Security Admission, EndpointSlice, cgroup v2, Headlamp, `registry.k8s.io`, `pkgs.k8s.io` |
| Labs | Katacoda, **Play with Docker / Play with Kubernetes** shut down; **Microsoft Learn free sandboxes** retired | Local labs (VMs, kind, k3d, minikube, Docker Desktop alternatives), Killercoda, iximiuz free tier, cloud free tiers with cost warnings |
| Docker | Compose v1 retired; Docker Content Trust deprecated; Hub pull limits; Bitnami images changed | `docker compose` v2, Sigstore/cosign, official/vendor images |
| IaC | HashiCorp BSL licence; Terraform Cloud → HCP Terraform; tfsec → Trivy; driftctl, Terrascan, CDKTF archived; Google Deployment Manager deprecated; Azure Blueprints deprecated | Terraform **and** OpenTofu side by side, Trivy/Checkov for IaC scanning, plan-based drift detection, Bicep/ARM for Azure-native |
| Observability | Grafana Agent and Promtail retired; Jaeger v1 replaced by v2; OpenTracing/OpenCensus archived; Prometheus 3.0 changes; Grafana OnCall OSS archived; Opsgenie deprecated | Grafana Alloy / OpenTelemetry Collector, Jaeger v2, OpenTelemetry |
| Cloud | AWS free tier changed for new accounts (Jul 2025); Cloud9, CodeStar, OpsWorks, App Mesh retired; EKS `aws-auth` ConfigMap deprecated; Amazon Linux 2 retired; Azure AD → Entra ID; AzureRM PowerShell retired; Azure Basic LB retired; Cloud Functions → Cloud Run functions; gcr.io → Artifact Registry | Current names and services throughout; EKS access entries; Az PowerShell module |
| CI/CD | GitHub Actions Node 20 runtime removed; old artifact/cache actions and Ubuntu 20.04 runners retired; Jenkins Java baseline raised; Atlassian Server products (incl. Bitbucket Server) retired | Current action versions, Bitbucket Cloud / Data Center only |
| OS | CentOS 7 / Stream 8, Ubuntu 20.04, Windows Server 2012/R2, Windows 10 retired; WSUS deprecated | Ubuntu 24.04 LTS, RHEL-compatible current releases (Rocky/Alma), Windows Server 2022/2025 evaluation |
| Licensing | Redis → Valkey fork; Elasticsearch licence changes; Vault → OpenBao fork; MinIO community edition archived | Teach the open alternatives alongside, and explain licences |
| Security | OWASP Top 10:2025 published; ZAP now "ZAP by Checkmarx"; Semgrep OSS → Community Edition / Opengrep | Current names and categories |

**Rule for authors:** every lesson that names one of these technologies must use the current option and say what changed.

### 2.7 Supporting material

- `21_Hands_On_Labs`: 19 lab platforms and a quick guide to free practice environments. It is the source for "Required environment" sections.
- `23_Books_And_Research_Papers`: 14 books, 9 papers, 18 standards (NIST, CIS, OWASP, SLSA...). These go into Further Reading.
- `24_Industry_Case_Studies`: engineering blogs, Dan Luu's post-mortems and similar. These are the source for real-world framing; we cite them rather than retell them.
- `25_Interview_Preparation`: 10 topic areas, a six-week plan, observed interview patterns (international vs India) and level expectations. This is the seed for `08_Interview_Preparation`.
- `27_Certifications`: 93 certifications, recommended sequences, INR/USD prices. Referenced from roadmaps, not taught.

## 3. Overlaps and structure the curriculum must resolve

1. **Module ≠ course.** The 20 research modules bundle subjects the master prompt separates (e.g. module 04 = Python + Bash + Go + YAML/JSON/regex/REST; module 09 = Terraform + Ansible + GitOps; module 10 = AWS + cloud fundamentals + FinOps). The curriculum splits them into 28 courses with clear topic ownership (see `Curriculum_Design_Principles.md` §4).
2. **Shared foundations.** Every path shares Stages 1-2. The curriculum makes those **shared courses** taken once, with path-specific depth later.
3. **Repeated topics across modules.** GitOps appears in modules 06, 09, 16; Windows Server in 02 and 17; cloud networking in 03, 10-12; incident response in 15 and 20. Each topic needs one owning course; other courses link to it.
4. **Stage labels vs course levels.** Resources carry stage ranges (e.g. "Stage 3-6"). Courses need a single entry level and clear prerequisites.

## 4. What we can reuse directly

| Research asset | Reuse in the curriculum |
|---|---|
| Module concept lists | Starting point for course syllabuses (reviewed and extended) |
| Module exercise one-liners | Seeds for labs (each must be expanded into a full lab) |
| Project briefs (25) | Seeds for the 24 projects in `04_Projects` |
| Path stage exit criteria | Competency statements for roadmap stage gates |
| Job-market percentages | Priority weights for lessons and roadmaps |
| Deprecations | Currency rules and "what changed" callouts |
| Interview topic areas | Structure for `08_Interview_Preparation` |
| Resource keys | `Further_Reading.md` per course (rendered from verified metadata so links stay correct) |

## 5. Conclusions

- The research is broad, current and verified, and strong in Kubernetes, containers, networking, Linux, CI/CD and observability.
- It is thin for the Windows/Microsoft enterprise stack, Jenkins/Azure DevOps/Bitbucket/artifact repositories, alternative IaC tools, vendor-neutral cloud fundamentals, platform engineering practice, hands-on SRE and distributed-systems work, and MLOps. Original content must fill these, based on official documentation and our own design.
- No existing artefact is a lesson. All teaching material, labs, diagrams and assessments are new work, which is the scope of `28_Curriculum_Development`.
