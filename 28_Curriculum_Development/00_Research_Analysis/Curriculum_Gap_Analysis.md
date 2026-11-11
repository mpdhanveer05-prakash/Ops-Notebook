# Curriculum Gap Analysis

> Phase 1 deliverable · Written 2026-11-11 · Compares what the master prompt requires against what the research library provides (see `Existing_Research_Analysis.md`).
> "Gap" means our original content has to cover the topic with little or no reference support in the 250-resource catalogue, so authors must rely on official documentation and should expect more verification work.

## 1. Gap severity scale

| Level | Meaning | What authors do |
|---|---|---|
| **None** | Several verified references, including hands-on | Write original lessons, cross-checking 2+ references |
| **Thin** | 1-3 references, or theory without practice | Write original lessons from official docs; design our own labs from scratch |
| **Gap** | No usable reference in the catalogue | Research official/primary sources first; add candidates to the catalogue via `verify_urls.py` before publishing |

## 2. Course-by-course coverage

| Course (folder) | Research support | Severity | Main gaps to fill |
|---|---|---|---|
| 01 IT Fundamentals | CS50x, Crash Course CS, Missing Semester, Red Hat Topics | Thin | Hands-on: VM setup, process inspection, simple client-server app; enterprise IT overview |
| 02 Linux Administration | Strong (LFS101, Bandit, TLCL, SadServers, systemd docs) | None | Labs need our own scenario scripts (broken services, full disks) |
| 03 Windows Server & PowerShell | 8 matches, 1 hands-on; free MS Learn sandboxes retired | **Gap** | Everything practical: evaluation-VM labs, AD DS, DNS/DHCP roles, IIS, GPO, firewall, hardening, PowerShell remoting |
| 04 Networking | Strong (NetAcad, Messer, Cloudflare Learning, Practical Networking, Mess With DNS) | None | Packet-level diagrams; virtual network lab topology of our own |
| 05 Python | Generic Python (Py4E, Automate the Boring Stuff, official tutorial) | Thin | DevOps framing: subprocess, files/logs, JSON/YAML, REST clients, cloud SDKs, CLIs, testing automation |
| 06 Bash | BashGuide, ShellCheck, TLCL | None/Thin | Text processing pipeline (grep/sed/awk/jq), robust scripting patterns, regex |
| 07 PowerShell | Very little | **Gap** | Whole course: objects pipeline, modules, remoting, DSC concepts, Az module (AzureRM retired) |
| 08 Go | Tour of Go, Go by Example, Exercism | Thin | Infrastructure tooling angle: CLIs, HTTP services, concurrency for ops, client-go basics |
| 09 Git | Pro Git, Learn Git Branching, GitHub docs, trunk-based dev | None | GitLab and Bitbucket Cloud specifics; team workflow project |
| 10 DevOps Fundamentals | DORA, Atlassian guide, SRE book chapters (theory only) | Thin | Original scenarios on culture and flow; DORA metrics calculation exercise |
| 11 CI/CD | Strong for GitHub Actions / GitLab; Jenkins 5, Azure DevOps 3, Bitbucket 1, Nexus/Artifactory 2, no hands-on for the last three | **Thin** for named tools | .NET and React pipelines, Jenkins controller/agent setup, Azure Pipelines, Bitbucket Pipelines, Nexus OSS repository, blue-green/canary hands-on, rollback |
| 12 Docker | Strong | None | Image optimisation measurement lab; security hardening lab |
| 13 Terraform & IaC | Terraform/OpenTofu good; Pulumi 1, CloudFormation 2, Bicep 1 | Thin (alt tools) | Comparative IaC lessons; policy as code (OPA/Conftest, Checkov); IaC testing (terraform test, Terratest concepts); drift |
| 14 Ansible | 6 matches | Thin | Roles, inventories, Vault, idempotence testing (Molecule), AWX status change |
| 15 Kubernetes | Strongest area | None | Currency (Gateway API, PSA, EndpointSlice); troubleshooting scenario bank; managed K8s comparison |
| 16 Cloud Fundamentals | 8 theory resources, 0 hands-on | Thin | Vendor-neutral architecture exercises (HA, DR, cost) |
| 17 AWS | 27 matches | None/Thin | Free-tier-safe labs (new free-tier model since July 2025); cost warnings in every lab |
| 18 Azure | 22 matches, 5 hands-on, sandboxes retired | Thin | Free-account labs with cleanup; Entra ID naming; Basic LB retired |
| 19 Google Cloud | 16 matches | Thin | Cloud Run functions naming; Artifact Registry; Google Skills platform change |
| 20 Multi-Cloud & Hybrid | 9 theory matches | **Gap** | Migration strategies, identity federation, cross-cloud networking, portability trade-offs: all original |
| 21 DevSecOps | 31 matches, 15 hands-on | None | End-to-end project; tool currency (Semgrep CE/Opengrep, ZAP rename, tfsec → Trivy) |
| 22 SRE | 29 matches, mostly theory | Thin (practice) | Incident simulations, SLO calculation labs, game days, on-call exercises |
| 23 Platform Engineering | 11 matches, 2 hands-on | Thin | Backstage hands-on, golden-path templates, multi-tenancy labs, platform-as-product exercises |
| 24 Infrastructure Engineering | 30 theory-heavy matches, 4 hands-on; VMware free tiers changed | Thin | Hyper-V/KVM/Proxmox labs, storage/RAID/LVM, backup & restore drills, AD/DNS/DHCP enterprise ops |
| 25 Observability | 35 matches | None | Commercial tools (Datadog, New Relic) only as concepts + free-trial note; Alloy/OTel Collector currency |
| 26 Distributed Systems | 29 matches, theory-heavy | Thin (practice) | Kafka/RabbitMQ/Redis(Valkey) labs; service mesh hands-on (Istio, Linkerd release model change); system-design practice |
| 27 FinOps | 15 matches | None/Thin | Cost-allocation and rightsizing exercises with sample billing data |
| 28 Advanced Engineering (MLOps, AI infra) | 1 match | **Gap** | Whole course; must be researched from primary sources (Kubeflow, KServe, MLflow, GPU operator, vLLM-style serving) and clearly marked emerging |

