# Progress Tracker

> Updated 2026-11-24 (C21 complete). Persistent record of where the curriculum stands, so work can continue across sessions.
> Status vocabulary: `planned` → `draft` → `reviewed` → `validated` (every command executed) → `ready`. Nothing in this folder has been executed yet, so nothing is `validated`.

## Phases

| Phase | Deliverable | Status | Where |
|---|---|---|---|
| 1 | Research analysis | **Done** (draft) | `00_Research_Analysis/Existing_Research_Analysis.md`, `Curriculum_Gap_Analysis.md` |
| 2 | Reference website analysis | **Done** (draft) | `00_Research_Analysis/Reference_Website_Analysis.md` |
| 3 | Master curriculum design | **Done** (draft) | `00_Research_Analysis/Curriculum_Design_Principles.md`, `01_Master_Curriculum/*` |
| 4 | Course syllabuses (28) | **Done** (draft; all pass validation) | `02_Courses/*/syllabus.yaml` + README, overview, prerequisites, generated syllabus, objectives, further reading |
| 5 | Original theory content (lessons) | **In progress**: C01–C09, C11, C13–C15, C17–C21 complete in draft (399 lessons written) | `02_Courses/*/lessons/` |
| 6 | Practical labs | Designed in syllabuses (603) plus browser practice for 148 lessons; not written | `02_Courses/*/labs/`, `03_Practical_Labs/` (incl. `Browser_Practice_Catalogue.md`) |
| 7 | Projects (P01-P24) | Index only | `04_Projects/README.md` |
| 8 | Career roadmaps (7) | Stage mapping only | `01_Master_Curriculum/Learning_Progression.md`; `07_Career_Roadmaps/` empty |
| 9 | Assessments, interview preparation | 102 course skill validations designed; job-readiness gates and interview bank not started | `06_Assessments/Skill_Validation_Index.md`, `08_Interview_Preparation/` |
| 10 | Quality review | Checklist and log ready; syllabuses self-reviewed by validator and coordinator only | `10_Content_Quality_Reviews/` |

## Curriculum at a glance (from the syllabuses)

| Measure | Count |
|---|---|
| Courses | 28 (all with syllabuses) |
| Modules | 195 |
| Lessons designed | 629 (399 written as draft) |
| Labs designed | 603: local-vm 151 · local-containers 114 · local 111 · local-k8s 111 · cloud-free 64 · cloud-paid 25 (all optional) · saas-free 21 · browser 6 |
| Broken-environment (troubleshooting) labs | 184 |
| Lessons with browser practice (free, serverless) | 148: 59 fully in the browser, 89 practice companions (linux 54 · simulation 41 · drill 21 · python 20 · checker 5 · linux-net 5 · sql 2) |
| Diagrams planned | 394 (0 drawn) |
| Course skill validations | 102 (beginner 3 · junior 19 · intermediate 41 · senior 32 · specialist 7) |
| Study hours (lessons + labs + assignments) | ~2,013 across all courses; shared core ~429; DevOps path core ~965 |
| Open questions in syllabuses | 205 (`10_Content_Quality_Reviews/Open_Questions_Register.md`) |

## Per course

