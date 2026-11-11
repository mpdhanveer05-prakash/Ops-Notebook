# Job Market Analysis - India (DevOps, SRE, Platform, Cloud, DevSecOps, Infrastructure)

Research date: 2026-11-11 | Postings analysed: **105** live India-located postings from **67** employers | Raw data: `_build/job_market_india.json`, JD texts: `_build/jd_raw_india/`

## 1. Executive summary

- **Sample.** 105 live postings accessed on 2026-11-11: MNC/GCC 43, Indian product companies 14, startups 17, IT services 31. Titles: DevOps 37, SRE 27, Cloud DevOps 10, Infrastructure 10, DevSecOps 8, Cloud 7, Platform 6.
- **What every group asks for (Core, >=50% of postings):** Kubernetes (76%), Python (67%), Terraform (62%), AWS (58%), incident management/on-call (55%), plus CI/CD, monitoring, networking, troubleshooting and scalable/distributed-systems wording. Linux appears explicitly in only 41% but is assumed almost everywhere.
- **Common (25-49%):** Git (43%), Azure (41%), Docker (40%), Bash (39%), Go (36%), Jenkins (36%), Grafana (36%), Prometheus (35%), GCP (31%), SQL (31%), IAM/RBAC (31%), GenAI/LLM tooling (33%), Argo CD/GitOps (26%).
- **IT services differ sharply from product companies.** Services JDs are templated and tool-led (Accenture: 'Must have skills: <one tool>', 'Minimum N years', '15 years full time education'), lean on Azure (58% vs 21% at Indian product cos), Azure DevOps (32%), Docker (61%), Ansible (36%) and Terraform (74%), mention clients in 15/31 postings and certifications as 'preferred', and rarely mention on-call (2/31). Product companies and startups stress on-call and incidents (71%/76%), SLOs, Go (65% of startups), GitOps and AWS (88% of startups).
- **Experience bar is high; fresher roles are scarce.** Only 11 of 105 postings (10%) ask under 3 years and none accept 0 years; median minimum experience is 5 years at MNCs and IT services, 6 at Indian product companies and 3 at startups. Market trackers agree (entry-level = 4.3% of 18,752 Indian tech postings, Sep-Oct 2026).
- **Titles:** 'DevOps' (incl. AWS/Azure/GCP DevOps) is the dominant title (47/105; 24/31 in IT services); SRE is the product/MNC/GCC title; 'Platform Engineer' titles are rare (6/105) even though platform/self-service language appears in 23%.
- **Certifications:** 13/105 postings name one; none makes it mandatory. They cluster in IT services/consulting (TCS, Infosys, Capgemini, IBM Consulting) as 'preferred'.
- **Hype vs hiring:** GenAI/agent tooling shows up in 33% of postings (mostly 'use AI tools to automate'), MLOps in 6%, GPU/HPC in 10%; named DevSecOps scanners (SonarQube/Snyk/Trivy) are almost absent; OpenTelemetry 11%. Market reports show AI/ML hiring growth (Naukri: +20% YoY, Sep 2026) while overall IT-services hiring is flat-to-negative (-4% YoY Sep 2026) and GCC hiring grows (+4% Sep, +10% Aug).

## 2. Method

Snapshot of live India-located job postings, all accessed 2026-11-11. Collection (scripted, Python standard library + PowerShell): (1) public ATS/career JSON APIs - Greenhouse boards-api (Stripe, Cloudflare, GitLab, Okta, Zscaler, SolarWinds, Sumo Logic, Smartsheet, HighRadius, MongoDB, LogicMonitor, InMobi, Thoughtworks, Observe.AI), Lever postings API (Zeta, Paytm, Hevo Data), Ashby posting API (Sarvam AI, Atlan), Workday CXS API (Cisco, NVIDIA, Mastercard, Target, Accenture), Oracle Recruiting Cloud REST (Oracle, JPMorgan Chase), SmartRecruiters API (ServiceNow, Freshworks), amazon.jobs search.json, Atlassian careers listings endpoint, IBM careers search API, Microsoft careers PCSX API and the Google careers results page; (2) LinkedIn public guest job pages (no login, paced, past-30-days filter) for IT-services firms, Indian product companies, startups and bank/industrial GCCs whose portals expose no public API. Candidate pools (373 ATS matches incl. 242 Accenture India postings, 186 portal matches, ~150 LinkedIn search cards) were filtered to India locations and DevOps-family titles; a balanced sample of 105 postings was then hand-selected (max ~10 per company; Accenture capped at 10; duplicates/reposts removed; data-platform, Salesforce-metadata 'DevOps', ERP 'systems engineer' and pure software roles excluded). Full JD text of every posting is saved in _build/jd_raw_india/. Keyword tally: case-insensitive word-boundary regexes for ~90 skills and India-specific signals, each counted once per posting; 'Go' matched case-sensitively and all 38 matches were manually verified as the Go language. required_skills = skill mentioned anywhere outside an explicitly marked preferred/nice-to-have/good-to-have section (includes responsibilities); preferred_skills = mentioned only inside such a section. Level = from the minimum years stated (Junior <3, Mid 3-6.x, Senior 7-11.x, Staff+ >=12) with title overrides only for Staff/Principal/Architect/Director (Staff+) and Intern/Junior/Graduate (Junior); title seniority words are otherwise ignored because Indian titles map loosely to experience. Role family = title keywords (DevSecOps > Cloud DevOps [cloud-vendor + DevOps titles] > SRE > DevOps > Platform > Cloud > Infrastructure) with a few manual overrides. Company groups: MNC = global companies and global capability centres (GCCs) incl. banks; Indian product = India-founded scale-ups/unicorns and listed product companies; Startup = seed-to-growth companies hiring engineers in India (some US/Singapore-HQ); IT services = services/consulting firms. Classification: Core >=50% of postings, Common 25-49%, Specialization 10-24%, Rare <10%. Market reports and interview sources were found by web search and opened where possible; secondary coverage is labelled.

Classification thresholds: **Core** >=50% of postings, **Common** 25-49%, **Specialization** 10-24%, **Rare** <10%. Percentages are share of postings mentioning the skill at least once.

## 3. Sample

| Company group | Postings | Employers |
|---|---:|---|
| MNC | 43 | Amazon, Atlassian, Cisco, Citi, Cloudflare, GitLab, Google, Helpshift, HighRadius, Hilti Technology Solutions India, IBM, JPMorgan Chase, LogicMonitor, Mastercard, Microsoft, MongoDB, NVIDIA, Okta, Oracle, ServiceNow, Smartsheet, Societe Generale GSC, SolarWinds, Stripe, Sumo Logic, Target, Zscaler, eBay |
| Indian product | 14 | Freshworks, InMobi, JioSaavn, JioStar, Juspay, Paytm, PhonePe, Postman, Razorpay, Zeta, slice |
| Startup | 17 | Aftershoot, Amura Health, Atlan, Delta6Labs, Hevo Data, JIFFY.ai, Leena AI, Netomi, Observe.AI, Platform9, Sarvam AI, Setu, Spyne, Tazapay |
| IT services | 31 | Accenture, Capgemini, Capgemini Engineering, Cognizant, Deloitte (USI), HCLTech, Infosys, LTIMindtree (LinkedIn name 'LTM'), Luxoft India (DXC), TCS, Tech Mahindra, Thoughtworks, UST, Wipro |
| **Total** | **105** | 67 employers |

Role family x company group (title-based):

| Role family | MNC | Indian product | Startup | IT services | Total |
|---|---:|---:|---:|---:|---:|
| DevOps | 8 | 5 | 7 | 17 | 37 |
| SRE | 15 | 6 | 3 | 3 | 27 |
| Infrastructure | 6 | 1 | 1 | 2 | 10 |
| Cloud DevOps | 3 | 0 | 0 | 7 | 10 |
| DevSecOps | 4 | 1 | 3 | 0 | 8 |
| Cloud | 5 | 0 | 1 | 1 | 7 |
| Platform | 2 | 1 | 2 | 1 | 6 |

Level x company group (level from minimum years stated):

| Level | MNC | Indian product | Startup | IT services | Total |
|---|---:|---:|---:|---:|---:|
| Junior | 5 | 1 | 3 | 2 | 11 |
| Mid | 20 | 5 | 6 | 19 | 50 |
| Senior | 8 | 2 | 1 | 7 | 18 |
| Staff+ | 4 | 4 | 3 | 1 | 12 |
| Unspecified | 6 | 2 | 4 | 2 | 14 |

Minimum years of experience asked (postings that state years):

| Group | Postings stating years | Median minimum | Range of minimums |
|---|---:|---:|---|
| MNC | 36/43 | 5 | 1-12 |
| Indian product | 11/14 | 6 | 1-10 |
| Startup | 10/17 | 3 | 1-9 |
| IT services | 27/31 | 5 | 2-10 |

## 4. Skill frequency - overall and by company group

n = 105 (MNC 43, Indian product 14, Startup 17, IT services 31). Generic-term rows are inflated by boilerplate and are marked *(generic)*.