## 3. Cross-cutting gaps

| Gap | Why it matters | Where it is addressed |
|---|---|---|
| **No original lessons, labs or diagrams** | The core deliverable | All of `02_Courses`, `03_Practical_Labs`, `05_Original_Diagrams` |
| **No assessments** | Job readiness cannot be judged by reading | `06_Assessments`: knowledge checks per lesson, practical skill validations per course, job-readiness gates per path stage |
| **Troubleshooting practice is outsourced** (SadServers, KodeKloud) | Troubleshooting is asked in 44-61% of postings | Our own scenario bank: broken-by-design lab environments in Linux, networking, Docker, Kubernetes, CI/CD, cloud courses |
| **Lab environments changed** (PWD/PWK, Katacoda, MS Learn sandboxes gone; AWS free tier changed) | Many tutorials no longer work | Local-first lab standard (§4 of the design principles): VMs, containers, kind/k3d; cloud labs only with cost box and cleanup |
| **Windows / Microsoft enterprise stack** | Indian IT services, Infrastructure path | Courses 03, 07, 24 and Azure (18) written largely from Microsoft docs |
| **Advanced depth** (only 14 advanced resources) | Senior and specialist levels | Advanced modules in courses 15, 22, 23, 26 and course 28; flagged as specialist |
| **MLOps / AI infrastructure** | About a third of postings mention AI tooling or GPU infra | Course 28, kept separate from mandatory foundations |
| **Non-English content** | Indian learners | Out of scope for this phase; structure content so translation is possible (plain language, glossary terms) |

## 4. Topics the master prompt lists that need special care

