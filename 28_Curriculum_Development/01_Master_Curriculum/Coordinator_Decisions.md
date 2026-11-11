# Coordinator Decisions

> 2026-11-11 · Cross-course decisions made while reviewing the 28 draft syllabuses. Course-specific open questions remain in each `syllabus.yaml` and are collected in `../10_Content_Quality_Reviews/Open_Questions_Register.md`.
> Items marked **For the project owner** need your decision; everything else is decided and can be revisited.

## Decided and applied

| # | Decision | Applied in |
|---|---|---|
| D1 | **Projects are optional per course.** A course lists only projects it owns or directly prepares for. The validator no longer forces a project, so authors' placeholder choices (e.g. C01 → P01, C08 → P02/P21, C10 → P04/P07, C03/C04/C07/C18/C19/C28) stand as "prepares for" links and can be trimmed during lesson writing. | `build_curriculum.py`, `Syllabus_Authoring_Guide.md` |
| D2 | **New lab tier `saas-free`** for free plans of GitHub, GitLab.com, Bitbucket Cloud and Azure DevOps Services, separate from cloud-provider accounts. 21 labs retagged (C09, C10, C11, C13-LAB16, C21-LAB16); course environment lists synced to their labs. | Principles §5.1, validator, syllabuses |
| D3 | **Kubernetes (C15) is core for the DevSecOps path.** C21 modules 6-8 (admission policies, signing verification, runtime security) need it. | `courses.yaml`, `Common_Foundations.md`, `Learning_Progression.md` |
| D4 | **C13 recommends C12** (container-based IaC labs). | `courses.yaml` |
| D5 | **C15 advanced track:** Cloud Engineers may stop after C15-M8; M9-M11 are the advanced track. | `Learning_Progression.md` |
| D6 | **Validator hardening:** every topic/objective must be plain text (a `key: value` inside a list item silently became a mapping); YAML dates are serialised safely. | `build_curriculum.py` |
| D7 | **C22 made two brief items explicit:** Google's published SRE practices (C22-L01) and monitoring philosophy, including the four golden signals (C22-L06). | `22_SRE/syllabus.yaml` |
| D8 | **Browser practice (project owner's decision):** in-browser labs and a real Linux terminal, only where free and serverless (no servers, accounts, payment or management). 148 lessons tagged with a `browser:` field (59 complete in the browser, 89 practice companions) using seven runtimes: v86 Linux terminal, two networked v86 machines, Pyodide, sql.js, checkers, six simulation engines, drills. WebVM/CheerpX, relays/proxies and hosted sandboxes are out. | `Browser_Practice_Strategy.md`, `_tools/browser_map.py`, syllabuses, `03_Practical_Labs/Browser_Practice_Catalogue.md` |
| D9 | **Ubuntu baseline stays 24.04 LTS** (supported to 2029) although Ubuntu 26.04 LTS shipped in April 2026: the foundation courses and CI runners stay on one stable release. Review a move to 26.04 once the shared core (C01-C06, C09, C16) is published; lessons may mention 26.04 where relevant. C01 names the course VM `c01-ubuntu` with snapshot `clean-install`. | Principles §5.2, C01 lessons |

## Ownership confirmations (answers to authors' boundary questions)

| Boundary | Decision |
|---|---|
| `ip`/`ss` basics: C02 vs C04 | C02 teaches the commands for administration; C04-L02 owns interface configuration and protocol meaning. C02 links to C04-L02. |
| Firewalls | C02 teaches host firewall basics (ufw/firewalld); C04 owns firewall theory, packet flow and nftables. |
| Group Policy | C03 owns GPO administration; C24 owns GPO design at enterprise scale. |
| Cloud networking | C04-L24/L25 teach concepts mapped to primitives; C16 owns cloud network architecture and links back instead of re-teaching VPC basics. |
| Monitoring stack on Kubernetes | C15-L26 installs a minimal stack and writes one alert; C25 owns PromQL, alert design, Grafana and log pipelines, and links to C15-L26 rather than re-installing from scratch. |
| Canary/blue-green | C11-L23 owns strategies on VMs/containers; C15-L31 owns Kubernetes-native progressive delivery with Argo Rollouts. |
| IaC scanning | C13-L15 runs scanners in IaC pipelines; C21 owns organisation-wide policy as code and security programme design. |
| USE method | C22-L14 owns it; C02-L22 names it and links there. |
| Scheduling | C06 owns cron and systemd timers; C02's automation lab runs scripts manually. |
| P02 acceptance | Two parts: the Bash toolkit (C06) and the Python CLI (C05), each with its own acceptance tests. |
| Kubernetes backup (Velero) | Concept in C15-L15 now; hands-on once the shared object store (R1) is chosen. C24 owns backup engineering. |
| Backstage | Kept as the hands-on developer portal in C23. Internal developer platforms appear in 35.5% of international postings; the course teaches portal-agnostic principles and notes that Backstage is rarely named in Indian postings. |
| SIEM | Not owned by any course; C21 covers forwarding security signals. A SIEM lesson can be added to C21 later. |

## Shared assets to build before or with the lessons

Authors requested these; they are prerequisites for writing reproducible labs.

| Asset | Used by | Home |
|---|---|---|
| Brewbase application (all components, failure switches) plus requested extras: single-file Python mocks (no Docker), SQLite mode for orders-api, static web-only build, systemd and IIS builds, a deliberately vulnerable "security training" build, `HIGH_CARDINALITY_PATHS` switch, trace context through RabbitMQ, outbox mode, optional Kafka transport, a bad-release image, Kubernetes manifests / reference chart (published only after C15-L18) | Most courses | Separate `brewbase/` repository folder (later deliverable) |
| Scenario bank: break/check scripts for every broken-environment lab (Ubuntu 24.04 and Rocky 9 where relevant), network-namespace "netlab", VM break scripts | C01, C02, C04, C06, C12, C15 and others | `03_Practical_Labs/scenario_bank/` |
| Datasets: synthetic Brewbase logs (50k-line NGINX and JSON app logs), 90-day delivery dataset with answer key (DORA), synthetic FOCUS-style billing data, demand-forecast data | C05, C06, C10, C20, C22, C27, C28 | `03_Practical_Labs/datasets/` |
| Environment guides: VM setup (VirtualBox, Hyper-V, UTM/Multipass on Apple Silicon), kind cluster, local Git server, local object store | All | `03_Practical_Labs/environments/` |
| Teammate bot (review simulation for Git labs), shared cloud-policy evaluator | C09, C17-C19 | `03_Practical_Labs/tools/` |

## Research tasks before lesson writing

| # | Task | Blocks |
|---|---|---|
| R1 | **Choose one maintained, local S3-compatible object store** to replace archived MinIO community edition (DEP-55). Verify licence, maintenance status and Velero/Loki/MLflow compatibility of the candidates. | C15-L15, C24, C25, C28 labs |
| R2 | **Local Git server:** verify Forgejo (preferred) or Gitea as the supported offline alternative to hosted platforms. | C09, C11, C21 labs |
| R3 | **Add DEP records** after verification: Python and Go supported versions; DORA metric model changes; Nexus OSS → Community Edition limits; GitLab runner token changes; `gopkg.in/yaml.v3` successor; Windows (NTLM, WMIC/VBScript, PowerShell 2.0, SMB1, TLS 1.0/1.1, Server 2022 support dates); PowerShell 7.4 end of support, PSResourceGet, DSC v3; net-tools, ISC DHCP → Kea, iptables → nftables; AWS sign-up/spend-limit changes, Security Hub CSPM, LocalStack account requirement; Azure retirements (default outbound access, Azure Cache for Redis, kubenet, Linux Consumption plan, pod-managed identity); Kafka ZooKeeper removal; MLflow registry stages; Git 3.0 defaults. | Lessons citing them |
| R4 | **Add resource keys** (verify URLs with `verify_urls.py`): Pester, PSScriptAnalyzer, Windows Admin Center, Windows LAPS, tcpdump, Kea, BIND, Unbound, FRRouting, keepalived, restic, OpenSCAP, NetBox, Packer, TFLint, Conftest, Molecule, ansible-lint, Quadlet, Grafana Alloy, Tempo, Mimir, Valkey, Envoy Gateway, OpenBao, Opengrep, Gatekeeper, Keycloak, Karmada, containerlab, FOCUS, vCluster, KServe, Kubeflow, MLflow, NVIDIA GPU Operator, vLLM. | Further reading for C03, C04, C07, C13, C14, C21, C23, C25, C28 |
| R5 | **Re-check volatile facts** at lesson time: free-plan limits on GitHub/GitLab/Bitbucket, cloud free tiers, FinOps Framework capabilities and FOCUS version, Crossplane 2.x, k8gb status, DORA definitions. | Respective lessons |
| R6 | **Link pass:** replace course-level `owner_links`/prerequisites with exact lesson IDs now that all 28 syllabuses exist; add the specific links authors requested (e.g. C11 → C06-L14, C09-L09/L10/L13; C21-L29 → C11-L26; C15-L31 → C11-L23; C23 → C10-L09/L10). | Course_Dependencies accuracy |

## For the project owner

| # | Question | Recommendation |
|---|---|---|
| Q1 | **C24 hardware:** the full HA/cluster labs need 32 GB RAM, above the 16 GB baseline. | Keep 16 GB as the supported minimum with staggered labs (run fewer VMs at once) and mark 32 GB as recommended for C24 only. |
| Q2 | **A dedicated ML/LLM platform project (P25)** for C28? | Defer until C28's lessons exist; C28 is emerging content and must not become a job-ready requirement. |
| Q3 | **Azure for learners in India:** the 12-month free offer excludes direct pay-as-you-go sign-ups in India, so Azure labs may cost Indian learners money. | Keep AWS as the default first cloud; in C18, state this clearly and give a low-cost path (smallest SKUs, delete the same day). |
| Q4 | **Second accounts for review labs** (C09) and **self-hosted runners on public repositories** (C11). | Use a study partner or a machine account where platform terms allow; run self-hosted runners only on private repositories. Both need a terms check (R5) before the labs are written. |
| Q5 | **AD Certificate Services** (enterprise PKI) is not in any course. | Add one lesson to C24 in its next revision. |