| # | Skill | Category | Count | All % | MNC % | Indian product % | Startup % | IT services % | Class |
|---:|---|---|---:|---:|---:|---:|---:|---:|---|
| 1 | Monitoring/observability (generic term) *(generic)* | Observability | 84 | 80.0 | 79 | 64 | 94 | 81 | Core |
| 2 | Security (generic term) *(generic)* | Security | 82 | 78.1 | 84 | 79 | 59 | 81 | Core |
| 3 | Kubernetes (incl. EKS/AKS/GKE/OpenShift) | Containers & orchestration | 80 | 76.2 | 72 | 71 | 76 | 84 | Core |
| 4 | CI/CD (generic term) *(generic)* | CI/CD | 79 | 75.2 | 72 | 57 | 71 | 90 | Core |
| 5 | Networking fundamentals (TCP/IP, DNS, LB, VPC, firewalls) | Networking | 73 | 69.5 | 77 | 57 | 82 | 58 | Core |
| 6 | Distributed systems/system design/HA | Reliability practice | 73 | 69.5 | 77 | 79 | 71 | 55 | Core |
| 7 | Python | Programming | 70 | 66.7 | 72 | 64 | 76 | 55 | Core |
| 8 | Terraform/OpenTofu | IaC & config mgmt | 65 | 61.9 | 56 | 43 | 71 | 74 | Core |
| 9 | Troubleshooting/debugging | Ways of working | 64 | 61.0 | 72 | 43 | 41 | 64 | Core |
| 10 | AI/ML (any mention, incl. boilerplate) *(generic)* | AI | 62 | 59.0 | 72 | 36 | 65 | 48 | Core |
| 11 | AWS | Cloud | 61 | 58.1 | 56 | 43 | 88 | 52 | Core |
| 12 | Containers (generic term) *(generic)* | Containers & orchestration | 60 | 57.1 | 49 | 57 | 47 | 74 | Core |
| 13 | Infrastructure as Code (term) | IaC & config mgmt | 59 | 56.2 | 51 | 43 | 65 | 64 | Core |
| 14 | Incident management/on-call | Reliability practice | 58 | 55.2 | 60 | 71 | 76 | 29 | Core |
| 15 | Communication/stakeholder skills | Ways of working | 58 | 55.2 | 72 | 79 | 47 | 26 | Core |
| 16 | Git/version control | CI/CD | 45 | 42.9 | 44 | 14 | 35 | 58 | Common |
| 17 | Linux | OS & scripting | 43 | 41.0 | 40 | 43 | 47 | 39 | Common |
| 18 | Azure | Cloud | 43 | 41.0 | 35 | 21 | 41 | 58 | Common |
| 19 | Docker | Containers & orchestration | 42 | 40.0 | 28 | 43 | 29 | 61 | Common |
| 20 | Mentoring/leadership | Ways of working | 42 | 40.0 | 35 | 43 | 41 | 45 | Common |
| 21 | Bash/Shell scripting | OS & scripting | 41 | 39.0 | 30 | 21 | 47 | 55 | Common |
| 22 | Go | Programming | 38 | 36.2 | 42 | 36 | 65 | 13 | Common |
| 23 | Jenkins | CI/CD | 38 | 36.2 | 33 | 21 | 47 | 42 | Common |
| 24 | Grafana | Observability | 38 | 36.2 | 33 | 21 | 59 | 36 | Common |
| 25 | Prometheus | Observability | 37 | 35.2 | 33 | 21 | 47 | 39 | Common |
| 26 | Documentation/runbooks | Ways of working | 36 | 34.3 | 40 | 14 | 47 | 29 | Common |
| 27 | GenAI/LLM/AI-agent tooling | AI | 35 | 33.3 | 44 | 14 | 47 | 19 | Common |
| 28 | GCP | Cloud | 33 | 31.4 | 30 | 21 | 41 | 32 | Common |
| 29 | SQL/RDBMS (MySQL, PostgreSQL...) | Data | 33 | 31.4 | 37 | 43 | 24 | 23 | Common |
| 30 | IAM/RBAC/SSO | Security | 33 | 31.4 | 30 | 21 | 47 | 29 | Common |
| 31 | Argo CD/GitOps (Argo, Flux) | CI/CD | 27 | 25.7 | 21 | 36 | 41 | 19 | Common |
| 32 | SLO/SLI/SLA/error budgets | Reliability practice | 26 | 24.8 | 28 | 36 | 24 | 16 | Specialization |
| 33 | Storage (SAN/NAS/Ceph) | Enterprise infra | 26 | 24.8 | 26 | 36 | 24 | 19 | Specialization |
| 34 | Helm | Containers & orchestration | 25 | 23.8 | 28 | 14 | 24 | 23 | Specialization |
| 35 | Java | Programming | 24 | 22.9 | 37 | 21 | 6 | 13 | Specialization |
| 36 | Ansible | IaC & config mgmt | 24 | 22.9 | 21 | 21 | 6 | 36 | Specialization |
| 37 | Platform engineering/IDP (Backstage, self-service, golden paths) | Architecture | 24 | 22.9 | 30 | 21 | 29 | 10 | Specialization |
| 38 | GitHub Actions | CI/CD | 22 | 21.0 | 14 | 7 | 35 | 29 | Specialization |
| 39 | Vault/secrets management | Security | 21 | 20.0 | 14 | 7 | 18 | 36 | Specialization |
| 40 | CloudFormation/ARM/Bicep/Pulumi/CDK | IaC & config mgmt | 20 | 19.0 | 14 | 14 | 29 | 23 | Specialization |
| 41 | CloudWatch/Azure Monitor/Cloud Monitoring | Observability | 20 | 19.0 | 12 | 14 | 6 | 39 | Specialization |
| 42 | FinOps/cloud cost optimisation | Architecture | 19 | 18.1 | 12 | 21 | 29 | 19 | Specialization |
| 43 | Multi-cloud/hybrid (term) | Cloud | 16 | 15.2 | 26 | 7 | 12 | 6 | Specialization |
| 44 | ELK/EFK/OpenSearch | Observability | 16 | 15.2 | 19 | 14 | 12 | 13 | Specialization |
| 45 | NoSQL/caches (MongoDB, Redis, Cassandra...) | Data | 15 | 14.3 | 16 | 21 | 18 | 6 | Specialization |
| 46 | Capacity/performance engineering | Reliability practice | 15 | 14.3 | 12 | 29 | 12 | 13 | Specialization |
| 47 | Microservices | Architecture | 15 | 14.3 | 19 | 7 | 18 | 10 | Specialization |
| 48 | GitLab CI | CI/CD | 14 | 13.3 | 14 | 0 | 24 | 13 | Specialization |
| 49 | Azure DevOps (Pipelines) | CI/CD | 14 | 13.3 | 7 | 0 | 6 | 32 | Specialization |
| 50 | Disaster recovery/backup | Reliability practice | 14 | 13.3 | 9 | 21 | 6 | 19 | Specialization |
| 51 | Agile/Scrum/Jira | Ways of working | 14 | 13.3 | 14 | 0 | 6 | 23 | Specialization |
| 52 | PowerShell | OS & scripting | 13 | 12.4 | 12 | 0 | 6 | 23 | Specialization |
| 53 | Datadog | Observability | 12 | 11.4 | 14 | 7 | 12 | 10 | Specialization |
| 54 | OpenTelemetry | Observability | 12 | 11.4 | 12 | 14 | 18 | 6 | Specialization |
| 55 | Serverless (Lambda/Functions) | Cloud | 11 | 10.5 | 5 | 14 | 12 | 16 | Specialization |
| 56 | Other CI (CircleCI/TeamCity/Bamboo/Spinnaker/Tekton) | CI/CD | 10 | 9.5 | 9 | 14 | 12 | 6 | Rare |
| 57 | Splunk | Observability | 10 | 9.5 | 14 | 7 | 0 | 10 | Rare |
| 58 | Compliance frameworks (SOC2/ISO27001/PCI/FedRAMP) | Security | 10 | 9.5 | 12 | 14 | 18 | 0 | Rare |
| 59 | VMware/virtualization | Enterprise infra | 10 | 9.5 | 12 | 14 | 6 | 6 | Rare |
| 60 | GPU/HPC | AI | 10 | 9.5 | 7 | 0 | 29 | 6 | Rare |
| 61 | Ruby/Perl | Programming | 9 | 8.6 | 12 | 14 | 6 | 3 | Rare |
| 62 | SAST/DAST/SCA/OWASP tools | Security | 9 | 8.6 | 14 | 7 | 12 | 0 | Rare |
| 63 | Kafka | Data | 8 | 7.6 | 7 | 14 | 12 | 3 | Rare |
| 64 | Service mesh (Istio/Linkerd/Envoy) | Containers & orchestration | 7 | 6.7 | 5 | 7 | 12 | 6 | Rare |
| 65 | Chef/Puppet/Salt | IaC & config mgmt | 7 | 6.7 | 5 | 21 | 0 | 6 | Rare |
| 66 | Artifact repos (Artifactory/Nexus) | CI/CD | 7 | 6.7 | 5 | 14 | 0 | 10 | Rare |
| 67 | JavaScript/TypeScript/Node.js | Programming | 6 | 5.7 | 9 | 7 | 6 | 0 | Rare |
| 68 | MLOps/ML platform/inference | AI | 6 | 5.7 | 2 | 0 | 24 | 3 | Rare |
| 69 | C/C++ | Programming | 5 | 4.8 | 12 | 0 | 0 | 0 | Rare |
| 70 | OpenShift | Containers & orchestration | 5 | 4.8 | 2 | 0 | 0 | 13 | Rare |
| 71 | Oracle Cloud (OCI) | Cloud | 5 | 4.8 | 9 | 0 | 6 | 0 | Rare |
| 72 | Dynatrace/AppDynamics | Observability | 5 | 4.8 | 7 | 0 | 0 | 6 | Rare |
| 73 | Other messaging (RabbitMQ/SQS/PubSub/Kinesis) | Data | 5 | 4.8 | 2 | 0 | 12 | 6 | Rare |
| 74 | Cloud/container security platforms (Prisma, Wiz, Aqua, Falco...) | Security | 5 | 4.8 | 7 | 7 | 6 | 0 | Rare |
| 75 | Policy-as-code (OPA/Kyverno) | Security | 5 | 4.8 | 9 | 0 | 6 | 0 | Rare |
| 76 | Chaos engineering | Reliability practice | 5 | 4.8 | 0 | 14 | 6 | 6 | Rare |
| 77 | Windows/Windows Server | Enterprise infra | 4 | 3.8 | 5 | 0 | 0 | 6 | Rare |
| 78 | ITIL/ITSM | Enterprise infra | 4 | 3.8 | 5 | 0 | 6 | 3 | Rare |
| 79 | SonarQube | Security | 3 | 2.9 | 2 | 7 | 0 | 3 | Rare |
| 80 | New Relic | Observability | 2 | 1.9 | 2 | 7 | 0 | 0 | Rare |
| 81 | Snyk | Security | 2 | 1.9 | 2 | 7 | 0 | 0 | Rare |
| 82 | Active Directory/Entra ID | Enterprise infra | 2 | 1.9 | 2 | 7 | 0 | 0 | Rare |
| 83 | Trivy | Security | 1 | 1.0 | 2 | 0 | 0 | 0 | Rare |
| 84 | Mainframe | Enterprise infra | 0 | 0.0 | 0 | 0 | 0 | 0 | Rare |

Skill notes (sanity checks):

