# Deprecated and Changed Technologies (2022-2026)

**Verified:** 2026-11-11. **Machine-readable data:** `_build/deprecations.json` (85 change records, 35 platform records).
**Scope:** deprecations, renames, licence changes and shutdowns that make older DevOps, SRE, Platform, Cloud, DevSecOps and Infrastructure tutorials outdated, plus the current status of recommended learning platforms.

How to read this: every row was checked against an official announcement, documentation page, release note or the GitHub API on 2026-11-11. "Conf." is confidence in the row as a whole; sub-details with lower confidence are flagged in the JSON `notes` field.

Verification of the 44 claims in the brief: **42 confirmed** (many with exact dates added), **2 corrected** (AWS CodeCommit was reopened; Docker Hub's announced hourly pull limits were never enforced), **0 refuted**, **0 unverifiable**. 33 more changes found during research are included (DEP-45 to DEP-77).

---

## 1. Quick guide: "If your tutorial does X, it is outdated - do Y instead"

| If your tutorial... | ...do this instead |
|---|---|
| Installs **ingress-nginx** (kubernetes/ingress-nginx) | Learn **Gateway API** with a maintained implementation; ingress-nginx was retired in March 2026 and gets no security fixes. Use `ingress2gateway` to convert. |
| Adds `apt.kubernetes.io` / `yum.kubernetes.io` repos | Use `pkgs.k8s.io` (one repo per minor version) per current kubeadm docs. |
| Pulls images from `k8s.gcr.io` | Use `registry.k8s.io`. |
| Installs the **Kubernetes Dashboard** and reads a token from a Secret | Use **Headlamp**; get tokens with `kubectl create token`. |
| Uses **PodSecurityPolicy** or Docker as the kubelet runtime | Use **Pod Security Admission**; use containerd 2.x or CRI-O. |
| Builds nodes on CentOS 7, Ubuntu 20.04 or Amazon Linux 2 | Use Rocky/Alma 9+, Ubuntu 22.04/24.04 or AL2023 (cgroup v2 is now required by default from Kubernetes v1.35). |
| Runs `docker-compose` with a `version:` line | Use `docker compose` and drop `version:`. |
| Uses `bitnami/*` images or charts with pinned versions | Use upstream images/charts or another maintained catalog; `bitnamilegacy` is unpatched. |
| Uses **Promtail** or **Grafana Agent** | Use **Grafana Alloy** or the OpenTelemetry Collector. |
| Uses Jaeger agent or Jaeger/OpenTracing/OpenCensus clients | Use **OpenTelemetry SDKs + OTLP** to Jaeger v2. |
| Uses `helm init`, Tiller or the old `stable` repo | Use Helm 4 (Helm 3 security support ends 2027-02-10); find charts on Artifact Hub. |
| Uses `actions/upload-artifact@v3`, `actions/cache@v2`, `ubuntu-20.04` runners or `::set-output` | Use v4+ actions, `ubuntu-24.04`, and `$GITHUB_OUTPUT`. Node 20 actions stopped running on 2026-09-23. |
| Installs Jenkins on Java 11/17 | Use Java 21 or 25. |
| Calls Terraform "open source" or uses "Terraform Cloud" | Terraform is BSL (IBM-owned HashiCorp); OpenTofu is the MPL fork; the SaaS is **HCP Terraform**. |
| Uses tfsec, Terrascan, driftctl or CDKTF | Use `trivy config`, Checkov/KICS, `terraform plan -refresh-only`, plain HCL. |
| Pushes to `gcr.io` or uses Deployment Manager / Cloud Source Repositories | Use Artifact Registry, Infrastructure Manager or Terraform, and GitHub/GitLab or Secure Source Manager. |
| Starts in AWS Cloud9, CodeStar, OpsWorks, App Mesh or App Runner | Use CloudShell/IDE toolkits, CodePipeline or GitHub Actions, SSM/IaC, ECS Service Connect, ECS Fargate/Lambda. (CodeCommit is available again.) |
| Assumes "12 months free" on AWS | New accounts (since 2025-07-15) get a Free plan of up to 6 months and at most USD 200 in credits. |
| Says "Azure AD", uses AzureRM/MSOnline modules, MMA agent, Basic LB or Blueprints | Use Entra ID, Az / Microsoft Graph PowerShell, Azure Monitor Agent, Standard LB, Deployment Stacks. |
| Relies on Microsoft Learn's "Activate sandbox" | Sandboxes are gone; use your own (free trial/student) subscription. |
| Uses Play with Docker / Play with Kubernetes / Katacoda / Gitpod Classic | Use Killercoda, iximiuz Labs, Google Cloud Shell, Codespaces or local kind. |
| Uses `owasp/zap2docker-stable`, "Semgrep OSS", "SonarCloud", Docker Content Trust | Use `ghcr.io/zaproxy/zaproxy:stable`, Semgrep CE or Opengrep, SonarQube Cloud, Cosign/Notation signing. |
| Teaches OWASP Top 10:2021 numbering | Use OWASP Top 10:2025. |
| Uses MinIO, Grafana OnCall OSS or Opsgenie in labs | MinIO community repo is archived; OnCall OSS archived; Opsgenie support ends 2027-04-05. |

---

## 2. Changes by category

Status key: Retired = removed or end of life; Deprecated = still works but closed or frozen; Archived = repo read-only.

### Kubernetes

| ID | Technology | What changed | Effective | Do instead | Conf. |
|---|---|---|---|---|---|
| DEP-02 | dockershim | Removed (deprecated v1.20) | v1.24, 2022-05-03 | containerd / CRI-O (cri-dockerd if needed) | High |
| DEP-03 | PodSecurityPolicy | Removed; PSA stable | v1.25, 2022-08-23 | Pod Security Admission, Kyverno/Gatekeeper | High |
| DEP-04 | ingress-nginx | Retirement announced 2025-11-11; maintenance ended Mar 2026; repo archived 2026-03-24 | 2026-03 | Gateway API implementation or another Ingress controller; Ingress API is frozen, not removed | High |
| DEP-05 | Endpoints API | Deprecated (warnings) | v1.33 (Apr 2025) | EndpointSlice | High |
| DEP-06 | cgroup v1 | Maintenance mode v1.31; kubelet refuses cgroup v1 by default from v1.35; removal planned v1.38 | 2025-12-17 | cgroup v2 nodes (kernel 5.8+) | High |
| DEP-07 | Kubernetes Dashboard | Archived (kubernetes-retired) | 2026-01-21 | Headlamp (SIG UI) | High |
| DEP-24 | Linkerd stable releases | OSS project ships edge releases only; stable via vendors (BEL) | 2024-02 (2.15) | Edge releases, BEL free tier, Istio/Cilium | High |
| DEP-30a | Helm 2 / stable repo | Unsupported; charts repos archived | 2020-11-13 | Helm 4 + Artifact Hub | High |
| DEP-30b | Helm 4 / Helm 3 EOL | Helm 4.0.0 released; Helm 3 last feature release 2026-09-09, security to 2027-02-10 | 2025-11-12 | Learn Helm 4 | High |
| DEP-45 | apt/yum.kubernetes.io | Frozen 2023-09-13, removed | 2024-03-04 | pkgs.k8s.io | High |
| DEP-46 | k8s.gcr.io | Frozen | 2023-04-03 | registry.k8s.io | High |
| DEP-47 | In-tree cloud providers | Removed | v1.31, 2024-08-13 | External cloud-controller-manager + CSI | High |
| DEP-48 | SA token Secrets | No longer auto-created; legacy tokens purged | v1.24; cleanup v1.30 | `kubectl create token` | High |
| DEP-49 | kube-proxy IPVS | Deprecated; off by default v1.40, removed v1.43 | v1.35 | nftables mode | High |
| DEP-50 | containerd 1.x | Last supported in v1.35 | v1.36 | containerd 2.x | High |
| DEP-63 | EKS aws-auth ConfigMap | Deprecated | - | EKS access entries | High |
| DEP-71 | Rancher RKE1 | End of life; Rancher 2.12+ cannot manage it | 2025-07-31 | RKE2 / K3s | High |

Context: the current Kubernetes release is v1.37.x (v1.37.2, 2026-10-28).

### IaC

| ID | Technology | What changed | Effective | Do instead | Conf. |
|---|---|---|---|---|---|
| DEP-10 | Terraform Cloud | Renamed HCP Terraform; legacy Free plan EOL (new Free tier: 500 managed resources) | 2024-04-22; 2026-03-31 | HCP Terraform Free tier or local state backends | High |
| DEP-11b | driftctl | Maintenance mode | - | `plan -refresh-only`, HCP drift detection | High |
| DEP-14 | GCP Deployment Manager | Support ended 2026-04-01; new users blocked 2026-06-30; turndown after 2027-06-30 | 2026-04-01 | Infrastructure Manager / Terraform | High |
| DEP-31 | Puppet (Perforce) | New builds behind EULA (free dev use to 25 nodes); OpenVox fork first release 2025-01-21 | Early 2025 | OpenVox or Puppet Core; Ansible | High |
| DEP-67 | Azure Blueprints | Phased retirement from 2026-07-31; retired 2027-01-31 | 2027-01-31 | Deployment Stacks + template specs | High |
| DEP-74 | CDK for Terraform | Sunset; repo archived | 2025-12-10 | HCL (`cdktf synth --hcl`), Pulumi/AWS CDK | High |
| DEP-76 | AWX | Releases paused since 24.6.1 | 2024-07-02 | ansible-core/navigator, AAP labs | High |
| DEP-77 | Salt repos | repo.saltproject.io decommissioned; bootstrap domains gone 2025-01-06 | 2024-10 | packages.broadcom.com, GitHub salt-bootstrap | High |

### Cloud

| ID | Technology | What changed | Effective | Do instead | Conf. |
|---|---|---|---|---|---|
| DEP-12 | Google Container Registry | Writes shut down | 2025-03-18 | Artifact Registry (gcr.io repos possible) | High |
| DEP-13 | Cloud Source Repositories | Closed to new customers | 2024-06-17 | Secure Source Manager, GitHub/GitLab | High |
| DEP-15 | AWS CodeCommit | **Corrected:** closed July 2024, reopened to new customers | 2025-11-24 | Usable again | High |
| DEP-16 | AWS Cloud9 | Closed to new customers (no reversal) | 2024-07-25 | CloudShell, IDE toolkits, Codespaces | High |
| DEP-17 | AWS Free Tier | Credit-based Free plan (6 months, USD 100 + up to USD 100) | 2025-07-15 | Budgets, teardown, upgrade before 6 months | High |
| DEP-18 | Azure AD | Renamed Microsoft Entra ID; AzureAD/MSOnline PowerShell retired 2025 | 2023-07-11 | Entra ID, Microsoft Graph PowerShell | High |
| DEP-37 | Kubecost | IBM acquisition announced; kubecost.com redirects to apptio.com | 2024-09-17 | OpenCost (CNCF incubating) | High |
| DEP-59 | AWS OpsWorks Stacks | End of life | 2024-05-26 | SSM, IaC, self-managed CM | High |
| DEP-61 | AWS App Mesh | Discontinued | 2026-09-30 | ECS Service Connect; Istio/Linkerd on EKS | High |
| DEP-62 | AWS 2026 maintenance batch | App Runner, Audit Manager (2026-04-30), CloudTrail Lake (2026-05-31), Kendra etc. (2026-07-30) closed to new customers | 2026 | ECS Fargate/Lambda; CloudTrail + Athena | High |
| DEP-64 | AzureRM PowerShell | Retired | 2024-02-29 | Az module | High |
| DEP-66 | Azure Basic Load Balancer | Retired | 2025-09-30 | Standard LB + Standard IPs | High |
| DEP-68 | Cloud Functions | Renamed Cloud Run functions | 2024-08 | Same APIs; prefer 2nd gen | High |

### Observability

| ID | Technology | What changed | Effective | Do instead | Conf. |
|---|---|---|---|---|---|
| DEP-21a | Grafana Agent | End of life; repo archived 2026-07-28 | 2025-11-01 | Grafana Alloy / OTel Collector | High |
| DEP-21b | Promtail | End of life | 2026-03-02 | Grafana Alloy | High |
| DEP-22 | Jaeger v1 | End of life; v2 built on OTel Collector | 2025-12-31 | Jaeger v2 + OTLP | High |
| DEP-23a | OpenTracing | Archived by CNCF | 2022-01-31 | OpenTelemetry (graduated 2026-05-21) | High |
| DEP-23b | OpenCensus | Repos archived | 2023-07-31 | OpenTelemetry | High |
| DEP-43 | Prometheus 3.0 | Breaking changes (flags, regex `.`, left-open ranges, `le="1.0"`, Alertmanager v2 only, scrape protocol) | 2024-11-14 | Follow 3.0 migration guide | High |
| DEP-56 | Grafana OnCall OSS | Archived | 2026-03-24 | Grafana Cloud IRM or other tools | High |
| DEP-57 | Opsgenie | End of sale 2025-06-04; end of support | 2027-04-05 | Jira Service Management / Compass | High |
| DEP-65 | Azure MMA agent / Update Management | Retired | 2024-08-31 | Azure Monitor Agent, Azure Update Manager | High |
| DEP-72 | Grafana AngularJS | Removed in Grafana 12 | 2025-05 | React panels/plugins | High |

### Security / DevSecOps

| ID | Technology | What changed | Effective | Do instead | Conf. |
|---|---|---|---|---|---|
| DEP-11a | tfsec | Merged into Trivy | 2023 | `trivy config` | High |
| DEP-11c | Terrascan | Archived | 2025-11-20 | Trivy, Checkov, KICS | High |
| DEP-32 | Semgrep OSS | Renamed Community Edition; rules licence change; Opengrep fork 2025-01-23 | 2024-12-13 | Semgrep CE or Opengrep | High |
| DEP-33 | SonarCloud etc. | SonarQube Cloud / Server / Community Build / for IDE | 2024-10-29 | New names | High |
| DEP-34 | OWASP ZAP | Now "ZAP by Checkmarx"; old Docker images frozen | 2024-09-24 | `ghcr.io/zaproxy/zaproxy:stable` | High |
| DEP-35 | Styra / OPA | OPA creators joined Apple; OPA stays CNCF graduated; Styra sites unreachable | 2025-08-20 | OPA docs, Rego Playground, Regal | High |
| DEP-41 | OWASP Top 10 | 2025 edition (RC 2025-11-06; final ~Jan 2026) | 2025-11 / 2026-01 | Use 2025 categories (A03 Supply Chain, A10 Exceptional Conditions) | High |
| DEP-52 | Docker Content Trust | Full shutdown | 2026-12-08 | Cosign / Notation + Kyverno / Ratify | High |
| DEP-73 | Let's Encrypt | No expiry emails, no OCSP, 45-day certs by 2028 | 2025-06-04 onward | Automated ACME renewal with ARI | High |

### CI/CD

| ID | Technology | What changed | Effective | Do instead | Conf. |
|---|---|---|---|---|---|
| DEP-08 | Weaveworks | Company shut down; Flux continues (v2.10.0, 2026-10-26); Weave Net archived | 2024-02 | Flux or Argo CD; another CNI | High |
| DEP-38 | GitHub Actions runtimes | Node 24 default 2026-06-16; Node 20 removed; set-output only deprecated | 2026-09-23 | Current action majors, `$GITHUB_OUTPUT` | High |
| DEP-39 | Jenkins Java | Java 11 and 17 dropped | 2026-03 (LTS) | Java 21 or 25 | High |
| DEP-51 | Artifacts v3 / cache v1-2 / ubuntu-20.04 runner | Stopped working | 2025-01-30 / 2025-03-01 / 2025-04-15 | v4 actions, ubuntu-24.04 | High |
| DEP-53 | Docker Hub Automated Builds | Deprecated; removal | 2027-04-01 | Build in CI | High |
| DEP-60 | AWS CodeStar | Discontinued | 2024-07-31 | CodePipeline or GitHub Actions | High |
| DEP-75 | Atlassian Server | End of support | 2024-02-15 | Cloud / Data Center | High |

### Containers

| ID | Technology | What changed | Effective | Do instead | Conf. |
|---|---|---|---|---|---|
| DEP-27 | Bitnami catalog | Versioned images moved to unpatched `bitnamilegacy`; free tier limited to hardened "latest" | 2025-08-28 / 2025-09-29 | Upstream images and charts | High |
| DEP-29 | Docker Compose v1 | No updates since July 2023 | 2023-07 | `docker compose` | High |
| DEP-42 | Docker Hub pull limits | **Corrected:** 10/h and 100/h limits announced for 2025-04-01 were never enforced; 100 per 6h (anonymous) and 200 per 6h (Personal) still apply | unchanged | Authenticate; use pull-through cache | High |
| DEP-54 | Play with Docker / Kubernetes | Shut down | 2026-03-01 | iximiuz Labs, Killercoda, Cloud Shell | High |
| DEP-55 | MinIO community | Repo archived, no binaries | 2026-04-25 | Cloud S3, AIStor Free or other S3-compatible stores | High |

### OS

| ID | Technology | What changed | Effective | Do instead | Conf. |
|---|---|---|---|---|---|
| DEP-19 | WSUS | Deprecated (still ships in Server 2025); driver sync ended 2025-04-18 | 2024-09-20 | Plan cloud update management | High |
| DEP-20 | CentOS Linux 7 / Stream 8 | End of life | 2024-06-30 / 2024-05-31 | Rocky, Alma, RHEL, Stream 9/10 | High |
| DEP-28a | Free ESXi | Removed 2024-02-12; free again with 8.0U3e | 2025-04-10 | 8.0U3e, Proxmox VE, KVM | High |
| DEP-28b | Workstation / Fusion Pro | Free for all uses | 2024-11-11 | Download via Broadcom portal | High |
| DEP-40a | Ubuntu 20.04 | Standard support ended | 2025-05-31 | 22.04 / 24.04 | High |
| DEP-40b | Windows Server 2012/R2 | EOS 2023-10-10; ESU ended | 2026-10-13 | Server 2022/2025 | High |
| DEP-40c | Windows 10 | End of support | 2025-10-14 | Windows 11 | High |
| DEP-58 | Amazon Linux 2 | EOL (EKS AL2 AMIs ended 2025-11-26) | 2026-06-30 | AL2023 / Bottlerocket | High |

### Licensing

| ID | Technology | What changed | Effective | Do instead | Conf. |
|---|---|---|---|---|---|
| DEP-09 | HashiCorp / OpenTofu / IBM | BSL from 2023-08-10; OpenTofu (LF, then CNCF Sandbox 2025-04-23); IBM closed acquisition | 2025-02-27 | Terraform or OpenTofu | High |
| DEP-25 | Redis / Valkey | RSAL/SSPL from 7.4; Valkey fork 2024-03-28; AGPLv3 option in Redis 8 | 2025-05-01 | Redis 8 or Valkey | High |
| DEP-26 | Elasticsearch | AGPLv3 option added; OpenSearch to LF foundation | 2024-08-29 | Either | High |
| DEP-36 | Vault / OpenBao | Vault BSL; OpenBao to OpenSSF sandbox | 2025-06-17 | Vault or OpenBao | High |

### Other (ecosystem and learning environments)

| ID | Technology | What changed | Effective | Do instead | Conf. |
|---|---|---|---|---|---|
| DEP-01 | Katacoda | Public site closed | 2022-06 | Killercoda, iximiuz Labs | High |
| DEP-44 | CNCF lifecycle | Graduated: Knative, Crossplane, Dragonfly, OpenTelemetry, Buildpacks, Kubeflow, Karmada. Archived: Keptn and others. TAG restructure 2025-05-07 | 2025-2026 | Prefer graduated/incubating projects | High |
| DEP-69 | Microsoft Learn sandboxes | No longer available | 2026 (FAQ) | Own Azure subscription | High |
| DEP-70 | Gitpod | Renamed Ona; Classic PAYG ended | 2025-10-15 | Codespaces, Dev Containers | High |

---

## 3. Learning platform status (checked 2026-11-11)

| Platform | URL | Status | Access | Notes |
|---|---|---|---|---|
| Google Skills (was Cloud Skills Boost) | https://www.skills.google/ | **Renamed** | Freemium | Old domain 308-redirects; labs use credits |
| Microsoft Learn | https://learn.microsoft.com/training/ | **Changed** | Free | Free sandboxes removed; bring your own subscription |
| AWS Skill Builder | https://skillbuilder.aws/ | Active | Freemium | 600+ free courses; labs/Jam/Cloud Quest roles in paid plans |
| KodeKloud | https://kodekloud.com/ | Active | Freemium | Free courses and selected labs; no card needed |
| KodeKloud Engineer | https://engineer.kodekloud.com/ | Active | Freemium | Basic access for free members |
| Killercoda | https://killercoda.com/ | Active | Freemium | Free scenarios, 1-hour sessions; PLUS up to 4 h |
| Play with Docker | https://labs.play-with-docker.com/ | **Shut down** | - | Unavailable since 2026-03-01 |
| Play with Kubernetes | https://labs.play-with-k8s.com/ | **Shut down** | - | Unavailable since 2026-03-01 |
| iximiuz Labs | https://labs.iximiuz.com/ | Active | Freemium | Free: 1 playground, 1 h/day, 2 CPU/4 GB |
| LF LFS101 Intro to Linux | https://training.linuxfoundation.org/training/introduction-to-linux/ | Active | Free (registration) | USD 0 |
| LF LFS158 Intro to Kubernetes | https://training.linuxfoundation.org/training/introduction-to-kubernetes/ | Active | Free (registration) | USD 0 |
| LF LFS162 Intro to DevOps & SRE | https://training.linuxfoundation.org/training/introduction-to-devops-and-site-reliability-engineering-lfs162/ | Active | Free (registration) | USD 0, 90-day access |
| LF LFS169 Intro to GitOps | https://training.linuxfoundation.org/training/introduction-to-gitops-lfs169/ | **Discontinued** | - | Page says "Course Inactive ... no longer available" |
| LF LFS148 OpenTelemetry | https://training.linuxfoundation.org/training/getting-started-with-opentelemetry-lfs148/ | Active | Free (registration) | USD 0 |
| LF LFS142 Intro to Backstage | (old URL returns 404) | **Unknown** | - | Not in current catalog; treat as unavailable |
| LF LFD121 Developing Secure Software | https://training.linuxfoundation.org/training/developing-secure-software-lfd121/ | Active | Free (registration) | USD 0; other free LF courses: LFS180, LFEL1009 (OpenTofu), LFS144, LFS146, LFEL1014 |
| freeCodeCamp | https://www.freecodecamp.org/learn/ | Active | Free | New Full Stack cert; legacy certs expire 2027-12-31 |
| Red Hat Interactive Labs | https://www.redhat.com/en/interactive-labs | Active | Free (registration) | 70+ RHEL/Ansible labs |
| VMware Hands-on Labs | https://labs.hol.vmware.com/ | Active | Free (registration) | Still free per VMware (2025-2026) |
| Datadog Learning Center | https://learn.datadoghq.com/ | Active | Free (registration) | Hands-on lab environments |
| Splunk free training | https://www.splunk.com/en_us/training/free-courses/overview.html | Active | Free (registration) | 72 free eLearning courses |
| Elastic training | https://www.elastic.co/training | **Changed** | Free (registration) | All on-demand training free since 2025-12-09 |
| Cisco Networking Academy | https://www.netacad.com/ | Active | Free (registration) | Self-paced courses free (secondary sources) |
| AWS Well-Architected Labs | https://www.wellarchitectedlabs.com/ | Active | Free (AWS costs apply) | Some labs on catalog.workshops.aws |
| Azure DevOps Labs | https://www.azuredevopslabs.com/ | **Changed (unmaintained)** | Free | Source repo archived 2025-03-04 |
| LinkedIn School of SRE | https://linkedin.github.io/school-of-sre/ | Active | Free | Slow updates (last push 2025-12-25) |
| Linux Journey | https://labex.io/linuxjourney | **Changed** | Free | linuxjourney.com redirects to LabEx; lessons still free |
| roadmap.sh DevSecOps | https://roadmap.sh/devsecops | Active | Free | DevSecOps roadmap exists |
| CNCF Platforms White Paper | https://tag-app-delivery.cncf.io/whitepapers/platforms/ | **Changed (archived site)** | Free | TAG App Delivery repo archived 2025-09-09; successor: TAG Developer Experience / Platform Engineering TCG |
| CNCF Platform Eng. Maturity Model | https://tag-app-delivery.cncf.io/whitepapers/platform-eng-maturity-model/ | **Changed (archived site)** | Free | Same URL; no new home announced |
| CNCF / KubeCon YouTube | https://www.youtube.com/@cncf | Active | Free | Session recordings |
| SadServers | https://sadservers.com/ | Active | Freemium | Free scenarios without sign-up |
| Styra Academy | https://academy.styra.com/ | **Unknown (unreachable)** | - | Styra domains fail DNS; use OPA docs and Rego Playground |
| Katacoda | https://katacoda.com/ | **Shut down** | - | Closed 2022 |
| Gitpod (now Ona) | https://ona.com/ | **Renamed** | Unknown | Classic PAYG ended 2025-10-15 |

Successor links for platform engineering: TAG Developer Experience https://contribute.cncf.io/community/tags/developer-experience/ and Platform Engineering TCG https://contribute.cncf.io/community/tcgs/platform-engineering/.

---

## 4. Sources (all accessed 2026-11-11)

**Kubernetes**
- https://kubernetes.io/blog/2025/11/11/ingress-nginx-retirement/
- https://kubernetes.io/blog/2026/01/29/ingress-nginx-statement/
- https://github.com/kubernetes/ingress-nginx (archived 2026-03-24)
- https://kubernetes.io/blog/2023/10/31/gateway-api-ga/
- https://kubernetes.io/blog/2026/03/20/ingress2gateway-1-0-release/
- https://kubernetes.io/blog/2022/05/03/kubernetes-1-24-release-announcement/
- https://kubernetes.io/blog/2022/08/23/kubernetes-v1-25-release/
- https://kubernetes.io/blog/2025/04/24/endpoints-deprecation/
- https://kubernetes.io/blog/2026/10/06/kubernetes-cgroups-v2-shift/
- https://github.com/kubernetes-retired/dashboard ; https://kubernetes.io/blog/2026/07/13/kubernetes-dashboard-to-headlamp/
- https://kubernetes.io/blog/2023/08/31/legacy-package-repository-deprecation/
- https://kubernetes.io/blog/2023/02/06/k8s-gcr-io-freeze-announcement/
- https://kubernetes.io/blog/2024/08/13/kubernetes-v1-31-release/
- https://kubernetes.io/docs/reference/access-authn-authz/service-accounts-admin/
- https://kubernetes.io/blog/2025/12/17/kubernetes-v1-35-release/ ; https://kubernetes.io/blog/2025/11/26/kubernetes-v1-35-sneak-peek/
- https://kubernetes.io/blog/2023/02/14/kubernetes-katacoda-tutorials-stop-from-2023-03-31/
- https://helm.sh/blog/helm-2-becomes-unsupported ; https://helm.sh/blog/helm-4-released ; https://helm.sh/blog/helm-v3-end-of-life
- https://linkerd.io/releases/
- https://documentation.suse.com/cloudnative/rancher-manager/v2.12/en/release-notes/v2.12.5.html
- https://docs.aws.amazon.com/eks/latest/userguide/auth-configmap.html

**IaC, licensing and ecosystem**
- https://www.infoq.com/news/2023/08/hashicorp-adopts-bsl ; https://www.cncf.io/projects/opentofu/
- https://www.hashicorp.com/blog/introducing-the-infrastructure-cloud
- https://support.hashicorp.com/hc/en-us/articles/47520801288083-End-of-Life-Notice-for-HCP-Terraform-Legacy-Free-Plan
- https://github.com/aquasecurity/tfsec/blob/master/tfsec-to-trivy-migration-guide.md ; https://github.com/snyk/driftctl ; https://github.com/tenable/terrascan
- https://github.com/hashicorp/terraform-cdk
- https://voxpupuli.org/blog/2025/01/21/openvox-release/
- https://redis.io/blog/agplv3/ ; https://valkey.io/topics/history/
- https://www.elastic.co/blog/elasticsearch-is-open-source-again
- https://openbao.org/blog/openbao-joins-the-openssf/
- https://newsroom.ibm.com/blog-ibm-acquires-kubecost-to-broaden-hybrid-cloud-cost-management-capabilities ; https://www.cncf.io/blog/2024/10/31/opencost-advances-to-the-cncf-incubator/
- https://techcrunch.com/2024/02/05/cloud-native-container-management-platform-weaveworks-shuts-its-doors/ ; https://fluxcd.io/blog/2024/03/flux-project-gains-new-corporate-support-and-ecosystem-in-2024/
- https://www.cncf.io/archived-projects/ ; https://www.cncf.io/blog/2025/05/07/10-years-in-cloud-native-toc-restructures-technical-groups/
- https://www.cncf.io/announcements/2025/10/08/cloud-native-computing-foundation-announces-knatives-graduation/
- https://www.cncf.io/announcements/2025/11/06/cloud-native-computing-foundation-announces-graduation-of-crossplane/
- https://opentelemetry.io/blog/2026/otel-graduates/
- https://www.cncf.io/announcements/2026/08/11/cncf-announces-graduation-of-cloud-native-buildpacks/ ; https://www.cncf.io/announcements/2026/08/17/cncf-announces-kubeflows-graduation/
- https://saltproject.io/blog/salt-project-package-repo-migration-and-guidance/
- https://api.github.com/repos/ansible/awx/releases/latest
- https://www.atlassian.com/licensing/server-end-of-support

**Cloud**
- https://docs.cloud.google.com/artifact-registry/docs/transition/prepare-gcr-shutdown
- https://docs.cloud.google.com/source-repositories/docs/release-notes
- https://docs.cloud.google.com/deployment-manager/docs/deprecations
- https://cloud.google.com/blog/products/serverless/google-cloud-functions-is-now-cloud-run-functions
- https://aws.amazon.com/blogs/devops/aws-codecommit-returns-to-general-availability/
- https://docs.aws.amazon.com/cloud9/latest/user-guide/welcome.html
- https://aws.amazon.com/free/free-tier-faqs/ ; https://aws.amazon.com/about-aws/whats-new/2025/07/aws-free-tier-credits-month-free-plan
- https://docs.aws.amazon.com/eks/latest/userguide/eks-ami-deprecation-faqs.html ; https://aws.amazon.com/amazon-linux-2/faqs/
- https://docs.aws.amazon.com/opsworks/latest/userguide/stacks-eol-faqs.html
- https://docs.aws.amazon.com/codestar/latest/userguide/welcome.html
- https://docs.aws.amazon.com/app-mesh/latest/userguide/what-is-app-mesh.html
- https://aws.amazon.com/about-aws/whats-new/2026/03/aws-service-availability ; https://aws.amazon.com/about-aws/whats-new/2026/06/aws-service-availability/
- https://azure.microsoft.com/updates/azure-ad-is-becoming-microsoft-entra-id
- https://learn.microsoft.com/powershell/azure/azurerm-retirement-overview
- https://learn.microsoft.com/en-us/azure/azure-monitor/agents/azure-monitor-agent-migration
- https://learn.microsoft.com/en-us/Azure/load-balancer/load-balancer-basic-upgrade-guidance
- https://learn.microsoft.com/en-us/azure/governance/blueprints/blueprint-retirement

**Observability**
- https://github.com/grafana/agent ; https://grafana.com/docs/loki/latest/send-data/promtail/
- https://www.jaegertracing.io/download/
- https://www.cncf.io/blog/2022/01/31/cncf-archives-the-opentracing-project/ ; https://opentelemetry.io/blog/2023/sunsetting-opencensus/
- https://prometheus.io/docs/prometheus/latest/migration/ ; https://prometheus.io/blog/2024/11/14/prometheus-3-0/
- https://grafana.com/blog/2025/03/11/grafana-oncall-maintenance-mode
- https://www.atlassian.com/blog/announcements/evolution-of-it-operations
- https://grafana.com/blog/2025/04/03/angularjs-support-will-be-removed-in-grafana-12-what-you-need-to-know

**Security**
- https://semgrep.dev/blog/2024/important-updates-to-semgrep-oss
- https://community.sonarsource.com/t/we-re-putting-the-sonarqube-brand-at-the-center-of-our-offering/129380
- https://www.zaproxy.org/blog/2024-09-24-zap-has-joined-forces-with-checkmarx/ ; https://www.zaproxy.org/blog/2024-03-04-zap-updates-february-2024/
- https://www.openpolicyagent.org/blog/note-from-teemu-tim-and-torin-to-the-open-policy-agent-community-2dbbfe494371
- https://top10.owasp.org/2025
- https://www.docker.com/blog/docker-content-trust-retirement-and-migration-guidance/
- https://letsencrypt.org/2025/12/02/from-90-to-45 ; https://letsencrypt.org/2025/01/22/ending-expiration-emails/

**CI/CD and containers**
- https://github.blog/changelog/2026-09-23-node-20-is-no-longer-available-in-github-actions ; https://github.blog/changelog/2025-09-19-deprecation-of-node-20-on-github-actions-runners/
- https://github.blog/changelog/2023-07-24-github-actions-update-on-save-state-and-set-output-commands/
- https://github.blog/changelog/2024-04-16-deprecation-notice-v3-of-the-artifact-actions/ ; https://github.blog/changelog/2025-01-15-github-actions-ubuntu-20-runner-image-brownout-dates-and-other-breaking-changes/
- https://www.jenkins.io/doc/book/platform-information/support-policy-java/
- https://github.com/bitnami/containers/issues/83267
- https://docs.docker.com/compose/migrate/ ; https://docs.docker.com/reference/compose-file/version-and-name/
- https://www.docker.com/blog/revisiting-docker-hub-policies-prioritizing-developer-experience/ ; https://docs.docker.com/docker-hub/usage/pulls/
- https://docs.docker.com/retired/
- https://forums.docker.com/t/play-with-docker-is-deprecated-and-will-be-unavailable-starting-march-1-2026-learn-about-alternatives/151177
- https://github.com/minio/minio

**OS**
- https://learn.microsoft.com/en-us/windows-server/get-started/removed-deprecated-features-windows-server
- https://blog.centos.org/?p=2951
- https://knowledge.broadcom.com/external/article/399823 ; https://knowledge.broadcom.com/external/article/368667
- https://ubuntu.com/blog/20.04-end-of-standard-support
- https://learn.microsoft.com/en-us/lifecycle/announcements/windows-server-2012-r2-end-of-support ; https://learn.microsoft.com/en-us/lifecycle/faq/extended-security-updates
- https://support.microsoft.com/en-US/Windows/Deployment/Updates-Lifecycle/windows-10-support-has-ended-on-october-14-2025

**Learning platforms**
- https://cloud.google.com/blog/topics/training-certifications/google-skills-new-home-AI-learning ; https://www.skills.google/
- https://learn.microsoft.com/en-us/training/support/faq?pivots=sandbox
- https://aws.amazon.com/blogs/aws/new-aws-skill-builder-subscriptions
- https://support.kodekloud.com/what-does-free-plan-offers ; https://killercoda.com/pricing ; https://labs.iximiuz.com/pricing
- https://labs.play-with-docker.com/ ; https://labs.play-with-k8s.com/
- https://training.linuxfoundation.org/full-catalog/ (and the individual course pages listed in Section 3)
- https://www.freecodecamp.org/news/freecodecamp-turns-10-major-curriculum-updates
- https://www.redhat.com/en/blog/interactive-labs-enterprise-lab-environments-ready-minutes-no-cost
- https://blogs.vmware.com/cloud-foundation/2025/06/19/vmware-cloud-foundation-9-0-hands-on-labs-dive-in-and-unlock-your-potential/
- https://learn.datadoghq.com/pages/sda-datadog-academy
- https://www.splunk.com/en_us/training/free-courses/overview.html
- https://www.elastic.co/blog/free-on-demand-training
- https://github.com/awslabs/aws-well-architected-labs ; https://github.com/microsoft/azuredevopslabs ; https://github.com/linkedin/school-of-sre
- https://labex.io/linuxjourney ; https://roadmap.sh/devsecops
- https://github.com/cncf/tag-app-delivery ; https://contribute.cncf.io/community/tcgs/platform-engineering/
- https://sadservers.com/ ; https://ona.com/stories/gitpod-classic-payg-sunset
