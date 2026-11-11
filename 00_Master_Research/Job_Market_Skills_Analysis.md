# Job Market Skills Analysis: India vs International

> Research date: 2026-11-11 · 381 real job postings analysed (276 international from 95 companies; 105 India from 67 companies) · Detailed reports: [International](Job_Market_Analysis_International.md) · [India](Job_Market_Analysis_India.md) · Raw data: `_build/job_market_*.json` (every posting has its URL and access date)

## How the data was collected

Postings were pulled from public applicant-tracking-system APIs (Greenhouse, Lever, Ashby), amazon.jobs and company career pages, then keyword-tallied with word-boundary patterns. For India, LinkedIn public pages supplemented these because Naukri blocks automated access. Generic words such as "security", "monitoring" and "AI" are inflated by boilerplate and are reported separately. Both samples are one-day snapshots: indicative, not statistically representative (see the limitations in each report).

## The skills employers actually ask for

Percentages are the share of postings mentioning the skill. Core = asked in most roles; Common = frequently; Specialisation = role-specific.

| Skill | International (n=276) | India (n=105) | Verdict for the curriculum |
|---|---|---|---|
| Kubernetes (incl. EKS/AKS/GKE/OpenShift) | 58.7% (Core) | 76.2% (Core) | Mandatory for DevOps, SRE, Platform, Cloud DevOps |
| Python | 59.8% (Core) | 66.7% (Core) | Mandatory scripting/programming language |
| Go | 55.1% (Core) | 36.2% (Common) | Strongly recommended for SRE/Platform at product companies and international roles |
| AWS | 49.3% | 58.1% (Core) | Default first cloud |
| Azure | 29.3% | 41.0% | First cloud if you are targeting IT services or Microsoft-centric employers |
| GCP | 33.3% | 31.4% | Optional second cloud |
| Terraform / OpenTofu | 35.9% | 61.9% (Core) | Mandatory IaC tool (OpenTofu named in only 2 Indian postings) |
| Networking fundamentals | n/a (folded into generic) | 69.5% (Core) | Mandatory; heavily tested in interviews |
| Distributed systems / system design | 46.0% / 38.4% | 69.5% (Core) | Required from mid level; central to senior interviews |
| Troubleshooting / debugging | 43.8% | 61.0% (Core) | Mandatory; practise with live scenarios |
| Incident response / on-call | 47.1% / 38.8% | 55.2% (Core) | Expected at product companies, startups and GCCs |
| Docker / containers | 37.3% | 40.0% | Assumed baseline (often implied by Kubernetes) |
| Linux | 26.8% (38% of SRE roles) | 41.0% | Under-counted because it is assumed; treat as mandatory |
| Bash / shell | (in automation) | 39.0% | Mandatory |
| Jenkins | low | 36.2% | Learn if you are targeting Indian IT services and enterprises |
| Prometheus / Grafana | ~14% / ~12% | 35.2% / 36.2% | Mandatory observability baseline |
| Argo CD / GitOps | ~12% (23% of Platform roles) | 25.7% | Common at product companies and startups (36-41% there), weaker in IT services (19%) |
| Helm | - | 23.8% | Learn with Kubernetes |
| Ansible | - | 22.9% | Common in IT services and infrastructure roles |
| GitHub Actions | - | 21.0% | Learn one CI tool deeply (Actions/GitLab CI for product companies; Jenkins/Azure DevOps for services) |
| SLOs / error budgets | 14.1% | 24.8% | SRE specialisation |
| IAM / RBAC / least privilege | 17.8% | 31.4% | Mandatory security baseline |
| Internal developer platforms / self-service | 35.5% | 22.9% | Platform specialisation (Backstage named in 0 Indian postings) |
| AI-assisted engineering / GenAI tooling | 31.2% | 33.3% | Emerging: use AI coding/ops tools, and GPU infrastructure in AI companies |
| OpenTelemetry | ~5% | 11% | Emerging; learn after Prometheus/Grafana |
| Service mesh / chaos / policy-as-code / eBPF | rare | 7% / 5% / 5% / 0% | Specialisation only |
| DevSecOps scanners (SonarQube, Snyk, Trivy) | rare | 1-3 postings each | Security appears as IAM/RBAC and secrets in DevOps JDs; scanners matter mainly for dedicated DevSecOps roles |

## Certifications: real signal, not a requirement