| Course | Syllabus | Lessons written | Labs written | Diagrams | Skill validations | Notes |
|---|---|---|---|---|---|---|
| C01 IT Fundamentals | draft | **18/18 (draft)** | 15/15 written (full 8, manual 4, partial 3) | 15 | designed | Pilot course complete in draft; Linux labs await CI run; brewbase-mini v1/v2 in labs/_shared |
| C02 Linux Administration | draft | **25/25 (draft)** | 24/24 written (full 13, partial 11) | 16 | designed | Complete in draft; scripts pass bash -n/shellcheck; Linux runs await CI |
| C03 Windows Server | draft | **21/21 (draft)** | 21/21 written | 22 | designed | Complete in draft (committed 89d3804); eval VMs not run; labs draft |
| C04 Networking | draft | **25/25 (draft)** | 25/25 written | 27 | designed | Complete in draft (committed a6fc61f); netlab scripts not run; labs draft |
| C05 Python | draft | 22/22 | 22/22 | 0 | drafted | Labs run on Windows Git Bash only; Linux, systemd (LAB21) and cloud parts unvalidated |
| C06 Bash | draft | **22/22 (draft)** | 22/22 written (full 22) | 8 | designed | Complete in draft; jq/yq/systemd/cron labs first run in CI; LAB16 GitHub Action major versions to confirm |
| C07 PowerShell | draft | **20/20 (draft)** | 20/20 written | 10 | designed | Complete in draft (committed 13deb98); runs on Windows/PS 5.1; not validated on PS 7 or Linux |
| C08 Go | draft | **15/15 (draft)** | 15/15 written | 5 | designed | Complete in draft (committed d49d141); no Go commands run; labs draft |
| C09 Git | draft | **15/15 (draft)** | 15/15 written | 13 | designed | Complete in draft (committed 10111d8); no git commands run against a live repo; labs draft |
| C10 DevOps Fundamentals | draft | 12/12 | 9/9 | 0 | drafted | Labs run on Windows Git Bash only; research citations written from memory, unchecked |
| C11 CI/CD | draft | **29/29 (draft)** | 29/29 written | 16 | designed | Complete in draft (committed 001eb0e); covers GitHub Actions, GitLab CI, Jenkins, Azure Pipelines, Bitbucket; not validated against live runners |
| C12 Docker | draft | 20/20 | 20/20 | 0 | drafted | Docker not installed here: no docker/buildx/compose command was run; static checks only |
| C13 Terraform & IaC | draft | **19/19 (draft)** | 19/19 written | 12 | designed | Complete in draft (committed 7891906); no Terraform/Packer/Pulumi commands run |
| C14 Ansible | draft | **16/16 (draft)** | 16/16 written | 11 | designed | Complete in draft (committed 3269837); no Ansible commands run; labs draft |
| C15 Kubernetes | draft | **37/37 (draft)** | 37/37 written | 29 | designed | Complete in draft (committed 3257e81); not validated against a real cluster |
| C16 Cloud Fundamentals | draft | 27/27 | 27/27 | 0 | drafted | No real cloud or Linux validation; provider facts hedged, namespace/nftables labs never run |
| C17 AWS | draft | **32/32 (draft)** | 32/32 written | 15 | designed | Complete in draft (committed 778622c); no AWS commands run; labs draft only; L28/L29 under word-count target |
| C18 Azure | draft | **28/28 (draft)** | 28/28 written | 13 | drafted | Complete in draft (committed e6bb6fb); no Azure commands run; labs draft only; all lessons under word-count target |
| C19 Google Cloud | draft | **24/24 (draft)** | 0/24 | 0 | designed | Complete in draft; no GCP commands run; labs draft only; covers IAM/VPC/Compute/Cloud SQL/Cloud Run/GKE/BigQuery/SCC/KMS/HA capstone |
| C20 Multi-Cloud | draft | **22/22 (draft)** | 0/20 | 0 | designed | Complete in draft; no cloud commands run; labs draft only; covers architecture, migration, networking, identity, portability, governance, observability, cost, resilience, DNS failover |
| C21 DevSecOps | draft | **29/29 (draft)** | 0/28 | 0 | designed | Complete in draft; no security tool commands run; labs draft only; covers OWASP, SAST/DAST/SCA, container security, supply chain (SBOM/Sigstore/SLSA), policy-as-code, admission control, secrets management, Zero Trust, Falco, compliance, incident response |
| C22 SRE | draft | **22/22 (draft)** | 0/22 | 0 | lessons written | Complete in draft (committed f2db23a); covers SLIs/SLOs, error budgets, toil, incident response automation, SRE practice operations; no commands run |
| C23 Platform Engineering | draft | **25/25 (draft)** | 0/22 | 0 | designed | Complete in draft; covers CNCF platform engineering, Team Topologies, Backstage, Crossplane, golden paths, multi-tenancy, GitOps promotion, DORA/SPACE metrics, governance, cost management; no commands run |
| C24 Infrastructure Engineering | draft | **22/22 (draft)** | 0/22 | 0 | lessons written | Complete in draft; covers enterprise estate design, hypervisors (Hyper-V/KVM/Proxmox/vSphere), storage (RAID/LVM/iSCSI/NFS/object), AD/DNS/DHCP, IIS web farms, backup strategy (3-2-1-1-0), HA (keepalived/Pacemaker/WSFC), DR, CIS hardening, patch management, infrastructure automation, enterprise operations; no commands run |
| C25 Observability | draft | 0/23 | 0/22 | 0 | designed | R1 object store |
| C26 Distributed Systems | draft | 0/21 | 0/20 | 0 | designed | |
| C27 FinOps | draft | 0/19 | 0/18 | 0 | designed | Needs billing dataset |
| C28 Advanced Engineering | draft | 0/19 | 0/18 | 0 | designed | Q2 (P25); emerging only |

## Known gaps and risks

- **No lesson, lab, diagram or project content exists yet.** Syllabuses are designs.
- Syllabuses were written by seven parallel authors and checked by the validator and one coordinator pass (coverage of the brief, consistency, tiers). They have **not** had a full human technical review.
- Cross-course links still partly point to course IDs instead of lesson IDs (R6).
- Shared assets (Brewbase, scenario bank, datasets, environment guides) must exist before labs can be validated.
- Research tasks R1-R5 in `01_Master_Curriculum/Coordinator_Decisions.md`.
- Volatile facts (free tiers, prices, plan limits) must be re-checked when each lesson is written.

## Next steps (recommended order)

1. Decide Q1-Q5 (`Coordinator_Decisions.md`).
2. R6 link pass and R1-R4 research tasks.
3. Build shared assets: Brewbase skeleton, scenario-bank structure, environment guides.
4. Write lessons in prerequisite order, starting with the shared core: C01 → C02 → C04 → C09 → C06 → C05 → C16. Each lesson: draft → review → execute every command → `validated`.
5. Browser practice spike (v86 + Alpine snapshot, check loop) before building any browser labs; see `01_Master_Curriculum/Browser_Practice_Strategy.md` §7.
6. Project specifications P01-P06 alongside the shared core; career roadmaps (Phase 8) once Stage 1-3 courses have lessons.

## Regenerate

```bash
python 28_Curriculum_Development/_tools/build_curriculum.py
```