- **Monitoring/observability (generic term)**: Generic words (monitoring, alerting, observability, telemetry) - inflated; use the named tools (Prometheus, Grafana, ELK, Datadog...) for tool choices.
- **Security (generic term)**: Includes 'security best practices' and company boilerplate (e.g. security vendors' about-us text); not by itself a DevSecOps specialism signal.
- **Kubernetes (incl. EKS/AKS/GKE/OpenShift)**: The single most consistent hard-skill requirement in every company group (IT services 84%).
- **CI/CD (generic term)**: Generic CI/CD wording; named CI tools are counted separately (Jenkins 36%, GitHub Actions 21%, GitLab CI 13%, Azure DevOps 13%).
- **Networking fundamentals (TCP/IP, DNS, LB, VPC, firewalls)**: Broad pattern ('network', DNS, TCP/IP, load balancing, VPC/VNet, firewall, BGP, CDN).
- **Distributed systems/system design/HA**: Broad pattern (includes 'scalable', 'high availability', 'resilience').
- **Terraform/OpenTofu**: Highest in IT services (74%) and startups (71%); OpenTofu named in only 2 postings.
- **AI/ML (any mention, incl. boilerplate)**: Inflated by company descriptions; see 'GenAI/LLM/AI-agent tooling', 'MLOps' and 'GPU/HPC' for role-relevant AI signal.
- **Incident management/on-call**: Includes incidents, RCA, post-mortems, PagerDuty/Opsgenie, on-call. Indian product 71% / startups 77% vs IT services 29%.
- **Communication/stakeholder skills**: Product/MNC JDs 72-79% vs IT-services templated JDs 26%.
- **Linux**: Probably under-counted: many JDs assume Linux and only mention shell scripting or 'systems'.
- **Go**: Case-sensitive match; all 38 matches manually checked - every one is the Go language (usually 'Python, Go or Bash' options). Heavily product/startup-skewed (startups 65%, IT services 13%).
- **GenAI/LLM/AI-agent tooling**: Mostly 'use AI/LLM tools or copilots to automate ops' or 'support AI platforms'; Copilot/Cursor/Claude/ChatGPT named in 11 postings.
- **Argo CD/GitOps (Argo, Flux)**: Argo CD named in 21 postings; product companies/startups 36-41% vs IT services 19%.
- **Storage (SAN/NAS/Ceph)**: Mostly the generic word 'storage'.
- **GitLab CI**: Only explicit 'GitLab CI'/'GitLab pipelines' wording counts; GitLab-company boilerplate does not.
- **Azure DevOps (Pipelines)**: The Microsoft tool (not the cloud). Concentrated in IT services (32% vs 0-7% elsewhere).
- **GPU/HPC**: Concentrated in AI-infrastructure employers (Sarvam AI, NVIDIA, Oracle AI infra).
- **Windows/Windows Server**: Rare in this cloud-native-leaning sample; enterprise Windows/VMware infra roles in India are mostly titled 'system administrator' and were outside the title filter.
- **Mainframe**: No mentions in this sample.

### 4.1 Biggest differences between company groups (percentage points)

| Skill | Highest group | % | Lowest group | % | Gap (pp) |
|---|---|---:|---|---:|---:|
| Communication/stakeholder skills | Indian product | 79 | IT services | 26 | 53 |
| Go | Startup | 65 | IT services | 13 | 52 |
| Incident management/on-call | Startup | 76 | IT services | 29 | 48 |
| AWS | Startup | 88 | Indian product | 43 | 45 |
| Git/version control | IT services | 58 | Indian product | 14 | 44 |
| Grafana | Startup | 59 | Indian product | 21 | 37 |
| Azure | IT services | 58 | Indian product | 21 | 37 |
| Docker | IT services | 61 | MNC | 28 | 33 |
| Bash/Shell scripting | IT services | 55 | Indian product | 21 | 33 |
| CloudWatch/Azure Monitor/Cloud Monitoring | IT services | 39 | Startup | 6 | 33 |
| GenAI/LLM/AI-agent tooling | Startup | 47 | Indian product | 14 | 33 |
| Documentation/runbooks | Startup | 47 | Indian product | 14 | 33 |
| Azure DevOps (Pipelines) | IT services | 32 | Indian product | 0 | 32 |
| Terraform/OpenTofu | IT services | 74 | Indian product | 43 | 31 |
| Java | MNC | 37 | Startup | 6 | 31 |
| Troubleshooting/debugging | MNC | 72 | Startup | 41 | 31 |
| Ansible | IT services | 36 | Startup | 6 | 30 |
| GPU/HPC | Startup | 29 | Indian product | 0 | 29 |

## 5. Skill frequency by role family (top 30 skills)

Role-family samples are small; treat as directional. Columns show % of postings in that family.

| Skill | DevOps (n=37) | SRE (n=27) | Infrastructure (n=10) | Cloud DevOps (n=10) | DevSecOps (n=8) | Cloud (n=7) | Platform (n=6) |
|---|---:|---:|---:|---:|---:|---:|---:|
| Monitoring/observability (generic term) | 78 | 82 | 80 | 90 | 38 | 100 | 100 |
| Security (generic term) | 81 | 59 | 90 | 90 | 100 | 71 | 83 |
| Kubernetes (incl. EKS/AKS/GKE/OpenShift) | 81 | 74 | 60 | 90 | 88 | 43 | 83 |
| CI/CD (generic term) | 97 | 52 | 70 | 100 | 88 | 29 | 50 |
| Networking fundamentals (TCP/IP, DNS, LB, VPC, firewalls) | 65 | 70 | 70 | 60 | 88 | 71 | 83 |
| Distributed systems/system design/HA | 60 | 74 | 100 | 50 | 62 | 71 | 100 |
| Python | 68 | 74 | 50 | 60 | 75 | 57 | 67 |
| Terraform/OpenTofu | 78 | 44 | 50 | 60 | 88 | 29 | 67 |
| Troubleshooting/debugging | 60 | 67 | 60 | 70 | 25 | 71 | 67 |
| AI/ML (any mention, incl. boilerplate) | 51 | 70 | 80 | 20 | 75 | 86 | 33 |
| AWS | 68 | 44 | 50 | 50 | 100 | 43 | 50 |
| Containers (generic term) | 73 | 48 | 20 | 80 | 88 | 0 | 50 |
| Infrastructure as Code (term) | 73 | 44 | 20 | 70 | 75 | 14 | 67 |
| Incident management/on-call | 38 | 82 | 80 | 10 | 75 | 57 | 50 |
| Communication/stakeholder skills | 32 | 82 | 90 | 30 | 62 | 43 | 67 |
| Git/version control | 65 | 26 | 20 | 60 | 38 | 29 | 17 |
| Linux | 38 | 48 | 60 | 40 | 25 | 29 | 33 |
| Azure | 51 | 22 | 10 | 80 | 50 | 43 | 33 |
| Docker | 57 | 26 | 0 | 90 | 25 | 43 | 0 |
| Mentoring/leadership | 35 | 48 | 60 | 0 | 50 | 43 | 50 |
| Bash/Shell scripting | 54 | 30 | 0 | 60 | 50 | 14 | 33 |
| Go | 30 | 48 | 40 | 0 | 50 | 29 | 67 |
| Jenkins | 51 | 18 | 10 | 60 | 38 | 29 | 33 |
| Grafana | 51 | 41 | 20 | 10 | 0 | 43 | 33 |
| Prometheus | 51 | 41 | 10 | 10 | 0 | 43 | 33 |
| Documentation/runbooks | 27 | 41 | 40 | 20 | 38 | 29 | 67 |
| GenAI/LLM/AI-agent tooling | 24 | 44 | 60 | 0 | 50 | 43 | 17 |
| GCP | 30 | 22 | 30 | 30 | 38 | 57 | 50 |
| SQL/RDBMS (MySQL, PostgreSQL...) | 32 | 56 | 20 | 10 | 12 | 14 | 17 |
| IAM/RBAC/SSO | 43 | 26 | 0 | 10 | 75 | 14 | 33 |

## 6. India-specific patterns

1. **IT-services JDs are templated, tool-led and light on soft skills and on-call.** All 10 sampled Accenture JDs use the same template ('Project Role / Must have skills: <one tool> / Good to have skills / Minimum N year(s) of experience / Educational Qualification: 15 years full time education'); 9 of 31 IT-services postings carry the '15 years full time education' line. IT services mention communication/stakeholder skills in 26% of postings vs 72-79% at MNCs and Indian product companies, and incident/on-call language in 29% vs 60-77%.
2. **IT services lean on Microsoft/Azure tooling and classic automation; startups lean on AWS.** Azure: IT services 58% vs MNC 35%, Indian product 21%, startups 41%. Azure DevOps (tool): IT services 32% vs 0-7% elsewhere. Ansible 35%, Docker 61%, CloudWatch/Azure Monitor 39%, Vault/secrets 35% are all highest in IT services. AWS: startups 88% vs MNC 56%, IT services 52%, Indian product 43%. Market context: PrepNPlaced's tracker of 18,752 Indian tech postings (via Careers360, 27 Oct 2026) found Azure in 19.2%, AWS 17.1%, GCP 8.5% of all postings.
3. **'DevOps' is the services title; 'SRE' is the product-company/MNC title; 'Platform Engineer' is still rare.** DevOps + Cloud DevOps titles = 24 of 31 IT-services postings (77%) but only 11 of 43 MNC postings. SRE titles: MNC 15/43 (35%), Indian product 6/14 (43%), IT services 3/31 (10%). Cloud-vendor-prefixed titles ('AWS DevOps Engineer', 'Azure DevOps Engineer', 'GCP DevOps Engineer + Harness') occur only in IT-services/consulting postings. Only 6 of 105 titles are Platform roles. PrepNPlaced: DevOps = 1,685 of 18,752 postings (9.0%), third-largest role category.
4. **High experience asks; genuine fresher roles are scarce.** Only 11 of 105 postings (10%) ask under 3 years and none accept 0 years (lowest: '1+', Amazon SDE I, Aftershoot SDE 1). Median minimum years: MNC 5, IT services 5, Indian product 6, startups 3. PrepNPlaced: entry-level = 4.3% of 18,752 postings (Sep-Oct 2026). Naukri JobSpeak Sep 2026: fresher hiring +1% YoY vs +5-7% for 8-16 years' experience.
5. **Level labels map loosely to experience; experience ranges are put in titles.** Sumo Logic 'Senior SRE - I' asks 3+ yrs; ServiceNow 'Senior Software Engineer, DevOps' 3-5; Okta 'Senior SRE' 5+; eBay 'MTS 1, SRE' 6+; Platform9 'DevOps Engineer-1' 3-6; Wipro 'DEVOPS ENGINEER L3' 6-9; Accenture 'DevOps Architect' 7.5+. PhonePe and Cisco put ranges in titles, e.g. 'Site Reliability Engineer - On-Prem (1 to 4 Years)', 'Site Reliability Engineer ... (4-7 Years)'.
6. **Notice-period / immediate-joiner language appears only in services and vendor postings.** 4 of 31 IT-services postings (e.g. Luxoft India 'Senior DevOps Engineer - Immediate Joiner'); 0 of 74 MNC, Indian-product and startup postings.
7. **Client-facing work is a services marker.** 'Client' wording in 15 of 31 IT-services postings (48%) vs 2/14 Indian product and 1/17 startups; IBM Consulting JDs open with 'long-term client relationships'; TCS candidates report vendor + TCS + client interview rounds (self-reported, Glassdoor).
8. **On-call is explicit at product companies and startups.** 'On-call' appears in 9/17 startup postings (53%), 13/43 MNC (30%), 4/14 Indian product (all three PhonePe SRE postings: 'participate in the on-call rotation') and 2/31 IT services. Shift/24x7 wording: 11/105.
9. **Coding depth, SLOs and GitOps separate product/startup roles from services roles.** Go: startups 65%, MNC 42%, Indian product 36%, IT services 13%. SLO/SLI/error budgets: Indian product 36%, MNC 28%, IT services 16%. Argo CD/GitOps: startups 41%, Indian product 36%, IT services 19%. Python: startups 76%, MNC 72%, IT services 55%.
10. **Global Capability Centres (GCCs) are a major SRE/DevOps employer.** Sample includes JPMorgan Chase, Citi, Societe Generale GSC, Mastercard, Target, Hilti and eBay India centres; LinkedIn searches also surfaced SRE roles at Walmart Global Tech, Wells Fargo, BNP Paribas and Jefferies centres. Naukri JobSpeak: GCC hiring +10% YoY in Aug 2026 and +4% in Sep 2026 (Hyderabad +23%) while IT/Software Services fell 4% in Sep.
11. **Certifications are a services/consulting signal and never mandatory in this sample.** 13 of 105 postings name a certification (IT services 5, MNC 4, startups 3, Indian product 1) and none makes one a must-have. All 3 sampled TCS postings list AWS/Azure/GCP/CKA/Terraform certifications under 'Preferred'; Infosys: 'AZ-400 ... highly preferred'; Capgemini: GCP Professional certification 'a strong plus'; IBM Consulting lists Azure/AWS administration certification among its skill bullets; Amura Health and Tazapay (startups) list AWS certifications as nice-to-have; Zeta's DevSecOps role lists them among qualifications without a must/preferred marker. Among big-tech/product MNCs only Target (CKA/CKAD, preferred) and Smartsheet (CISSP/OSCP, nice-to-have) mention any.
12. **Degree wording is mostly an MNC and services formality.** 36 of 105 postings mention a B.E./B.Tech/Bachelor's/MCA or equivalent (MNC 17/43, IT services 14/31, Indian product 3/14, startups 2/17).
13. **Office-based or hybrid work dominates; remote is rare.** Hybrid/work-from-office wording in 28/105 vs remote in 10/105; PrepNPlaced found remote = 0.8% of Indian tech postings.
14. **Self-hosted/on-prem infrastructure still matters at Indian fintech scale.** PhonePe advertises separate 'SRE - On-Prem' and 'SRE - AWS' tracks; 17 of 105 postings mention on-prem, bare metal or data centres.
15. **AI enters DevOps JDs as tooling and GPU infrastructure, more at MNCs and AI startups.** GenAI/LLM/agent/copilot wording in 33% of postings (MNC 44%, startups 47%, IT services 19%, Indian product 14%); GPU/HPC 29% of startup postings (Sarvam AI) vs 7% MNC; MLOps 6%. Deloitte (USI) and LTIMindtree advertise 'Applied AI SRE' and 'DevOps Engineer - AI Platforms' titles.

Signal counts by group (postings containing the wording):

| Signal | MNC | Indian product | Startup | IT services | All |
|---|---:|---:|---:|---:|---:|
| Client/customer-facing or client mention | 10/43 | 2/14 | 1/17 | 15/31 | 28/105 |
| Shift/24x7/weekend support | 7/43 | 1/14 | 1/17 | 2/31 | 11/105 |
| On-call explicitly | 13/43 | 4/14 | 9/17 | 2/31 | 28/105 |
| Notice period / immediate joiner | 0/43 | 0/14 | 0/17 | 4/31 | 4/105 |
| Hybrid / work-from-office | 16/43 | 4/14 | 5/17 | 3/31 | 28/105 |
| Remote mention | 6/43 | 1/14 | 2/17 | 1/31 | 10/105 |
| Degree mention (B.E./B.Tech/Bachelor/MCA) | 17/43 | 3/14 | 2/17 | 14/31 | 36/105 |
| Templated "15 years full time education" | 0/43 | 0/14 | 0/17 | 9/31 | 9/105 |
| Any certification mention (excl. TLS "certificates") | 9/43 | 1/14 | 3/17 | 6/31 | 19/105 |

## 7. What freshers are realistically expected to know

Only 11 of 105 postings were junior (minimum ask under 3 years). None accepted zero experience, so in India most true fresher entry happens through campus drives and graduate programmes (e.g. HashedIn by Deloitte's on-campus 'DevOps Engineer-1' drive reported on GeeksforGeeks) or by moving from support/sysadmin/developer roles, rather than through public DevOps job postings.

| Company | Group | Title | Years asked | URL |
|---|---|---|---|---|
| Amazon | MNC | System Development Engineer I, Amazon | 1+ | https://www.amazon.jobs/en/jobs/10576573/system-development-engineer-i-amazon |
| Cisco | MNC | Cloud Engineer | 1-3 | https://cisco.wd5.myworkdayjobs.com/Cisco_Careers/job/Bangalore-India/Cloud-Engineer_2025418-1 |
| SolarWinds | MNC | Site Reliability Engineer | 2+ | https://jobs.solarwinds.com/job-detail/?gh_jid=4733953005&gh_jid=4733953005 |
| Accenture | IT services | DevOps Engineer | 2+ | https://accenture.wd103.myworkdayjobs.com/AccentureCareers/job/Chennai/DevOps-Engineer_ATCI-5547115-S2020355-1 |
| Accenture | IT services | Infrastructure Engineer | 2+ | https://accenture.wd103.myworkdayjobs.com/AccentureCareers/job/Jaipur/Infrastructure-Engineer_ATCI-5707313-S2063665-1 |
| PhonePe | Indian product | Site Reliability Engineer - On-Prem (1 to 4 Years) | 1-4 | https://www.linkedin.com/jobs/view/4478971891 |
| Netomi | Startup | Devops Engineer - I | 2+ | https://www.linkedin.com/jobs/view/4476029281 |
| Aftershoot | Startup | Cloud Platform Engineer (SDE 1) | 1+ | https://www.linkedin.com/jobs/view/4488431088 |
| JIFFY.ai | Startup | Site Reliability Engineer_CloudOps | 2-3 | https://www.linkedin.com/jobs/view/4487485762 |
| Helpshift | MNC | DevOps SE I | 2-4 | https://www.linkedin.com/jobs/view/4484440449 |
| Microsoft | MNC | Cloud Network Engineer II | 1+ | https://apply.careers.microsoft.com/careers/job/1970393557044303 |

Most frequent skills in these junior postings: Distributed systems/system design/HA (91%), AWS (73%), Troubleshooting/debugging (73%), Security (generic term) (73%), Monitoring/observability (generic term) (73%), Networking fundamentals (TCP/IP, DNS, LB, VPC, firewalls) (73%), Incident management/on-call (64%), AI/ML (any mention, incl. boilerplate) (64%), Python (64%), CI/CD (generic term) (55%), Communication/stakeholder skills (55%), Linux (55%), Terraform/OpenTofu (55%), Kubernetes (incl. EKS/AKS/GKE/OpenShift) (45%).

Realistic fresher baseline implied by the junior postings and the market data:

- Linux command line, processes, permissions, systemd, logs; networking basics (TCP/IP, DNS, HTTP, load balancers, subnets/VPC).
- One cloud in depth - AWS first (most common overall and in startups), Azure second (IT services); core compute, networking, IAM, storage, monitoring.
- Scripting in Python and Bash; Git; one CI tool (Jenkins or GitHub Actions; Azure DevOps for services roles).
- Docker and Kubernetes fundamentals (deployments, services, ingress, Helm basics); Terraform basics.
- Monitoring/alerting basics (Prometheus/Grafana or the cloud-native tool) and how to take part in incident response and on-call (PhonePe and Amazon junior roles name this).
- Communication and documentation; for services roles, comfort with client interaction and process (ITIL-style change/incident handling).
- Certifications help mainly for services firms (preferred, never mandatory in this sample); hands-on projects matter more for product companies and startups.

## 8. Certifications

13 of 105 postings name at least one certification (by group: MNC 4/43, Indian product 1/14, Startup 3/17, IT services 5/31). No posting makes a certification mandatory.

| Certification | Postings | Typical wording | Notes |
|---|---:|---|---|
| Generic "relevant cloud certifications" | 7 | nice-to-have | postings mentioning: 7/105; wording counts {'listed (no section marker)': 2, 'nice-to-have': 3, 'listed under qualifications (no preference marker)': 1, 'preferred': 1}; by group {'MNC': 3, 'Indian product': 1, 'IT services': 2, 'Startup': 1}; companies: Capgemini, IBM, Infosys, Smartsheet, Tazapay, Zeta. typical_wording = most common explicit marker; 'listed under qualifications' mapped to required; unmarked mapped to preferred. |
| Microsoft Azure certification (AZ-104/AZ-400/AZ-305 etc.) | 4 | preferred | postings mentioning: 4/105; wording counts {'listed (no section marker)': 1, 'preferred': 3}; by group {'MNC': 1, 'IT services': 3}; companies: IBM, Infosys, TCS. typical_wording = most common explicit marker; 'listed under qualifications' mapped to required; unmarked mapped to preferred. |
| Kubernetes certification (CKA/CKAD/CKS) | 3 | preferred | postings mentioning: 3/105; wording counts {'preferred': 2, 'listed under qualifications (no preference marker)': 1}; by group {'MNC': 1, 'Indian product': 1, 'IT services': 1}; companies: TCS, Target, Zeta. typical_wording = most common explicit marker; 'listed under qualifications' mapped to required; unmarked mapped to preferred. |
| AWS certification | 3 | preferred | postings mentioning: 3/105; wording counts {'listed under qualifications (no preference marker)': 1, 'preferred': 1, 'nice-to-have': 1}; by group {'Indian product': 1, 'IT services': 1, 'Startup': 1}; companies: Amura Health, TCS, Zeta. typical_wording = most common explicit marker; 'listed under qualifications' mapped to required; unmarked mapped to preferred. |
| Security certs (CISSP/CEH/OSCP/Security+/CCSP) | 1 | nice-to-have | postings mentioning: 1/105; wording counts {'nice-to-have': 1}; by group {'MNC': 1}; companies: Smartsheet. typical_wording = most common explicit marker; 'listed under qualifications' mapped to required; unmarked mapped to preferred. |
| Cisco (CCNA/CCNP) | 1 | nice-to-have | postings mentioning: 1/105; wording counts {'nice-to-have': 1}; by group {'Startup': 1}; companies: Observe.AI. typical_wording = most common explicit marker; 'listed under qualifications' mapped to required; unmarked mapped to preferred. |
| HashiCorp Terraform Associate | 1 | preferred | postings mentioning: 1/105; wording counts {'preferred': 1}; by group {'IT services': 1}; companies: TCS. typical_wording = most common explicit marker; 'listed under qualifications' mapped to required; unmarked mapped to preferred. |
| Google Cloud certification | 1 | preferred | postings mentioning: 1/105; wording counts {'preferred': 1}; by group {'IT services': 1}; companies: TCS. typical_wording = most common explicit marker; 'listed under qualifications' mapped to required; unmarked mapped to preferred. |

Per-posting certification mentions:

- IBM - Infrastructure Specialist-Azure DevOps: Microsoft Azure certification (AZ-104/AZ-400/AZ-305 etc.) (listed (no section marker)); Generic "relevant cloud certifications" (listed (no section marker))
- IBM - Infrastructure Specialist-AWS DevOps: Generic "relevant cloud certifications" (listed (no section marker))
- Target - Sr Engineer - Managed Kubernetes: Kubernetes certification (CKA/CKAD/CKS) (preferred)
- Smartsheet - Sr. DevSecOps  Engineer  (Hybrid in Bangalore): Security certs (CISSP/CEH/OSCP/Security+/CCSP) (nice-to-have); Generic "relevant cloud certifications" (nice-to-have)
- Zeta - DevSecOps Engineer II: AWS certification (listed under qualifications (no preference marker)); Kubernetes certification (CKA/CKAD/CKS) (listed under qualifications (no preference marker)); Generic "relevant cloud certifications" (listed under qualifications (no preference marker))
- Observe.AI - Staff Infrastructure Security Engineer: Cisco (CCNA/CCNP) (nice-to-have)
- TCS - AWS Devops Engineer: AWS certification (preferred); Microsoft Azure certification (AZ-104/AZ-400/AZ-305 etc.) (preferred); Kubernetes certification (CKA/CKAD/CKS) (preferred); HashiCorp Terraform Associate (preferred)
- TCS - Azure DevOps Engineer: Microsoft Azure certification (AZ-104/AZ-400/AZ-305 etc.) (preferred)
- TCS - GCP DevOps Engineer + Harness: Google Cloud certification (preferred)
- Infosys - Azure DevOps Engineer: Microsoft Azure certification (AZ-104/AZ-400/AZ-305 etc.) (preferred); Generic "relevant cloud certifications" (preferred)
- Capgemini - DevOps Engineer: Generic "relevant cloud certifications" (nice-to-have)
- Amura Health - DevOps Engineer: AWS certification (nice-to-have)
- Tazapay - Senior DevOps Engineer: Generic "relevant cloud certifications" (nice-to-have)

## 9. Level expectations

| Level | Years | Expectations |
|---|---|---|
| Junior (0-2 yrs) | Postings asked 1+ to 2-4 years; none in the sample accepted 0 years. 11 of 105 postings (10%). | Linux and networking basics, one cloud (AWS most often), scripting in Python/Bash, CI/CD basics (Jenkins or GitHub Actions), Docker and Kubernetes fundamentals, Terraform basics, monitoring basics, troubleshooting, and participation in on-call/incident response (e.g. Amazon System Development Engineer I 1+ yr; PhonePe SRE On-Prem 1-4 yrs 'participate actively in the on-call rotation'; Aftershoot Cloud Platform Engineer SDE 1 1+ yr; Cisco Cloud Engineer 1-3 yrs; Netomi DevOps Engineer I 2+; Accenture DevOps/Infrastructure Engineer 2 yrs min). Junior titles can be misleading: Platform9 'DevOps Engineer-1' asks 3-6 yrs and eBay 'MTS 1, SRE' asks 6+. |
| Mid (3-6 yrs) | Most common band: 50 of 105 postings (48%); median minimum ask 5 yrs at MNCs and IT services. | Own CI/CD pipelines end-to-end; run production Kubernetes (EKS/AKS/GKE) with Helm; write Terraform modules; deep knowledge of one cloud (AWS or Azure); Python/Bash automation (Go at product companies/startups); observability with Prometheus/Grafana/ELK/Datadog; incident handling, RCA and on-call; secrets/IAM basics. IT-services mid roles are framed around one 'must-have skill' (e.g. Azure DevOps, Kubernetes, GCP) plus years; product-company mid roles add SLOs, capacity planning and coding. |
| Senior (7-11 yrs) | 18 of 105 postings (17%); typical asks 7+, 8+ or 8-12 yrs. | Design and own platforms and reliability (SLOs, DR/multi-region, capacity, cost), lead migrations and incident reviews, set standards for IaC/CI/CD/security, mentor engineers, work with stakeholders/clients; strong troubleshooting across Linux, networking and distributed systems. |
| Staff+ (Staff/Principal/Architect/Director or 12+ yrs) | 12 of 105 postings (11%); asks range 5+ (Oracle Principal SRE) to 12+ (Stripe Staff Engineer). | Org-wide technical direction for infrastructure/reliability, deep distributed-systems and coding ability (Go/Python/Java), architecture of multi-cloud or large Kubernetes estates, leading major incidents, mentoring (100% of Staff+ postings mention mentoring/leadership) and cross-team influence. |
| Unspecified | 14 postings state no years (e.g. Sarvam AI, IBM, GitLab, Microsoft-style templates). | Skill-based descriptions; these skew towards Kubernetes (93%), networking and IaC. |

- **Junior (n=11) most frequent skills:** Distributed systems/system design/HA (91%), AWS (73%), Troubleshooting/debugging (73%), Security (generic term) (73%), Monitoring/observability (generic term) (73%), Networking fundamentals (TCP/IP, DNS, LB, VPC, firewalls) (73%), Incident management/on-call (64%), AI/ML (any mention, incl. boilerplate) (64%), Python (64%), CI/CD (generic term) (55%), Communication/stakeholder skills (55%), Linux (55%)
- **Mid (n=50) most frequent skills:** Security (generic term) (86%), Monitoring/observability (generic term) (80%), CI/CD (generic term) (78%), Kubernetes (incl. EKS/AKS/GKE/OpenShift) (76%), Networking fundamentals (TCP/IP, DNS, LB, VPC, firewalls) (72%), Python (72%), Distributed systems/system design/HA (68%), Troubleshooting/debugging (66%), AI/ML (any mention, incl. boilerplate) (62%), Terraform/OpenTofu (62%), Containers (generic term) (62%), AWS (60%)
- **Senior (n=18) most frequent skills:** Monitoring/observability (generic term) (83%), Kubernetes (incl. EKS/AKS/GKE/OpenShift) (78%), CI/CD (generic term) (78%), Python (72%), Security (generic term) (72%), Distributed systems/system design/HA (67%), Containers (generic term) (67%), Infrastructure as Code (term) (61%), Communication/stakeholder skills (56%), AI/ML (any mention, incl. boilerplate) (56%), Terraform/OpenTofu (56%), Troubleshooting/debugging (56%)
- **Staff+ (n=12) most frequent skills:** Mentoring/leadership (100%), Distributed systems/system design/HA (92%), Kubernetes (incl. EKS/AKS/GKE/OpenShift) (83%), CI/CD (generic term) (83%), Security (generic term) (83%), Monitoring/observability (generic term) (83%), Incident management/on-call (83%), Networking fundamentals (TCP/IP, DNS, LB, VPC, firewalls) (75%), Terraform/OpenTofu (75%), Python (67%), Communication/stakeholder skills (67%), Go (67%)

## 10. Interview patterns in India

**Product companies, big tech and GCCs** run multi-round loops that mix (a) coding or scripting (DSA-lite for SRE/DevOps, often Python or Go), (b) system design with reliability/cost trade-offs (Atlassian: a 60-minute systems design round), (c) scenario-based troubleshooting (Linux, networking, Kubernetes, incident handling) and (d) behavioural/values rounds (Amazon Leadership Principles with STAR answers; Atlassian values interview), sometimes followed by a hiring committee. Their JDs foreshadow on-call, RCA and SLO questions.

**IT services and consulting** interviews are reported (self-reported sources) as tool-centric Q&A aligned to the JD's must-have skill, a hands-on/scenario round (CI/CD, Kubernetes, Terraform, Linux, cloud services), managerial and HR rounds, and - for client-billed positions - an additional client interview. Notice period and joining date are part of the conversation (immediate joiners are explicitly sought in some postings). Campus hiring for DevOps tracks uses online tests plus fundamentals (DevOps concepts, Docker/Git commands, networking, SQL).

| Topic | Details | Source | Reliability |
|---|---|---|---|
| Amazon (AWS India) - behavioural loop on Leadership Principles | Official prep page: candidates meet several interviewers individually, each assessing different aspects; prepare examples against Amazon's Leadership Principles and answer behavioural questions in STAR format. Technical depth for SDE/SysDE roles is in addition to this (not detailed on this page). | https://amazon.jobs/en-gb/landing_pages/in-person-interview | Official |
| Atlassian (Bengaluru) - engineering interview stages | Official page lists a coding interview (data structures + code design), a 60-minute systems design interview that focuses on exploring trade-offs such as reliability and cost rather than code, a manager interview, a values interview (often with an interviewer from outside the team) and a hiring-committee review. | https://www.atlassian.com/company/careers/resources/interviewing/engineering | Official |
| What product-company/MNC SRE postings say will be assessed | Employer JDs stress production incident response and RCA, on-call rotations, Linux and network troubleshooting, Kubernetes/Terraform, and coding in Python or Go (e.g. PhonePe SRE: 'participate in the on-call rotation to handle active incidents ... and draft initial RCA reports'; Zscaler puts 'Linux/Network troubleshooting/Scripting' in the title; Okta/JPMorgan titles name 'K8s, Terraform, Python'). Expect scenario-based troubleshooting plus scripting/coding rounds. | https://www.linkedin.com/jobs/view/4461866992 | Official |
| TCS DevOps - tool-centric technical rounds, sometimes with a client round | Candidate reports describe a technical round on the tools in the JD, a hands-on/scenario round (Kubernetes, Terraform), then managerial/HR; some report separate vendor, TCS and client interviews. Typical questions: what happens after a developer pushes to GitHub, CI/CD with Terraform/Ansible, Linux commands, AWS services. | https://www.glassdoor.co.in/Interview/TCS-Interview-E3211746-RVW97518631.htm | Self-reported |
| TCS DevOps interview questions (aggregated) | AmbitionBox aggregates candidate-submitted TCS DevOps interview questions (Jenkins pipelines, Docker/Kubernetes basics, Git, Linux, cloud services). | https://ambitionbox.com/interviews/tcs-interview-questions/devops | Self-reported |
| Capgemini DevOps - Kubernetes depth and CI/CD design | Self-reported experiences mention in-depth Kubernetes questions and an end-to-end CI/CD architecture question; difficulty reported as moderate. | https://www.jointaro.com/interviews/companies/capgemini/experiences/devops-engineer-india-september-5-2025-accepted-offer-positive-fc18b190 | Self-reported |
| Razorpay Senior DevOps - multi-round coding + technical loop | A self-reported Senior DevOps Engineer experience describes four rounds mixing coding and technical/infra discussion. | https://www.jointaro.com/interviews/companies/razorpay/experiences/senior-devops-engineer-india-october-23-2025-accepted-offer-neutral-e87a2a07 | Self-reported |
| Campus/fresher DevOps hiring (HashedIn by Deloitte DevOps Engineer-1) | On-campus drive with separate SDE and DevOps tests; interview asked what DevOps is, which tools are used, Docker and Git commands, and why DevOps rather than development. | https://www.geeksforgeeks.org/?p=1042420 | Community |
| Campus DevOps hiring (Increff) - CS fundamentals over DSA | Candidate reports the technical round focused on networking, SQL and databases rather than coding puzzles; advice was to revise CS fundamentals. | https://www.geeksforgeeks.org/?p=869840 | Community |
| Small product/services firm (rtCamp) - take-home then technical round | Take-home assignment followed by a video technical round starting with Git vs GitHub and Linux basics. | https://www.geeksforgeeks.org/?p=1041634 | Community |
| Scenario questions seen in India DevOps interviews | Self-reported Glassdoor entries (Genpact and others, 2025-2026) cite Kubernetes autoscaling, deployment strategies, Linux troubleshooting and diagnosing a site-to-site VPN outage between AWS and on-prem. | https://www.glassdoor.co.in/Interview/Genpact-Interview-E42613-RVW95556152.htm | Self-reported |

## 11. Indian market demand reports

### Naukri JobSpeak - September 2026 data
Publisher: Naukri.com (Info Edge India) | Date: 2026-10-06 | URL: https://www.naukri.com/blog/naukri-jobspeak-october-2026-white-collar-hiring-ai-ml-growth/

- White-collar hiring +2% YoY (JobSpeak Index 3053 vs 3002).
- AI/ML roles +20% YoY; IT/Software Services hiring -4% YoY, but AI/ML hiring within IT +11%.
- GCC hiring +4% YoY; Hyderabad GCC hiring +23%, Chennai +13%, Pune +11%, Bengaluru +3%.
- Fresher hiring +1% YoY; 4-7 yrs -2%; 8-12 yrs +5%; 13-16 yrs +7%; 16+ yrs +5%.
- Engineering - Hardware & Networks function +19%.

### Naukri JobSpeak - August 2026 data
Publisher: Naukri.com (Info Edge India) | Date: 2026-09-07 | URL: https://www.naukri.com/blog/naukri-jobspeak-white-collar-hiring-grows-14-in-aug-fresher-hiring-ai-roles-lead/

- White-collar hiring +14% YoY (index 3028 vs 2664), partly a festive-calendar base effect per Info Edge's CEO.
- IT/Software Services +11% YoY; within IT, AI/ML +22% and IT & Information Security roles +32%.
- GCC hiring +10% YoY (Hyderabad +28%, Chennai +21%, Pune +15%, Bengaluru +13%).
- Fresher hiring +15% YoY.
- Read with the September release: month-to-month swings are large, so single-month figures are weak evidence.

### Naukri World AI Day / 'AI at Work' report 2026 (press coverage)
Publisher: Naukri.com (Info Edge India); reported by PTI via Telangana Today | Date: 2026-07-17 | URL: https://telanganatoday.com/ai-skills-feature-in-15-4-per-cent-of-tech-job-descriptions-naukri-report

- AI-related skills appear in 15.4% of technology job descriptions, up from 0.9% in 2020 (over 3 lakh JDs analysed).
- AI hiring grew fastest for 13-16+ years' experience; demand rose in the Rs 40-49 lakh and Rs 50 lakh+ brackets.
- Secondary coverage of the report; DevOps/cloud skills not itemised.

### Tech hiring tracker (PrepNPlaced) - reported by Careers360
Publisher: PrepNPlaced; Careers360 News | Date: 2026-10-27 | URL: https://news.careers360.com/tech-hiring-india-2026-entry-senior-level-jobs-data-engineering-share-doubles-freshers-experienced-linkedin-naukri-job-posting/amp

- 18,752 live tech postings from LinkedIn and Naukri company feeds, 26 Sep - 26 Oct 2026.
- DevOps = 1,685 postings (9.0%), behind Software Engineer (20.3%) and Data Analyst (13.5%).
- Entry/junior = 799 postings (4.3%); senior = 51.5%; 12 senior openings per entry-level opening.
- Cloud mentions: Azure 19.2%, AWS 17.1%, GCP 8.5%; Python 28.2%, SQL 21.6%; remote 0.8%.
- Smaller private tracker - useful directional signal, not an official statistic.

### foundit Insights Tracker - June 2026 edition (PDF)
Publisher: foundit (formerly Monster APAC & ME) | Date: 2026-07 | URL: https://www.foundit.in/career-advice/wp-content/uploads/2026/07/foundit-Insights-Tracker-June26-Trends-2.pdf

- UNVERIFIED (PDF downloaded but its text could not be machine-extracted; figures are the search index's extraction of this PDF): role-wise YoY growth Data Engineers 32%, DevOps Engineers 29%, Cybersecurity Experts 27%, Cloud Architects 25%, AI/ML Specialists 22%.
- If confirmed, DevOps would be among the fastest-growing role categories on foundit; verify against the PDF before quoting.

### foundit IT hiring trends report (press coverage, not opened)
Publisher: foundit; reported by YourStory | Date: 2026-05 | URL: https://www.yourstory.com/2026/05/ai-cloud-and-cybersecurity-driving-it-jobs-demand-says-foundit-report

- UNVERIFIED (page returned HTTP 403; figures from search-result summary): AI/ML, cloud and cybersecurity together ~65% of tech hiring demand; IT demand expected +6% YoY in 2026; GCCs expected to create ~132,000 jobs.

### NASSCOM Strategic Review 2026 (press coverage)
Publisher: NASSCOM; reported by Business Today | Date: 2026-02-24 | URL: https://www.businesstoday.in/amp/latest/corporate/story/it-industry-likely-to-hire-135000-employees-in-fy26-projects-nasscom-517760-2026-02-24

- Indian tech industry added about 135,000 people (net) in FY26, vs about 133,000 in FY25 - with GCCs cited as the main driver.
- Campus hiring has fallen significantly from earlier levels (NASSCOM officials).
- AI revenues of IT companies estimated at $10-12 bn in FY26 (at best ~5-6% of revenue for some firms).
- Context: net additions of ~135k on a ~5.8-5.9 million workforce mean slow headcount growth; the NASSCOM press-release PDF (https://nasscom.in/sites/default/files/media_pdf/Nasscom%20SR%20Press%20release.pdf) could not be machine-read here, so revenue totals are not quoted.

### TeamLease Digital - Digital Skills & Salary Primer FY2025-26 (press coverage)
Publisher: TeamLease Digital; reported by Storyboard18 | Date: 2025-08-28 | URL: https://www.storyboard18.com/amp/how-it-works/indias-ai-talent-gap-to-widen-53-by-2026-cloud-computing-faces-up-to-60-demand-supply-mismatch-79776.htm

- Cloud computing faces a 55-60% demand-supply mismatch; AI talent gap expected to reach 53% by 2026.
- GCC cloud salaries projected Rs 24 -> 28 LPA by FY27; senior cloud architects up to Rs 45 LPA; IT products & services cloud roles Rs 31.5 -> 37.5 LPA.
- GCCs projected at 22-25% of net new white-collar tech jobs in 2025.
- Older (Aug 2025) and salary-survey based; a later Oct 2026 TeamLease GCC report could not be opened (certificate error) and is not used.

### LinkedIn Jobs on the Rise 2026 - India, Hyderabad list (press coverage)
Publisher: LinkedIn; reported by Deccan Chronicle | Date: 2026-01-21 | URL: https://www.deccanchronicle.com/jobs-and-education/ai-engineer-is-fastest-growing-job-role-in-hyderabad-linkedin-2026-report-1931848

- Hyderabad top 10: AI Engineer (#1), Marketing Strategist, Solutions Analyst, VP Business Strategy, HR Representative, VP Business Development, Interior Design Consultant, Machine Learning Researcher, Head of Supply Chain Management, Advertising Sales Director.
- No DevOps, SRE, cloud or platform title appears in that list.
- 'Jobs on the Rise' ranks title growth, not vacancy volume, so it says little about how many DevOps/SRE roles are open.

**Reading the reports:** real hiring signals are the job-posting-based measures (Naukri JobSpeak, PrepNPlaced posting counts, this sample). Survey/salary primers and "jobs on the rise" lists measure skill gaps, pay or title growth, not open roles, and AI-heavy headlines often reflect small bases. Month-to-month JobSpeak swings (+14% Aug, +2% Sep 2026) are partly festive-calendar effects, as Info Edge itself notes.

## 12. Hype vs hiring

| Technology / claim | Observation from postings and reports |
|---|---|
| Kubernetes | Real, broad hiring signal: 76% of postings, and at least 71% in every company group (IT services 84%). |
| Terraform / Infrastructure as Code | Real: Terraform in 62% of postings (IT services 74%, startups 71%). OpenTofu named in only 2 postings; Pulumi 2, Crossplane 3. |
| Generative AI / LLMs / AI agents | Market reports show strong AI/ML growth (Naukri: AI/ML +20% YoY in Sep 2026; AI skills in 15.4% of tech JDs), and 33% of DevOps-family postings mention GenAI/LLM/agent/copilot tooling - but mainly as 'use AI tools for automation' or 'support AI platforms'. MLOps terms appear in 6% and GPU/HPC in 10% (mostly AI-infrastructure employers). Core requirements are unchanged: Kubernetes, IaC, cloud, scripting, incident response. |
| Platform engineering / internal developer platforms | Talked about more than titled: only 6/105 titles are Platform roles and Backstage is named in 0 postings, but platform/self-service/IDP vocabulary appears in 23% (MNC 30%). In India the work is usually advertised as DevOps or SRE. |
| GitOps (Argo CD / Flux) | Real at product companies and startups (36-41%), weaker in IT services (19%); Argo CD named in 21 postings. |
| OpenTelemetry and observability platforms | Emerging: OpenTelemetry 11%; Prometheus (35%) and Grafana (36%) remain the baseline; Datadog 11%, Splunk 10%, New Relic 2%. |
| DevSecOps scanners (SonarQube, Snyk, Trivy, Checkmarx) | Rarely named (SonarQube 3, Snyk 2, Trivy 1, Checkmarx 0 postings) even though 'security' appears in 78%. Security is expressed as IAM/RBAC (31%), secrets management (20%) and general best practice; dedicated DevSecOps titles are 8/105. |
| Multi-cloud | Mostly aspirational wording (15%); most postings anchor on one cloud (AWS 58%, Azure 41%, GCP 31%). |
| FinOps / cloud cost | Cost optimisation mentioned in 18% of postings, usually as one responsibility of senior roles; no dedicated FinOps roles in the sample. |
| Service mesh, chaos engineering, policy-as-code, eBPF | Specialist: Istio/Linkerd/Envoy 7%, chaos engineering 5%, OPA/Kyverno 5%, eBPF 0 postings. |
| 'DevOps is being replaced' | Not in Indian job titles: DevOps + Cloud DevOps titles = 45% of this sample, and PrepNPlaced counts DevOps as 9.0% of all Indian tech postings (third-largest role). |
| Certifications | Training-market emphasis exceeds employer demand: only 13/105 postings name a certification, mostly IT services, and almost always as preferred. |

## 13. Limitations

One-day snapshot (2026-11-11) of 105 hand-selected postings - indicative, not a statistically representative sample of the Indian market. Companies with public ATS APIs (mostly MNCs and well-funded startups) are over-represented; Naukri, the largest Indian job board, blocked automated access, so services-firm and smaller-company postings come from LinkedIn public pages (first results page per query). Group sizes are small (Indian product 14, startups 17), so group percentages carry wide uncertainty (roughly +/-20-25 points). Accenture was capped at 10 of 242 India matches and other companies at ~10 to limit single-employer bias; company-specific JD templates still influence results (e.g. Accenture's one-line 'must have skills'). Keyword regexes count mentions, not importance, and cannot read implied skills (Linux is likely under-counted) or distinguish 'use' from 'familiarity'; generic terms (security, monitoring, AI, CI/CD, networking, scalable) are inflated by boilerplate and are labelled. Required vs preferred split is heuristic (section headings); IBM search-API texts lack headings. Levels are derived from minimum years and may differ from employers' internal levels; 14 postings state no years. A few postings were first published earlier but were still live (e.g. Zeta DevSecOps Engineer II, created 2024-08-19). Several market figures come from press coverage or search-index extraction of PDFs that could not be machine-read here, and interview-process evidence beyond Amazon/Atlassian official pages is community or self-reported. Salary data was not collected.

## 14. Companies or sources not accessible

| Company / source | Reason |
|---|---|
| Flipkart | No public ATS API found; LinkedIn guest searches ('Flipkart Site Reliability Engineer', 'Flipkart DevOps'; the first attempt timed out) returned no Flipkart postings in the past 30 days. |
| Swiggy | Careers site (mynexthire-based) not machine-accessible; Greenhouse/Lever/Ashby slugs returned 404; LinkedIn searches returned no Swiggy DevOps/SRE postings. |
| Zomato / Eternal / Blinkit | No public ATS board found (Greenhouse/Lever/Ashby 404); LinkedIn search returned no matching postings. |
| Zerodha | No ATS API; LinkedIn search first rate-limited (HTTP 429), later retry returned no Zerodha postings. |
| Zoho | Zoho Recruit portal not probed; LinkedIn search returned no Zoho DevOps/SRE postings. |
| CRED | Lever board accessible (14 postings) but no DevOps/SRE/infra roles open at access time. |
| Meesho | Lever board accessible (50 postings) but only an 'Engineering Manager - Platform' role, no IC DevOps/SRE roles. |
| Groww | Greenhouse board accessible (9 postings) but none in the DevOps family. |
| Zepto | No Greenhouse/Lever/Ashby board found (404); LinkedIn search rate-limited, retry returned no Zepto postings. |
| BrowserStack | No Greenhouse/Lever/Ashby board found (404); LinkedIn search rate-limited, retry returned no BrowserStack postings. |
| Nykaa | No public ATS board found; LinkedIn search returned no matching postings. |
| Ola / Krutrim | No public ATS board found; LinkedIn search returned no matching postings. |
| Sprinklr | Workday board accessible but no India DevOps/SRE-titled postings matched at access time. |
| Uber India | Careers API (loadSearchJobsResults) returned 404 'Missing RPC handler'; LinkedIn search returned no Uber DevOps/SRE postings. |
| Adobe India | Workday API accessible, but no India postings with DevOps-family titles at access time. |
| Salesforce India | Workday API accessible; India matches were Salesforce-metadata 'DevOps' architect and Workday-ERP 'systems engineer' roles, excluded as not infrastructure DevOps. |
| Goldman Sachs | LinkedIn search found only generic 'Software Engineering' VP/Associate titles (not DevOps-family); higher.gs.com not probed. |
| Walmart Global Tech India | Workday search API returned HTTP 422; a Staff SRE posting was seen on LinkedIn but not sampled. |
| PhonePe (direct) | Greenhouse board (job-boards.greenhouse.io/phonepe) returned 404 at access time; PhonePe postings were taken from LinkedIn instead. |
| Microsoft (search) | Careers search API rate-limited (HTTP 429) after the first query; 3 Hyderabad postings were fetched later and included. |
| Naukri.com | Job API returned HTTP 406 (automated access blocked); not used for postings. |
| TCS iBegin, Infosys, Wipro, HCLTech, Tech Mahindra, Cognizant, Capgemini, LTIMindtree, Deloitte portals | Own portals not queried directly (no simple public API identified in the time available); these firms' India postings were taken from LinkedIn public job pages. LinkedIn initially rate-limited Wipro and Cognizant searches (HTTP 429); both were retrieved on retry. LTIMindtree appears on LinkedIn as 'LTM'. |
| TeamLease Digital Oct 2026 GCC report (CXOToday coverage) | Page failed TLS certificate verification; skipped per instruction. |
| foundit and NASSCOM PDFs | foundit PDF downloaded but text not machine-extractable (custom font encoding); NASSCOM press-release PDF returned HTTP 406 to the fetch tool and was not text-extractable; figures taken from secondary coverage and labelled. |

## 15. Sources

### 15.1 Job postings (105; all accessed 2026-11-11)

| # | Company | Group | Title | Family | Level | Years | Location | URL |
|---:|---|---|---|---|---|---|---|---|
| 1 | Amazon | MNC | System Development Engineer I, Amazon | Infrastructure | Junior | 1+ | Chennai, Tamil Nadu, IND | https://www.amazon.jobs/en/jobs/10576573/system-development-engineer-i-amazon |
| 2 | Amazon | MNC | Dev Ops Engineer, AFT Platform Engineering and Services | DevOps | Mid | 3+ | Hyderabad, Telangana, IND | https://www.amazon.jobs/en/jobs/10568687/dev-ops-engineer-aft-platform-engineering-and-services |
| 3 | Amazon | MNC | System Dev Engineer III, AFT Platform Engineering and Services | Infrastructure | Mid | 5+ | Hyderabad, Telangana, IND | https://www.amazon.jobs/en/jobs/10489541/system-dev-engineer-iii-aft-platform-engineering-and-services |
| 4 | Amazon | MNC | Systems Development Engineer II, FO Support | Infrastructure | Mid | 3+ | Hyderabad, Telangana, IND | https://www.amazon.jobs/en/jobs/10575903/systems-development-engineer-ii-fo-support |
| 5 | Atlassian | MNC | Senior Site Reliability Engineer | SRE | Senior | 10+ | Bengaluru - India - Bengaluru, 560071 India; Remote - Remote | https://careers-apac-atlassian.icims.com/jobs/25095/senior-site-reliability-engineer/job |
| 6 | Oracle | MNC | Principal Site Reliability Engineer | SRE | Staff+ | 5+ | BENGALURU, KARNATAKA, India ; HYDERABAD, TELANGANA, India | https://careers.oracle.com/en/sites/jobsearch/job/348439 |
| 7 | Oracle | MNC | Core Infrastructure Engineer 2 | Infrastructure | Mid | 3+ | BENGALURU, KARNATAKA, India | https://careers.oracle.com/en/sites/jobsearch/job/350201 |
| 8 | Oracle | MNC | Senior Cloud Operations Engineer | Cloud | Mid | 5+ | India | https://careers.oracle.com/en/sites/jobsearch/job/336121 |
| 9 | IBM | MNC | Infrastructure Specialist-Azure DevOps | Cloud DevOps | Unspecified | not stated | Bangalore, IN (IBM India search filter) | https://careers.ibm.com/careers/JobDetail?jobId=140811 |
| 10 | IBM | MNC | Infrastructure Specialist-AWS DevOps | Cloud DevOps | Unspecified | not stated | Multiple Cities (IBM India search filter) | https://careers.ibm.com/careers/JobDetail?jobId=140729 |
| 11 | IBM | MNC | Application Consultant-Site Reliability | SRE | Unspecified | not stated | Bangalore, IN (IBM India search filter) | https://careers.ibm.com/careers/JobDetail?jobId=134453 |
| 12 | Cisco | MNC | Site Reliability Engineer - Any Database Stack (ElastiCache/Redis) / AWS / Terraform / Ansible / Jenkins (4-7 Years) | SRE | Mid | 4-7 | Bangalore, India ; India | https://cisco.wd5.myworkdayjobs.com/Cisco_Careers/job/Bangalore-India/Site-Reliability-Engineer---Any-Database-Stack--ElastiCache-Redis----AWS---Terraform---Ansible---Jenkins--4-7-Years-_2028838 |
| 13 | Cisco | MNC | Site Reliability Engineer (SRE) – Cloud Platform & Kubernetes , Docker (4 to 8Years) | SRE | Mid | 4-8 | Bangalore, India ; India | https://cisco.wd5.myworkdayjobs.com/Cisco_Careers/job/Bangalore-India/Site-Reliability-Engineer--SRE----Cloud-Platform---Kubernetes---Docker--4-to-8Years-_2027872-1 |
| 14 | Cisco | MNC | Cloud Engineer | Cloud | Junior | 1-3 | Bangalore, India ; India | https://cisco.wd5.myworkdayjobs.com/Cisco_Careers/job/Bangalore-India/Cloud-Engineer_2025418-1 |
| 15 | Cisco | MNC | DevSecOps Engineer – AI & Cloud Security | DevSecOps | Senior | 7+ | Bangalore, India ; India | https://cisco.wd5.myworkdayjobs.com/Cisco_Careers/job/Bangalore-India/DevSecOps-Engineer---AI---Cloud-Security_2029201 |
| 16 | ServiceNow | MNC | Staff SRE Engineer - Voice Core Platform | SRE | Staff+ | not stated | Hyderabad, Telangana, India | https://jobs.smartrecruiters.com/ServiceNow/744000155007399-staff-sre-engineer-voice-core-platform |
| 17 | ServiceNow | MNC | Senior Software Engineer, DevOps - Moveworks (DevSecOps) | DevSecOps | Mid | 3-5 | Bangalore, Karnataka, India | https://jobs.smartrecruiters.com/ServiceNow/744000152399499-senior-software-engineer-devops-moveworks-devsecops- |
| 18 | Stripe | MNC | Staff Engineer, Core Infrastructure | Infrastructure | Staff+ | 12+ | Bengaluru, India / India Locations | https://stripe.com/jobs/search?gh_jid=8070949 |
| 19 | Cloudflare | MNC | Senior Systems Engineer | Infrastructure | Senior | 8+ | In-Office / Remote India | https://boards.greenhouse.io/cloudflare/jobs/8066589?gh_jid=8066589 |
| 20 | GitLab | MNC | Site Reliability Engineer, Cells Infrastructure | SRE | Unspecified | not stated | Bangalore, India / India | https://job-boards.greenhouse.io/gitlab/jobs/8867756002 |
| 21 | GitLab | MNC | Senior Release Engineer | DevOps | Senior | 7+ | Bangalore, India | https://job-boards.greenhouse.io/gitlab/jobs/8730125002 |
| 22 | JPMorgan Chase | MNC | Site Reliability Engineer III - AWS, Terraform, Python - automation, Kubernetes | SRE | Mid | 3+ | Bengaluru, Karnataka, India | https://jpmc.fa.oraclecloud.com/hcmUI/CandidateExperience/en/sites/CX_1001/job/210796193 |
| 23 | JPMorgan Chase | MNC | Software Engineer II - SRE | SRE | Mid | 3+ | Mumbai, Maharashtra, India | https://jpmc.fa.oraclecloud.com/hcmUI/CandidateExperience/en/sites/CX_1001/job/210801167 |
| 24 | Okta | MNC | Senior Site Reliability Engineer (K8s, Terraform, Python) | SRE | Mid | 5+ | Bengaluru, India / Bengaluru | https://www.okta.com/company/careers/opportunity/8255904?gh_jid=8255904 |
| 25 | NVIDIA | MNC | Senior DevOps Engineer | DevOps | Senior | 8+ | India, Bengaluru ; India | https://nvidia.wd5.myworkdayjobs.com/NVIDIAExternalCareerSite/job/India-Bengaluru/Senior-DevOps-Engineer_JR2026776 |
| 26 | Zscaler | MNC | Staff Site Reliability Engineer (Linux/Network troubleshooting/Scripting) | SRE | Staff+ | 5+ | Bangalore, IND / Office - Bangalore, India | https://job-boards.greenhouse.io/zscaler/jobs/5177389007 |
| 27 | Mastercard | MNC | Lead Platform Engineer | Platform | Mid | 5-8 | Pune, India ; India | https://mastercard.wd1.myworkdayjobs.com/CorporateCareers/job/Pune-India/Lead-Platform-Engineer_R-289809 |
| 28 | Target | MNC | Sr Engineer - Managed Kubernetes | Platform | Mid | 5+ | Bangalore,India ; India | https://target.wd5.myworkdayjobs.com/targetcareers/job/BangaloreIndia/Sr-Engineer---Managed-Kubernetes_R0000453849 |
| 29 | SolarWinds | MNC | Site Reliability Engineer | SRE | Junior | 2+ | Bangalore, India / Bangalore Office | https://jobs.solarwinds.com/job-detail/?gh_jid=4733953005&gh_jid=4733953005 |
| 30 | Sumo Logic | MNC | Senior Site Reliability Engineer - I | SRE | Mid | 3+ | Noida, Uttar Pradesh, India / India | https://job-boards.greenhouse.io/sumologic/jobs/8288761 |
| 31 | Smartsheet | MNC | Sr. DevSecOps  Engineer  (Hybrid in Bangalore) | DevSecOps | Senior | 8+ | Bangalore, INDIA / India | https://job-boards.greenhouse.io/smartsheet/jobs/8245662 |
| 32 | HighRadius | MNC | Senior DevOps Engineer | DevOps | Mid | 5-8 | Hyderabad, Telangana, India / Hyderabad | https://www.highradius.com/about/careers-list/?gh_jid=7707598003 |
| 33 | MongoDB | MNC | Cloud Operations Engineer | Cloud | Senior | 8+ | Bengaluru / Bengaluru | https://www.mongodb.com/careers/job/?gh_jid=8184637 |
| 34 | LogicMonitor | MNC | DevOps Engineer | DevOps | Mid | 3-5 | Pune, India / Pune, India | https://www.logicmonitor.com/career/?gh_jid=8063912 |
| 35 | Google | MNC | Cloud Engineer, Data and AI | Cloud | Mid | 5+ | Gurgaon, Haryana, India; Hyderabad, Telangana, India | https://www.google.com/about/careers/applications/jobs/results/108715629858431686 |
| 36 | Accenture | IT services | DevOps Engineer | DevOps | Mid | 3+ | Bengaluru ; India | https://accenture.wd103.myworkdayjobs.com/AccentureCareers/job/Bengaluru/DevOps-Engineer_ATCI-5447017-S1998490-1 |
| 37 | Accenture | IT services | DevOps Engineer | DevOps | Mid | 3+ | Bengaluru ; India | https://accenture.wd103.myworkdayjobs.com/AccentureCareers/job/Bengaluru/DevOps-Engineer_ATCI-5524559-S2014000-1 |
| 38 | Accenture | IT services | DevOps Engineer | DevOps | Junior | 2+ | Chennai ; India | https://accenture.wd103.myworkdayjobs.com/AccentureCareers/job/Chennai/DevOps-Engineer_ATCI-5547115-S2020355-1 |
| 39 | Accenture | IT services | DevOps Engineer | DevOps | Mid | 3+ | Chennai ; India | https://accenture.wd103.myworkdayjobs.com/AccentureCareers/job/Chennai/DevOps-Engineer_ATCI-5548029-S2055951-1 |
| 40 | Accenture | IT services | DevOps Engineer | DevOps | Mid | 5+ | Chennai ; India | https://accenture.wd103.myworkdayjobs.com/AccentureCareers/job/Chennai/DevOps-Engineer_ATCI-5721317-S2065986-1 |
| 41 | Accenture | IT services | DevOps Engineer | DevOps | Mid | 5+ | Hyderabad ; Bengaluru ; Mumbai ; Chennai ; Pune ; India | https://accenture.wd103.myworkdayjobs.com/AccentureCareers/job/Hyderabad/DevOps-Engineer_ATCI-4994030-S1878661-1 |
| 42 | Accenture | IT services | DevOps Architect | DevOps | Staff+ | 7.5+ | Bengaluru ; India | https://accenture.wd103.myworkdayjobs.com/AccentureCareers/job/Bengaluru/DevOps-Architect_ATCI-5638608-S2033998-1 |
| 43 | Accenture | IT services | Cloud Platform Engineer | Cloud | Mid | 5+ | Bengaluru ; India | https://accenture.wd103.myworkdayjobs.com/AccentureCareers/job/Bengaluru/Cloud-Platform-Engineer_ATCI-5769702-S2068899-1 |
| 44 | Accenture | IT services | Infrastructure Engineer | Infrastructure | Junior | 2+ | Jaipur ; India | https://accenture.wd103.myworkdayjobs.com/AccentureCareers/job/Jaipur/Infrastructure-Engineer_ATCI-5707313-S2063665-1 |
| 45 | Accenture | IT services | Site Reliability Engineer Specialist | SRE | Mid | 5-8 | Kochi ; India | https://accenture.wd103.myworkdayjobs.com/AccentureCareers/job/Kochi/Site-Reliability-Engineer-Specialist_R00267066 |
| 46 | Thoughtworks | IT services | Lead Infrastructure Engineer: GCP | Infrastructure | Senior | 8+ | Bangalore, India; Gurgaon, India; Hyderabad, India / Gurgaon | https://www.thoughtworks.com/careers/jobs/8349047?gh_jid=8349047 |
| 47 | Freshworks | Indian product | Lead Software Engineer - Site Reliability | SRE | Senior | 7-12 | Hyderabad, TS, India | https://jobs.smartrecruiters.com/Freshworks/744000151772990-lead-software-engineer-site-reliability |
| 48 | Zeta | Indian product | Lead Site Reliability Engineer | SRE | Mid | 6-10 | Hyderabad/Bangalore Hyderabad/Bangalore IN | https://jobs.lever.co/zeta/803792f5-0e9c-45bc-82ce-c0a552ce0cf8 |
| 49 | Zeta | Indian product | DevSecOps Engineer II | DevSecOps | Mid | 3-6 | Hyderabad Hyderabad IN | https://jobs.lever.co/zeta/a83bd184-4c9b-42b8-a6d4-7be310774a6a |
| 50 | InMobi | Indian product | SDE III - Devops | DevOps | Senior | 7-11 | Bangalore / Bangalore | https://job-boards.greenhouse.io/inmobi/jobs/7393433 |
| 51 | Paytm | Indian product | Lead/Senior Lead - Data Devops | DevOps | Mid | 6+ | Noida, Uttar Pradesh Noida, Uttar Pradesh IN | https://jobs.lever.co/paytm/4a5c3f39-94d6-4581-9b73-65a2895cb03d |
| 52 | Sarvam AI | Startup | DevOps Engineer | DevOps | Unspecified | not stated | Bengaluru; India; Bengaluru | https://jobs.ashbyhq.com/sarvam/d2d593e6-be5a-4431-b1fa-86f18d1c7edf |
| 53 | Sarvam AI | Startup | Infrastructure SRE - HPC | SRE | Unspecified | not stated | Bengaluru; Chennai; India; Bengaluru | https://jobs.ashbyhq.com/sarvam/e1dd678f-6e25-48b4-82d8-a1a7d10a78d6 |
| 54 | Sarvam AI | Startup | Platform Engineer - AI Infrastructure | Platform | Unspecified | not stated | Bengaluru; Chennai; India; Bengaluru | https://jobs.ashbyhq.com/sarvam/fcb15601-6440-41f7-aa79-b9992057a4b2 |
| 55 | Sarvam AI | Startup | SDE3, Infrastructure Security Engineer (DevSecOps) | DevSecOps | Unspecified | not stated | Bengaluru; India; Bengaluru | https://jobs.ashbyhq.com/sarvam/1dd07b8b-0c0b-422a-8ff4-c99bdc5add68 |
| 56 | Hevo Data | Startup | Staff Platform Engineer | Platform | Staff+ | not stated | Bangalore, India Bangalore, India IN | https://jobs.lever.co/hevodata/272ae17d-2b06-4b62-b596-e3687b0f744d |
| 57 | Atlan | Startup | Staff Software Engineer - Infrastructure | Infrastructure | Staff+ | not stated | India; India | https://jobs.ashbyhq.com/atlan/20fe5046-b287-40f6-990f-842ad75526e5 |
| 58 | Observe.AI | Startup | Staff Infrastructure Security Engineer | DevSecOps | Staff+ | 9+ | Bengaluru / Bengaluru | https://www.observe.ai/position?gh_jid=5153312008 |
| 59 | TCS | IT services | AWS Devops Engineer | Cloud DevOps | Mid | 4-8 | Bengaluru, Karnataka, India | https://www.linkedin.com/jobs/view/4480362867 |
| 60 | TCS | IT services | Azure DevOps Engineer | Cloud DevOps | Mid | 6-10 | Bengaluru, Karnataka, India | https://www.linkedin.com/jobs/view/4482858674 |
| 61 | TCS | IT services | GCP DevOps Engineer + Harness | Cloud DevOps | Senior | 8-12 | Bengaluru, Karnataka, India | https://www.linkedin.com/jobs/view/4480341969 |
| 62 | Infosys | IT services | Devops Engineer | DevOps | Mid | 3-5 | Bengaluru East, Karnataka, India | https://www.linkedin.com/jobs/view/4474272697 |
| 63 | Infosys | IT services | Azure DevOps Engineer | Cloud DevOps | Unspecified | not stated | Bengaluru East, Karnataka, India | https://www.linkedin.com/jobs/view/4467138227 |
| 64 | Infosys | IT services | Azure DevOps Engineer - Kubernetes | Cloud DevOps | Unspecified | not stated | Hyderabad, Telangana, India | https://www.linkedin.com/jobs/view/4468782059 |
| 65 | Wipro | IT services | Devops - Terraform | DevOps | Mid | 5-8 | Pune Division, Maharashtra, India | https://www.linkedin.com/jobs/view/4489443613 |
| 66 | Wipro | IT services | DEVOPS ENGINEER L3 | DevOps | Mid | 6-9 | Bengaluru, Karnataka, India | https://www.linkedin.com/jobs/view/4484943677 |
| 67 | HCLTech | IT services | DevOps Engineer | DevOps | Mid | 5-10 | Bengaluru, Karnataka, India | https://www.linkedin.com/jobs/view/4482588822 |
| 68 | HCLTech | IT services | DevOps Engineer | DevOps | Senior | 9+ | Bengaluru, Karnataka, India | https://www.linkedin.com/jobs/view/4484386096 |
| 69 | Tech Mahindra | IT services | Sr.OpenShift Admin | Platform | Senior | not stated | Navi Mumbai, Maharashtra, India | https://www.linkedin.com/jobs/view/4486224688 |
| 70 | Capgemini | IT services | DevOps Engineer | DevOps | Mid | 5+ | Greater Bengaluru Area | https://www.linkedin.com/jobs/view/4484324180 |
| 71 | Capgemini Engineering | IT services | SRE | SRE | Senior | 8+ | Pune Division, Maharashtra, India | https://www.linkedin.com/jobs/view/4487520017 |
| 72 | Deloitte (USI) | IT services | DevOps Engineer | DevOps | Mid | 3+ | Bengaluru, Karnataka, India | https://www.linkedin.com/jobs/view/4476630690 |
| 73 | Deloitte (USI) | IT services | Applied AI SRE Engineer II | SRE | Mid | 5+ | Gurugram, Haryana, India | https://www.linkedin.com/jobs/view/4484533798 |
| 74 | UST | IT services | Lead I - DevOps Engineering | DevOps | Senior | not stated | Trivandrum, Kerala, India | https://www.linkedin.com/jobs/view/4472179917 |
| 75 | Luxoft India (DXC) | IT services | Senior DevOps Engineer - Immediate Joiner | DevOps | Mid | 5+ | Noida, Uttar Pradesh, India | https://www.linkedin.com/jobs/view/4484964494 |
| 76 | PhonePe | Indian product | Site Reliability Engineer - On-Prem (1 to 4 Years) | SRE | Junior | 1-4 | Bengaluru, Karnataka, India | https://www.linkedin.com/jobs/view/4478971891 |
| 77 | PhonePe | Indian product | Site Reliability Engineer - AWS (4 to 8 Years) | SRE | Mid | 4-8 | Bengaluru, Karnataka, India | https://www.linkedin.com/jobs/view/4461866992 |
| 78 | PhonePe | Indian product | Site Reliability Engineer - On-Prem (4 to 8 Years) | SRE | Mid | 4-8 | Bengaluru, Karnataka, India | https://www.linkedin.com/jobs/view/4461157534 |
| 79 | Razorpay | Indian product | Principal Engineer, Release Engineering | DevOps | Staff+ | not stated | Bengaluru, Karnataka, India | https://www.linkedin.com/jobs/view/4486995048 |
| 80 | Juspay | Indian product | Site Reliability Engineer | SRE | Unspecified | not stated | Mumbai, Maharashtra, India | https://www.linkedin.com/jobs/view/4483872921 |
| 81 | Netomi | Startup | Devops Engineer - I | DevOps | Junior | 2+ | Gurugram, Haryana, India | https://www.linkedin.com/jobs/view/4476029281 |
| 82 | Platform9 | Startup | DevOps Engineer- 1 | DevOps | Mid | 3-6 | Pune City, Maharashtra, India | https://www.linkedin.com/jobs/view/4485052397 |
| 83 | Leena AI | Startup | Senior DevOps Engineer | DevOps | Mid | 4-6 | Gurugram, Haryana, India | https://www.linkedin.com/jobs/view/4482582927 |
| 84 | Aftershoot | Startup | Cloud Platform Engineer (SDE 1) | Cloud | Junior | 1+ | Delhi, Delhi, India | https://www.linkedin.com/jobs/view/4488431088 |
| 85 | JIFFY.ai | Startup | Site Reliability Engineer_CloudOps | SRE | Junior | 2-3 | Trivandrum, Kerala, India | https://www.linkedin.com/jobs/view/4487485762 |
| 86 | Amura Health | Startup | DevOps Engineer | DevOps | Mid | 3-4 | Chennai, Tamil Nadu, India | https://www.linkedin.com/jobs/view/4486253230 |
| 87 | Delta6Labs | Startup | DevSecOps Engineer | DevSecOps | Mid | 3+ | Noida, Uttar Pradesh, India | https://www.linkedin.com/jobs/view/4489457371 |
| 88 | Tazapay | Startup | Senior DevOps Engineer | DevOps | Senior | not stated | Bengaluru, Karnataka, India | https://www.linkedin.com/jobs/view/4481308950 |
| 89 | Citi | MNC | Senior DevOps Engineer - Assistant Vice President | DevOps | Senior | 8+ | Pune Division, Maharashtra, India | https://www.linkedin.com/jobs/view/4487320473 |
| 90 | Societe Generale GSC | MNC | Specialist Software Engineer - Public Cloud DevOps | Cloud DevOps | Unspecified | not stated | Chennai, Tamil Nadu, India | https://www.linkedin.com/jobs/view/4479557429 |
| 91 | Hilti Technology Solutions India | MNC | DevSecOps Engineer | DevSecOps | Unspecified | not stated | Pune Division, Maharashtra, India | https://www.linkedin.com/jobs/view/4478281531 |
| 92 | Postman | Indian product | Staff Engineer – Observability Platform | Platform | Staff+ | 10+ | Bengaluru East, Karnataka, India | https://www.linkedin.com/jobs/view/4473276852 |
| 93 | slice | Indian product | Senior Staff Engineer (Infrastructure) | Infrastructure | Staff+ | 9+ | Bengaluru, Karnataka, India | https://www.linkedin.com/jobs/view/4487734872 |
| 94 | JioStar | Indian product | Senior Staff Software Development Engineer - DevOps | DevOps | Staff+ | 9+ | Bengaluru, Karnataka, India | https://www.linkedin.com/jobs/view/4471743204 |
| 95 | JioSaavn | Indian product | DevOps Engineer | DevOps | Unspecified | not stated | Navi Mumbai, Maharashtra, India | https://www.linkedin.com/jobs/view/4485318676 |
| 96 | Setu | Startup | Lead - Site Reliability Engineer | SRE | Mid | 6-10 | Bengaluru, Karnataka, India | https://www.linkedin.com/jobs/view/4481417661 |
| 97 | Spyne | Startup | DevOps / SRE Lead | DevOps | Mid | 6+ | Gurugram, Haryana, India | https://www.linkedin.com/jobs/view/4485415787 |
| 98 | Helpshift | MNC | DevOps SE I | DevOps | Junior | 2-4 | Pune District, Maharashtra, India | https://www.linkedin.com/jobs/view/4484440449 |
| 99 | Cognizant | IT services | Azure Devops ,GitHub Actions, Docker, Kubernetes, Powershell/Scripting | Cloud DevOps | Mid | 3+ | Bangalore Urban, Karnataka, India | https://www.linkedin.com/jobs/view/4483662836 |
| 100 | LTIMindtree (LinkedIn name 'LTM') | IT services | Devops Engineer- AI Platforms | DevOps | Senior | 10-15 | Mumbai Metropolitan Region | https://www.linkedin.com/jobs/view/4487238298 |
| 101 | LTIMindtree (LinkedIn name 'LTM') | IT services | Azure Devops | Cloud DevOps | Mid | 3-5 | Coimbatore, Tamil Nadu, India | https://www.linkedin.com/jobs/view/4487679625 |
| 102 | eBay | MNC | MTS 1, Site Reliability Engineer | SRE | Mid | 6+ | Bengaluru, Karnataka, India | https://www.linkedin.com/jobs/view/4463966496 |
| 103 | Microsoft | MNC | Site Reliability Engineer 2 | SRE | Mid | 4+ | India, Telangana, Hyderabad | https://apply.careers.microsoft.com/careers/job/1970393556926840 |
| 104 | Microsoft | MNC | Software Engineer II (DevOps) | DevOps | Mid | 4+ | India, Telangana, Hyderabad | https://apply.careers.microsoft.com/careers/job/1970393557026234 |
| 105 | Microsoft | MNC | Cloud Network Engineer II | Cloud | Junior | 1+ | India, Telangana, Hyderabad; India, Karnataka, Bangalore; In | https://apply.careers.microsoft.com/careers/job/1970393557044303 |

### 15.2 Market reports and interview sources (accessed 2026-11-11)

- Naukri JobSpeak - September 2026 data (Naukri.com (Info Edge India), 2026-10-06): https://www.naukri.com/blog/naukri-jobspeak-october-2026-white-collar-hiring-ai-ml-growth/
- Naukri JobSpeak - August 2026 data (Naukri.com (Info Edge India), 2026-09-07): https://www.naukri.com/blog/naukri-jobspeak-white-collar-hiring-grows-14-in-aug-fresher-hiring-ai-roles-lead/
- Naukri World AI Day / 'AI at Work' report 2026 (press coverage) (Naukri.com (Info Edge India); reported by PTI via Telangana Today, 2026-07-17): https://telanganatoday.com/ai-skills-feature-in-15-4-per-cent-of-tech-job-descriptions-naukri-report
- Tech hiring tracker (PrepNPlaced) - reported by Careers360 (PrepNPlaced; Careers360 News, 2026-10-27): https://news.careers360.com/tech-hiring-india-2026-entry-senior-level-jobs-data-engineering-share-doubles-freshers-experienced-linkedin-naukri-job-posting/amp
- foundit Insights Tracker - June 2026 edition (PDF) (foundit (formerly Monster APAC & ME), 2026-07): https://www.foundit.in/career-advice/wp-content/uploads/2026/07/foundit-Insights-Tracker-June26-Trends-2.pdf
- foundit IT hiring trends report (press coverage, not opened) (foundit; reported by YourStory, 2026-05): https://www.yourstory.com/2026/05/ai-cloud-and-cybersecurity-driving-it-jobs-demand-says-foundit-report
- NASSCOM Strategic Review 2026 (press coverage) (NASSCOM; reported by Business Today, 2026-02-24): https://www.businesstoday.in/amp/latest/corporate/story/it-industry-likely-to-hire-135000-employees-in-fy26-projects-nasscom-517760-2026-02-24
- TeamLease Digital - Digital Skills & Salary Primer FY2025-26 (press coverage) (TeamLease Digital; reported by Storyboard18, 2025-08-28): https://www.storyboard18.com/amp/how-it-works/indias-ai-talent-gap-to-widen-53-by-2026-cloud-computing-faces-up-to-60-demand-supply-mismatch-79776.htm
- LinkedIn Jobs on the Rise 2026 - India, Hyderabad list (press coverage) (LinkedIn; reported by Deccan Chronicle, 2026-01-21): https://www.deccanchronicle.com/jobs-and-education/ai-engineer-is-fastest-growing-job-role-in-hyderabad-linkedin-2026-report-1931848
- Amazon (AWS India) - behavioural loop on Leadership Principles [Official]: https://amazon.jobs/en-gb/landing_pages/in-person-interview
- Atlassian (Bengaluru) - engineering interview stages [Official]: https://www.atlassian.com/company/careers/resources/interviewing/engineering
- What product-company/MNC SRE postings say will be assessed [Official]: https://www.linkedin.com/jobs/view/4461866992
- TCS DevOps - tool-centric technical rounds, sometimes with a client round [Self-reported]: https://www.glassdoor.co.in/Interview/TCS-Interview-E3211746-RVW97518631.htm
- TCS DevOps interview questions (aggregated) [Self-reported]: https://ambitionbox.com/interviews/tcs-interview-questions/devops
- Capgemini DevOps - Kubernetes depth and CI/CD design [Self-reported]: https://www.jointaro.com/interviews/companies/capgemini/experiences/devops-engineer-india-september-5-2025-accepted-offer-positive-fc18b190
- Razorpay Senior DevOps - multi-round coding + technical loop [Self-reported]: https://www.jointaro.com/interviews/companies/razorpay/experiences/senior-devops-engineer-india-october-23-2025-accepted-offer-neutral-e87a2a07
- Campus/fresher DevOps hiring (HashedIn by Deloitte DevOps Engineer-1) [Community]: https://www.geeksforgeeks.org/?p=1042420
- Campus DevOps hiring (Increff) - CS fundamentals over DSA [Community]: https://www.geeksforgeeks.org/?p=869840
- Small product/services firm (rtCamp) - take-home then technical round [Community]: https://www.geeksforgeeks.org/?p=1041634
- Scenario questions seen in India DevOps interviews [Self-reported]: https://www.glassdoor.co.in/Interview/Genpact-Interview-E42613-RVW95556152.htm
- NASSCOM Strategic Review 2026 press release PDF (not machine-readable here): https://nasscom.in/sites/default/files/media_pdf/Nasscom%20SR%20Press%20release.pdf

### 15.3 Job-board APIs and portals used (accessed 2026-11-11)

- https://boards-api.greenhouse.io/v1/boards/<board>/jobs?content=true
- https://api.lever.co/v0/postings/<company>?mode=json
- https://api.ashbyhq.com/posting-api/job-board/<company>
- https://<tenant>.wdN.myworkdayjobs.com/wday/cxs/<tenant>/<site>/jobs (Workday CXS)
- https://eeho.fa.us2.oraclecloud.com/hcmRestApi/resources/latest/recruitingCEJobRequisitions (Oracle)
- https://jpmc.fa.oraclecloud.com/hcmRestApi/resources/latest/recruitingCEJobRequisitions (JPMorgan Chase)
- https://api.smartrecruiters.com/v1/companies/<company>/postings
- https://www.amazon.jobs/en/search.json
- https://www.atlassian.com/endpoint/careers/listings
- https://www-api.ibm.com/search/api/v2 (IBM careers search)
- https://apply.careers.microsoft.com/api/pcsx/search and /position_details
- https://www.google.com/about/careers/applications/jobs/results
- https://www.linkedin.com/jobs-guest/jobs/api/seeMoreJobPostings/search and /jobs-guest/jobs/api/jobPosting/<id> (public guest pages)