| Topic | Issue | Decision |
|---|---|---|
| Datadog, New Relic | Commercial; free trials only | Teach observability with open tools; one lesson comparing commercial platforms conceptually, no paid lab |
| Snyk, SonarQube/SonarCloud | Freemium | Use free tiers / Community Build; always pair with an open-source alternative |
| JFrog Artifactory | Commercial (free trial / cloud free tier) | Primary lab on Sonatype Nexus Repository Community Edition; Artifactory as an alternative |
| VMware | Free ESXi and Workstation licensing changed | Primary labs on Hyper-V (Windows) or KVM/Proxmox (Linux); VMware concepts and current licensing note |
| Azure DevOps | Free tier for small teams; hosted parallel jobs may need a request | Lab uses self-hosted agent option where hosted minutes are unavailable |
| Bitbucket Pipelines | Cloud only (Server retired) | Bitbucket Cloud free tier |
| HashiCorp tools | BSL licence | Teach Terraform with OpenTofu compatibility notes; Vault with OpenBao note |
| Redis, Elasticsearch | Licence changes | Valkey and OpenSearch as open alternatives |
| Kafka | Heavy for laptops | KRaft single-node in containers; resource requirements stated |
| GPU infrastructure | No free GPU for most learners | Concept + simulation; optional cloud lab with explicit cost |

## 5. Project mapping (master prompt → existing briefs)

| # | Master prompt project | Existing brief | Action |
|---|---|---|---|
| 1 | Linux administration environment | B1 | Expand |
| 2 | Bash automation toolkit | B2 | Expand |
| 3 | Git collaboration workflow | B3 | Expand |
| 4 | Basic CI pipeline | B4 | Expand |
| 5 | Dockerized web application | B5 | Expand |
| 6 | Cloud VM deployment | B6 | Expand |
| 7 | Complete CI/CD pipeline | I1 | Expand |
| 8 | Terraform-based infrastructure | I3 | Expand |
| 9 | Ansible automation | I4 | Expand |
| 10 | Kubernetes application platform | I2 | Expand (Helm + ingress via Gateway API) |
| 11 | Monitoring and alerting stack | I5 | Expand |
| 12 | Secure CI/CD implementation | I6 | Expand |
| 13 | Multi-environment deployments | A1 (landing zone lite) | Re-scope to intermediate: dev/stage/prod with promotion |
| 14 | Cloud backup automation | I8 | Expand |
| 15 | Production-grade Kubernetes platform | A2 | Expand |
| 16 | GitOps deployment platform | A3 | Expand |
| 17 | Complete DevSecOps pipeline | A4 | Expand |
| 18 | Internal Developer Platform | A6 | Expand |
| 19 | Highly available cloud architecture | A7 | Expand |
| 20 | Distributed application observability | A5 | Expand |
| 21 | Automated incident response | A8 | Expand |
| 22 | Multi-cloud infrastructure | A10 | Expand |
| 23 | Cloud cost optimisation platform | A9 | Expand |
| 24 | Production reliability engineering environment | (none) | **New** |
| – | Cloud Resume Challenge | I9 | Keep as optional community challenge; cloud networking design (I7) folds into course 16/17 labs |

## 6. Priorities for content production

Order courses by (a) prerequisite position, (b) job-market weight, (c) gap severity.

1. Shared foundations first: 01 IT Fundamentals, 02 Linux, 04 Networking, 05 Python, 06 Bash, 09 Git.
2. DevOps core: 10 DevOps Fundamentals, 12 Docker, 11 CI/CD, 13 Terraform & IaC, 15 Kubernetes, 16 Cloud Fundamentals, 17 AWS.
3. Role core: 25 Observability, 22 SRE, 21 DevSecOps, 14 Ansible, 18 Azure, 08 Go.
4. Specialisations: 23 Platform, 24 Infrastructure, 03 Windows Server, 07 PowerShell, 19 GCP, 26 Distributed Systems, 27 FinOps, 20 Multi-Cloud.
5. Emerging: 28 Advanced Engineering.