- **International:** certifications are rare and never mandatory. The most-mentioned were a generic "certification" (27 postings, preferred), AWS (6), CISSP (4, security roles), GIAC and CISM/CISA (3 each). Only one posting named a Kubernetes certification. This contrasts with the Linux Foundation's 2025 finding that 71% of organisations say certifications matter when recruiting: they work as tie-breakers and HR filters, not as hard requirements.
- **India:** none of the 105 postings made a certification mandatory. Mentions cluster in IT services and consulting: Azure (AZ-104/AZ-400/AZ-305) 4, Kubernetes (CKA/CKAD/CKS) 3, AWS 3, Terraform Associate 1.
- **Recommendation:** build projects first. Add one associate-level cloud certification (AWS SAA or AZ-104) and CKA when targeting IT services, consulting or HR-filtered pipelines. See [27_Certifications](../27_Certifications/README.md).

## Experience expectations

| Level | International | India |
|---|---|---|
| Junior | Scarce (11 of 276); median ~1 year; tested on fundamentals (coding, troubleshooting) rather than tool stacks | 10% of postings; even "junior" asks 1-4 years; real fresher roles are scarce |
| Mid | Median ~2 years (title-levelled 2-4); owns services, joins on-call, writes IaC, operates Kubernetes | The largest band (48%); median minimum ~5 years at MNCs and IT services; owns pipelines, production Kubernetes and Terraform modules |
| Senior | Median 5 years; leads projects, sets reliability targets, mentors; Kubernetes and Go peak here | 7-11 years; designs platforms, owns SLOs/DR/cost, leads migrations and incident reviews |
| Staff+ | Median 8 years; cross-team technical direction, incident leadership, distributed-systems depth, cost/capacity ownership | 12+ years typical; org-wide direction, deep distributed systems and coding |

## India-specific patterns

1. **Title split:** "DevOps Engineer" is the services title; "SRE" is the product-company/MNC/GCC title; "Platform Engineer" is still rare (6 of 105).
2. **IT services** postings are templated and tool-led (Azure/Microsoft tooling, Jenkins, Ansible), mention notice periods and client-facing work, and are where certifications appear.
3. **Product companies and startups** test coding depth, SLOs, GitOps and on-call; startups lean on AWS.
4. **Global Capability Centres (GCCs)** of international firms are a major SRE/DevOps employer.
5. Work is mostly office-based or hybrid; self-hosted/on-prem infrastructure still matters at Indian fintech scale.

## Hype vs hiring

- **Real, broad demand:** Kubernetes, Terraform, Python, AWS, troubleshooting, incident response, networking.
- **Developer surveys vs infra hiring:** Docker is used by roughly 71-74% of developers but Kubernetes by only 28-30% (Stack Overflow 2025). Infrastructure JDs flip this and make Kubernetes core. Only ~18% of developers use Terraform, yet ~36% of international and ~62% of Indian infra JDs name it.
- **Talked about more than hired for:** platform engineering titles (DORA 2025: 90% of organisations run an internal platform, but platform titles are rare in India), Backstage, OpenTelemetry, service mesh, eBPF, chaos tooling, multi-cloud (mostly aspirational wording; most postings anchor on one cloud).
- **AI:** mentioned in roughly two-thirds of international JDs (often boilerplate). Explicit asks (~31-33%) are for AI-assisted tooling and GPU/LLM infrastructure.

## How this changed the curriculum

- Every career path makes **Linux, networking, Python, Git, Docker, Kubernetes, Terraform, one cloud and Prometheus/Grafana** the mandatory core (Stages 2-4).
- **Go** is recommended for SRE and Platform paths. **Jenkins, Azure DevOps and Ansible** are flagged for learners targeting Indian IT services.
- **Troubleshooting** (SadServers, KodeKloud Engineer) and **system design** are part of every Stage 7 job-readiness set.
- Platform tools (Backstage, Crossplane), service mesh, chaos engineering and eBPF are positioned as **specialisations**, not prerequisites for a first job.
- Certifications are treated as optional accelerators, sequenced after projects.

## Sources

Industry reports used (see the detailed reports for full citations and key findings): Stack Overflow Developer Survey 2025 (and partial 2026 figures); CNCF Annual Cloud Native Survey (published 2026-01-20); DORA 2025 State of AI-assisted Software Development; Linux Foundation State of Tech Talent 2025 and 2026; Datadog State of DevSecOps 2026; Naukri JobSpeak (August and September 2026); foundit Insights Tracker (June 2026); NASSCOM Strategic Review 2026; TeamLease Digital Skills & Salary Primer FY2025-26; LinkedIn Jobs on the Rise 2026 (India). Several Indian reports are cited from press coverage and are flagged as such in the India report.
