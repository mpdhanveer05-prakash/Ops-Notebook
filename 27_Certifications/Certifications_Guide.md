# Certifications Guide: DevOps, SRE, Platform, Cloud, DevSecOps, Infrastructure and Cloud DevOps

**Verified:** 2026-11-11, against official vendor pages
**Machine-readable catalogue:** `00_Master_Research/_build/certifications.json` (93 entries, 25 cost-saving programmes, 7 career sequences)

---

## 1. Overview

This guide lists the certifications that matter for infrastructure-side engineering careers. For each one it gives the current exam code, status, cost, validity and format, plus free official preparation material. Every entry was checked against the vendor's own page on 2026-11-11.

How to read it:

- **Status**: Active, New (launched 2025-2026), Renamed, Retiring (end date announced) or Retired.
- **Verification**: *Full* means the core facts were confirmed on an official page. *Partial* means one item, usually the price, is not published in a readable form; the field is left blank instead of guessed. *Unverifiable* means the official page could not be read.
- **Hiring value** (High, Medium or Low) is an editorial judgement, explained per certification in the JSON. It is not vendor data.
- **Stages**: 1 = Foundations (0-6 months), 2 = Core (first job, 0-2 years), 3 = Specialisation (2-4 years), 4 = Advanced/Senior (4+ years).
- **Prices** are exam fees in USD before tax. AWS is the only vendor that officially publishes INR prices, and those apply only to vouchers bought on the Pearson Mindhub store.

Counts: 54 fully verified, 37 partially verified, 2 unverifiable (GitLab). Grafana and Elastic certifications were left out because no official page could be verified.

---

## 2. Do certifications matter? An honest answer

**Short version:** a certification gets your CV past a filter. It does not get you the job. Skills, projects and interview performance do that.

### India: IT services companies vs product companies

- **IT services and consulting firms, and vendor partners.** Certifications carry real weight here. They are used as CV keyword filters, as evidence in client bids, and to meet partner-programme headcount targets. Microsoft's own retirement policy notes that partners keep earning credit for certified staff. Many of these firms also sponsor or reimburse exams. For freshers and people switching careers, one associate-level cloud certification plus a Linux certification (RHCSA) noticeably improves shortlisting.
- **Product companies, startups and global capability centres.** Here certifications are mostly a tie-breaker. Interviews test troubleshooting, Linux, networking, Kubernetes, infrastructure as code and system design. A GitHub repository with working Terraform, CI/CD pipelines, Kubernetes manifests and an observability stack usually counts for more than a third certification.
- **Hands-on exams carry more credibility than multiple-choice ones.** Performance-based exams (CKA, CKS, CKAD, LFCS, RHCSA/RHCE, CNPE, CKNE, Terraform Advanced) are respected because they are hard to pass without real skill. Multiple-choice associate certifications (KCNA, CGOA, CBA, the cloud "practitioner" exams) mostly signal that you are learning.

### International

- In the US, UK and EU, hiring is more skills-led, but AWS, Azure and Kubernetes certifications still help with recruiter screening and contract roles.
- CompTIA Security+ is widely used as a baseline requirement in US public-sector security roles. LPIC-1 is better known in Europe and Latin America than in India.
- Senior security roles everywhere value CISSP and CCSP, and both require years of experience.

### Rules of thumb

1. **Go deep on one cloud.** You do not need AWS, Azure and GCP. Pick the one your target employers use.
2. **Order:** Linux, then one cloud associate, then Terraform, then CKA, then a professional or specialty exam once you have real experience.
3. **Plan for renewal.** Validity varies by vendor:
   - AWS: 3 years
   - Microsoft role-based: 1 year (renewal is free)
   - Linux Foundation / CNCF: 2 years
   - HashiCorp: 2 years
   - Google Professional: 2 years
   - Red Hat, Cisco and CompTIA: 3 years
4. **Do not stockpile multiple-choice certifications.** For example, Golden Kubestronaut requires 17 exams (a USD 4,595 bundle) and adds little hiring value beyond Kubestronaut plus real projects.

---

## 3. What changed in 2025-2026: the short list

| Change | Date | What to do |
|---|---|---|
| AWS SysOps Administrator renamed **CloudOps Engineer - Associate (SOA-C03)** | SOA-C03 from 2025-09-30 | Study SOA-C03 |
| AWS Security - Specialty moved to **SCS-C03** | 2025-12-02 | Use SCS-C03 material |
| AWS Solutions Architect - Professional moves to **SAP-C03** | SAP-C02 ends 2026-11-16; SAP-C03 from 2026-11-17 | Prepare for SAP-C03 |
| AWS Developer - Associate moves to **DVA-C03** | DVA-C02 ends 2026-11-30; DVA-C03 from 2026-12-01 | Prepare for DVA-C03 |
| AWS Advanced Networking - Specialty **retiring** | Last exam 2026-12-31 | Take it only if already prepared |
| Microsoft **AZ-204 retired**; AI-200 takes its place | 2026-07-31 | Take AI-200 (Azure AI Cloud Developer Associate) |
| Microsoft **AZ-500 retired**; replaced by SC-500 | 2026-08-31 | Take SC-500 (Cloud and AI Security Engineer Associate) |
| Microsoft **AZ-800 and AZ-801 retired**; replaced by AZ-802 | 2026-09-30 | Take AZ-802 (Windows Server Administrator Associate) |
| GitHub certifications now run through Microsoft Learn and Pearson VUE; Foundations no longer needs renewal | 2026 | Others are valid 2 years and are moving to Microsoft's renewal process |
| Cisco **DevNet Associate becomes CCNA Automation** (200-901 CCNAAUTO) | 2026-02-03 | Same exam number |
| HashiCorp **Terraform Associate 003 replaced by 004** | 004 from 2026-01-08 | Study 004 (Terraform 1.12) |
| HashiCorp lab-based "Professional" exams renamed **"Advanced"**; new multiple-choice **Terraform Infrastructure Engineer Professional** | Fall 2026 | |
| HashiCorp **Consul Associate retired**, no replacement | 2026-07-15 | |
| Red Hat certification titles restructured (EX280, EX188 and EX294 renamed) | 2026-05-11 | Exam content unchanged |
| CNCF: **CNPE** launched; **CKNE** launched in 2026 and becomes a Kubestronaut requirement | CKNE required from 2027-02-15 | |
| ISC2 free "One Million Certified in Cybersecurity" programme **closed** to new enrolments | 2026-05-20 | Existing codes valid to 2026-12-31; CC now USD 199 |
| CompTIA **Security+ V8 (SY0-801)** | ~2026-11-17 | SY0-701 English retires 2027-06-11 |
| LPI Linux Essentials **v2.0 (010-200)** | 2026 | 010-160 available until April 2027 |

---

## 4. Per-vendor tables

### 4.1 AWS

Validity is 3 years for all exams. Prices: Foundational USD 100 (INR 8,553), Associate USD 150 (INR 12,829.50), Professional/Specialty USD 300 (INR 25,659).

| Certification | Code | Level | USD (INR) | Format | Status | Hiring value |
|---|---|---|---|---|---|---|
| Cloud Practitioner | CLF-C02 | Foundational | 100 (8,553) | 65 Q, 90 min, multiple choice/response | Active | Low |
| AI Practitioner | AIF-C01 | Foundational | 100 (8,553) | 65 Q, 90 min | Active | Low |
| Solutions Architect - Associate | SAA-C03 | Associate | 150 (12,829.50) | 65 Q, 130 min | Active | **High** |
| Developer - Associate | DVA-C02, then DVA-C03 from 2026-12-01 | Associate | 150 (12,829.50) | 65 Q, 130 min | Active (version change) | Medium |
| CloudOps Engineer - Associate (formerly SysOps Administrator) | SOA-C03 | Associate | 150 (12,829.50) | 65 Q, 130 min, no labs | **Renamed** | **High** |
| DevOps Engineer - Professional | DOP-C02 | Professional | 300 (25,659) | 75 Q, 180 min | Active | **High** |
| Solutions Architect - Professional | SAP-C02, then SAP-C03 from 2026-11-17 | Professional | 300 (25,659) | 75 Q, 180 min | Active (version change) | **High** |
| Security - Specialty | SCS-C03 | Specialty | 300 (25,659) | 65 Q, 170 min, incl. ordering/matching | Active | **High** |
| Advanced Networking - Specialty | ANS-C01 | Specialty | 300 (25,659) | 65 Q, 170 min | **Retiring 2026-12-31** | Medium |
| Generative AI Developer - Professional | AIP-C01 | Professional | 300 (25,659) | 75 Q, 180 min | **New** | Low |

**Free prep:** Each exam has an AWS Skill Builder Exam Prep Plan at `skillbuilder.aws/category/exam-prep/...` and an official exam guide on docs.aws.amazon.com (both linked in the JSON). AWS Educate and the AWS Skill Builder free tier (900+ courses) are also free.

**Renewal options:**
- Retake the latest exam, or pass a higher-level exam: adds 3 years.
- **New:** "Maintain on AWS Skill Builder" adds 1 year. It requires a paid Skill Builder subscription and opens within 90 days of expiry. It applies to Associate, Professional and Specialty certifications, except Generative AI Developer - Professional.
- Cloud Practitioner can be renewed through the free Cloud Quest recertification course.

### 4.2 Microsoft (Azure)

Exam prices are set per country at registration and are not shown on the static exam pages, so the USD and INR columns are left blank in the JSON. Commonly reported figures are USD 99 for Fundamentals and USD 165 for Associate/Expert exams; Microsoft Q&A community posts mention about INR 3,691 for AZ-900 and INR 4,865 for AZ-104. None of these could be verified. **Microsoft student (academic) pricing is not available in India or China.**

| Certification | Code | Level | Duration | Validity | Status | Hiring value |
|---|---|---|---|---|---|---|
| Azure Fundamentals | AZ-900 | Fundamentals | 45 min | Does not expire | Active | Low |
| Azure Administrator Associate | AZ-104 | Associate | 100 min | 1 yr, free renewal | Active | **High** |
| Azure AI Cloud Developer Associate | **AI-200** | Associate | 120 min | 1 yr, free renewal | **New** (AZ-204's successor) | Medium |
| Azure Solutions Architect Expert (requires AZ-104) | AZ-305 | Expert | not shown | 1 yr, free renewal | Active (updated 2026-04-17) | **High** |
| DevOps Engineer Expert (requires AZ-104 or the retired Azure Developer cert) | AZ-400 | Expert | not shown | 1 yr, free renewal | Active (updated 2026-07-27) | **High** |
| Cloud and AI Security Engineer Associate | **SC-500** | Associate | 120 min | annual (per Microsoft policy) | **New** (replaces AZ-500) | Medium |
| Azure Network Engineer Associate | AZ-700 | Associate | 100 min | 1 yr, free renewal | Active | Medium |
| Windows Server Administrator Associate | **AZ-802** | Associate | 120 min, English only | 1 yr, free renewal | **New** (replaces AZ-800 + AZ-801) | Medium |
| Security, Compliance and Identity Fundamentals | SC-900 | Fundamentals | 45 min | Does not expire | Active | Low |
| Azure Developer Associate | AZ-204 | - | - | - | **Retired 2026-07-31** | - |
| Azure Security Engineer Associate | AZ-500 | - | - | - | **Retired 2026-08-31** | - |
| Windows Server Hybrid Administrator | AZ-800 / AZ-801 | - | - | - | **Retired 2026-09-30** | - |

All are proctored by Pearson VUE (Certiport for students on Fundamentals), may include interactive items, and have a pass mark of 700/1000.

**Free prep:**
- Study guides (`aka.ms/<EXAM>-StudyGuide`)
- Free practice assessments on AI Skills Navigator (`aka.ms/<EXAM>-PA`)
- Exam-prep videos (`aka.ms/<EXAM>-ExamPrep`)
- The exam sandbox (`go.microsoft.com/fwlink/?linkid=2226877`)

**Microsoft Applied Skills.** These are free, unproctored lab assessments: 30 minutes at beginner level, 45 minutes at intermediate, with a 72-hour wait between attempts. The ones relevant to these careers, as listed on the official poster updated July 2026:
- Implement security through a pipeline using Azure DevOps (page verified)
- Deploy and configure Azure Monitor (page verified)
- Configure secure access to your workloads using Azure networking
- Secure storage for Azure Files and Azure Blob Storage
- Deploy cloud-native apps using Azure Container Apps
- Automate Azure Load Testing by using GitHub Actions
- Secure Azure services and workloads with Microsoft Defender for Cloud regulatory compliance controls
- Get started with Azure management tasks (beginner)

Retired in 2026: "Deploy and manage Azure Arc-enabled servers" and "Develop an ASP.NET Core web app that consumes an API" (both 2026-01-30). Applied Skills carry little recruiter weight, but they are free proof of hands-on work and good preparation for AZ-104, AZ-400 and SC-500.

### 4.3 GitHub (delivered through Microsoft Learn and Pearson VUE)

| Certification | Code | Duration | Validity | Hiring value |
|---|---|---|---|---|
| GitHub Foundations | GH-900 | 100 min | No renewal needed | Low |
| GitHub Actions | GH-200 | 100 min | 2 years (moving to Microsoft renewal) | Medium |
| GitHub Advanced Security | GH-500 | 100 min | 2 years | Medium |
| GitHub Administration | GH-100 | 100 min, English only | 2 years | Low |

Prices are set per country (commonly reported as USD 99; not verified). Certifications that expire before Microsoft's renewal process is in place get a 6-month extension. If yours has already expired, email learn@github.com for a renewal voucher. Free study guides (`aka.ms/GH<nnn>-StudyGuide`) and practice assessments are on Microsoft Learn.

### 4.4 Google Cloud

Google does not use exam codes. Exams are proctored online or at Pearson VUE centres, and INR prices are not published.

| Certification | Level | USD | Format | Validity / renewal | Hiring value |
|---|---|---|---|---|---|
| Cloud Digital Leader | Foundational | 99 | 50-60 Q, 90 min | 3 yrs; renewal exam USD 60 | Low |
| Associate Cloud Engineer | Associate | 125 | 50-60 Q, 2 h | 3 yrs; renewal exam USD 75 | Medium |
| Professional Cloud Architect | Professional | 200 | 50-60 Q incl. 2 case studies, 2 h | 2 yrs; renewal exam USD 100 | **High** |
| Professional Cloud DevOps Engineer | Professional | 200 | 50-60 Q, 2 h | 2 yrs | Medium (the most SRE-focused vendor cert) |
| Professional Cloud Security Engineer | Professional | 200 | 50-60 Q, 2 h | 2 yrs | Medium |
| Professional Cloud Network Engineer | Professional | 200 | 50-60 Q, 2 h; new exam version from April 24 | 2 yrs | Medium |

**Free prep:** Google Cloud Skills Boost learning paths (`cloudskillsboost.google/paths/9, 11, 12, 20, 15, 14`), official exam guides and sample questions, and the Google SRE books (sre.google/books). New Google Cloud customers get USD 300 in free credits for practice.

### 4.5 Linux Foundation / CNCF

All exams are proctored online. Every certification is valid **2 years**, every exam includes **one free retake**, and you have **12 months to schedule**.

| Certification | USD | Format | Simulator | Status | Hiring value |
|---|---|---|---|---|---|
| KCNA (Kubernetes and Cloud Native Associate) | 250 | Multiple choice, 90 min | - | Active | Low |
| KCSA (Kubernetes and Cloud Native Security Associate) | 250 | Multiple choice, 90 min | - | Active | Low |
| **CKA** (Kubernetes Administrator) | 445 | Performance-based, 2 h, Kubernetes v1.37 | 2 x killer.sh | Active | **High** |
| CKAD (Kubernetes Application Developer) | 445 | Performance-based, 2 h | 2 x killer.sh | Active | Medium |
| **CKS** (Kubernetes Security Specialist; requires CKA) | 445 | Performance-based, 2 h | 2 x killer.sh | Active | **High** |
| PCA (Prometheus) | 250 | Multiple choice, 90 min | - | Active | Medium |
| CGOA (GitOps) | 250 | Multiple choice, 90 min | - | Active | Low |
| CCA (Cilium) | 250 | Multiple choice, 90 min | - | Active | Low |
| ICA (Istio) | 250 | Performance-based + multiple choice, 2 h | - | Active (new curriculum) | Low |
| OTCA (OpenTelemetry) | 250 | Multiple choice, 90 min | - | Active | Low |
| CBA (Backstage) | 250 | Multiple choice, 90 min | - | Active | Low |
| KCA (Kyverno) | 250 | Multiple choice, 90 min | - | Active | Low |
| CAPA (Argo) | 250 | Multiple choice, 90 min | - | Active | Low |
| CNPA (Platform Engineering Associate) | 250 | Multiple choice, 120 min | - | Active | Low |
| **CNPE** (Cloud Native Platform Engineer) | 445 | Performance-based, 2 h | 2 x killer.sh | **New** (Nov 2025) | Medium |
| **CKNE** (Kubernetes Network Engineer) | 445 | Performance-based, 2 h | 2 x killer.sh | **New** (2026) | Medium |
| LFCS (System Administrator) | 445 | Performance-based, 2 h, any distribution | 2 x killer.sh | Active | Medium |

**Programmes:**
- **Kubestronaut** requires KCNA, KCSA, CKA, CKAD and CKS, plus CKNE from 2027-02-15. The official bundle costs USD 1,995. Benefits include five 50%-off coupons a year and 20% off three CNCF events a year.
- **Golden Kubestronaut** requires every CNCF certification plus LFCS: 17 exams in the USD 4,595 bundle. The title is for life, but the list of required exams grows as new CNCF certifications launch.

**Free prep:** the official curricula at github.com/cncf/curriculum (CKA, CKAD and CKS are now at v1.37) and the project documentation for kubernetes.io, prometheus.io, opentelemetry.io, opengitops.dev, docs.cilium.io, istio.io, backstage.io, kyverno.io and Argo CD, plus the CNCF Platforms White Paper.

### 4.6 FinOps Foundation

| Certification | Level | Known facts | Hiring value |
|---|---|---|---|
| FinOps Certified Practitioner | Foundational | 3 attempts per purchase; recertification exam offered. Price unverified (third-party sources say USD 325). | Medium |
| FinOps Certified Engineer | Associate | Unproctored; 12 months to pass; valid 24 months (from an official-site search snippet) | Medium |
| FinOps Certified Professional | Professional | Valid 2 years (FAQ); requirements not verified | Low |

learn.finops.org blocks automated access, so prices and formats are left blank. Free prep: the FinOps Framework (finops.org/framework, CC BY 4.0).

### 4.7 HashiCorp (now part of IBM)

All exams are online-proctored, in English, and valid **2 years**.

| Certification | Code | USD | Format | Status | Hiring value |
|---|---|---|---|---|---|
| Terraform Associate | **004** (Terraform 1.12) | 70.50 | Multiple choice, 1 h | Active (004 since 2026-01-08) | **High** |
| Terraform Infrastructure Engineer Professional | 002 (Terraform 1.15) | 200 | Multiple choice/multiple answer, 90 min | **New** | Medium |
| Terraform Authoring & Operations **Advanced** (formerly "Professional") | lab-based (Terraform 1.6) | 295, incl. free retake | Labs + multiple choice, 4 h, AWS or Azure version | **Renamed** (Fall 2026) | Medium |
| Vault Associate | 003 (Vault 1.19) | 70.50 | Multiple choice, 1 h | Active | Medium |
| Vault Operations **Advanced** (formerly "Professional") | lab-based (Vault 1.16) | not shown | Labs | **Renamed** | Low |
| Consul Associate | 003 | - | - | **Retired 2026-07-15**, no replacement | - |

**Free prep:** developer.hashicorp.com/terraform/tutorials/certification-004, /certification-infra-professional and /pro-cert; developer.hashicorp.com/vault/tutorials/associate-cert-003.

### 4.8 Red Hat

Red Hat restructured its certifications on 2026-05-11 into five tracks (Enterprise Linux, Ansible, OpenShift, Cloud-native applications, AI) and five levels. Certifications are valid **3 years**. Exam prices are not published on the exam pages; a US list price of USD 500 is commonly reported but was not verified.

| Exam | Current title | Format | Status | Hiring value |
|---|---|---|---|---|
| EX200 | Red Hat Certified System Administrator (RHCSA), now on **RHEL 10** | Performance-based | Active | **High** |
| EX294 | Red Hat Certified Advanced System Administrator in Ansible. EX200 + EX294 together give **RHCE in Ansible**. | Performance-based (Ansible playbooks) | **Renamed** title | **High** |
| EX280 | Red Hat Certified **System Administrator in OpenShift** (formerly OpenShift Administrator), OpenShift 4.22 | Performance-based, 3 h | **Renamed** | Medium (High in OpenShift shops) |
| EX188 | Red Hat Certified **Developer in Cloud-native Applications** (formerly Specialist in Containers), Podman 5 | Performance-based, 2.5 h | **Renamed** | Low |

**Free prep:** the study points on each exam page, the free skills assessments, and the no-cost Red Hat Developer programme, which includes RHEL access for practice.

### 4.9 CompTIA

Prices are not shown on the official pages. Third-party sources report a price rise on 2026-06-01 (for example Security+ USD 439 and Network+ USD 399); these figures are unverified. All five certifications are valid 3 years and renewed through Continuing Education (CE): 20 CEUs for A+, 30 for Network+, 50 for Security+.

| Certification | Code | Format | Status | Hiring value |
|---|---|---|---|---|
| A+ (V15) | 220-1201 + 220-1202 | 2 exams; each up to 90 Q, 90 min; includes performance-based questions | Active (since 2025-03-25) | Low |
| Network+ (V9) | N10-009 | Up to 90 Q, 90 min; pass 720 | Active | Medium |
| Security+ | SY0-701, then **SY0-801 (V8) from ~2026-11-17** | Up to 90 Q, 90 min; pass 750 | Active (version change) | Medium |
| Linux+ (V8) | XK0-006 | Up to 90 Q, 90 min; pass 720 | Active (since 2025-07-15) | Low |
| Cloud+ (V4) | CV0-004 | Up to 90 Q, 90 min; pass 750 | Active | Low |

### 4.10 Cisco

| Certification | Code | USD | Duration | Validity | Status | Hiring value |
|---|---|---|---|---|---|---|
| CCST Networking | 100-150 | 125 | 50 min | not stated | Active | Low |
| CCST Cybersecurity | 100-160 | 125 | 50 min | not stated | Active | Low |
| CCNA | 200-301 v1.1 | 300 | 120 min | 3 yrs (exam or 30 CE credits) | Active | Medium |
| **CCNA Automation** (formerly DevNet Associate) | 200-901 CCNAAUTO | 300 | 120 min | 3 yrs | **Renamed 2026-02-03** | Medium |

**Free prep:** Cisco Networking Academy (netacad.com) and Packet Tracer.

### 4.11 ISC2

| Certification | Cost | Notes | Hiring value |
|---|---|---|---|
| Certified in Cybersecurity (CC) | USD 199, plus USD 50/yr maintenance fee | The free programme closed 2026-05-20; codes already issued must be used by 2026-12-31 | Low |
| CCSP | shown at checkout only | 5 years' work experience required | High (senior) |
| CISSP | shown at checkout only | 5 years' work experience required; **new exam outline from 2027-04-15** | High (senior) |

### 4.12 Other vendors (optional)

| Certification | Vendor | Cost | Facts | Hiring value |
|---|---|---|---|---|
| GitLab Certified CI/CD Associate / Git Associate | GitLab University | unverifiable | Listings exist, but details could not be verified | Low |
| Docker Certified Associate | **Mirantis** (not Docker Inc.) | USD 199 | 55 Q, 90 min, valid 2 yrs; study guide v1.5 (Jan 2025) | Low |
| Linux Essentials | LPI | USD 120 / 100 / 80 (price tiers by country) | **010-200 (v2.0)**; lifetime validity | Low |
| LPIC-1 | LPI | USD 200 / 165 / 132 per exam (by country) | 101-500 + 102-500; valid 5 yrs | Medium |
| DevOps Tools Engineer | LPI | USD 200 / 165 / 132 (by country) | **701-200 (v2.0)**; valid 5 yrs | Low |
| Splunk Core Certified User | Splunk (Cisco) | USD 130 | 60 Q, 60 min; registration now through Cisco | Low |
| Datadog Fundamentals (and four other "Fundamentals" exams) | Datadog | USD 100 | 120 min; valid 3 yrs | Low |
| SRE Foundation | PeopleCert / DevOps Institute | GBP 213 | 40 Q, 60 min, open book, pass 65%; valid 3 yrs | Low |

**Honest view of SRE Foundation and DevOps Foundation-style certifications:** they are knowledge-level, open-book exams and few hiring managers screen for them. The free Google SRE books, plus SLOs and alerts running on a real project, are worth more.

---

## 5. Recommended certification sequences

Do the core certifications first and specialise later. **Pick one cloud.**

**1. DevOps engineer**
1. RHCSA (EX200) or LFCS
2. *(Optional, only if new to cloud)* AWS Cloud Practitioner or AZ-900
3. AWS Solutions Architect - Associate **or** AZ-104
4. Terraform Associate (004)
5. CKA
6. *(Optional)* GitHub Actions (GH-200)
7. AWS DevOps Engineer - Professional **or** AZ-400
8. *Later:* CKS or CKAD; RHCE in Ansible (EX294)

**2. SRE**
1. RHCSA or LFCS
2. AWS SAA-C03 or CloudOps (SOA-C03), **or** AZ-104, **or** Google Associate Cloud Engineer
3. CKA
4. Prometheus Certified Associate
5. Terraform Associate
6. AWS DevOps Engineer - Professional **or** Google Professional Cloud DevOps Engineer
7. *(Optional)* OTCA, CKS

Your portfolio (SLOs, dashboards, incident write-ups) matters more than any of these.

**3. Platform engineering**
1. LFCS or RHCSA
2. CKA
3. Terraform Associate
4. CKAD
5. *(Optional)* CNPA, plus CGOA or CAPA
6. **CNPE**
7. *(Optional)* CKS, CBA, CKNE, Kubestronaut, FinOps Certified Engineer

**4. Cloud engineering**
1. *(Optional)* Cloud Practitioner, AZ-900 or Cloud Digital Leader
2. AWS SAA-C03 **or** AZ-104 **or** Google Associate Cloud Engineer
3. Terraform Associate
4. A second associate in the same cloud (AWS CloudOps or Developer)
5. AWS SA - Professional (SAP-C03), AZ-305 or Google Professional Cloud Architect
6. *(Optional)* FinOps Certified Practitioner; AWS Security - Specialty or SC-500

**5. DevSecOps**
1. *(Optional)* Security+, ISC2 CC or SC-900
2. AWS SAA-C03 or AZ-104
3. CKA
4. **CKS**
5. AWS Security - Specialty (SCS-C03) **or** SC-500
6. GitHub Advanced Security (GH-500) and/or Vault Associate; *(optional)* KCSA or KCA
7. *Senior:* CCSP, later CISSP

**6. Infrastructure engineering**
1. Network+ **or** CCNA
2. RHCSA
3. EX294 (RHCE in Ansible)
4. Terraform Associate
5. AZ-104 **or** AWS CloudOps (SOA-C03)
6. Specialise by the employer's stack:
   - Windows shops: AZ-802
   - OpenShift: EX280
   - Cloud networking: AZ-700 or Google Professional Cloud Network Engineer
   - Network automation: CCNA Automation

**7. Cloud DevOps**
1. AWS SAA-C03 **or** AZ-104
2. Terraform Associate
3. AWS Developer (DVA-C03) or CloudOps (SOA-C03); on Azure, AI-200
4. GitHub Actions (GH-200)
5. CKA (or CKAD for application-focused roles)
6. AWS DevOps Engineer - Professional **or** AZ-400
7. *(Optional)* FinOps Practitioner; free Microsoft Applied Skills labs

---

## 6. Renewal policies

| Vendor | Validity | How to renew |
|---|---|---|
| AWS | 3 years | Retake the latest exam or pass a higher-level exam (+3 yrs, 50% voucher). New: maintain via a paid Skill Builder subscription (+1 yr, within 90 days of expiry; Associate, Professional and Specialty only). Cloud Practitioner: free Cloud Quest recertification. |
| Microsoft | Fundamentals never expire; Associate, Expert and Specialty 12 months | **Free**, unproctored, open-book online assessment in a 6-month window; extends 1 year from the expiry date. |
| GitHub | Foundations needs no renewal; others 2 years | Moving to Microsoft's renewal process; 6-month extension during the transition. |
| Google Cloud | Cloud Digital Leader and Associate Cloud Engineer 3 yrs; Professional 2 yrs | Retake, or take the shorter renewal exam (CDL USD 60, ACE USD 75, PCA USD 100). Window opens 180 days before expiry (Foundational/Associate) or 60 days (Professional); 30-day grace period. |
| Linux Foundation / CNCF | 2 years | Pass the current exam again. |
| HashiCorp | 2 years | Retake from 6 months before expiry. Associate retakes issue a new credential; Advanced retakes extend the existing one. |
| Red Hat | 3 years | Retake your highest certification, earn another at the same level, or earn a higher one. |
| CompTIA | 3 years | Continuing Education (CEUs plus CE fee) or a higher CompTIA certification. |
| Cisco | 3 years | Pass an exam or earn CE credits (30 for CCNA). |
| ISC2 | Ongoing | Annual maintenance fee (CC: USD 50) plus CPE credits; details not verified. |
| LPI | Linux Essentials lifetime; LPIC-1 and DevOps Tools Engineer 5 yrs | Retake or earn a higher level. |
| Others | Datadog 3 yrs; Docker DCA 2 yrs; PeopleCert 3 yrs (60 CPD points); FinOps Professional 2 yrs, Engineer 24 months | Retake or CPD |

---

## 7. Cost-saving programmes

| Programme | Provider | What you get | Verified |
|---|---|---|---|
| 50% voucher after your first certification | AWS | 50% off your next exam or recertification | Yes |
| Skill Builder free tier and AWS Educate | AWS | Free courses and labs (the subscription is USD 29/month); no exam vouchers mentioned | Yes |
| Free Cloud Quest recertification | AWS | Free Cloud Practitioner renewal | Yes |
| Free annual renewal | Microsoft | USD 0 renewals for role-based certifications | Yes |
| Applied Skills | Microsoft | Free lab credentials | Yes |
| Exam Replay | Microsoft / Pearson VUE | Exam plus one retake within 12 months | Yes |
| Student pricing | Microsoft | Discounted exams, **not available in India or China** | Yes |
| Virtual Training Days | Microsoft | Reported 50% off AZ-900 for attendees | **No** (only reported in 2026 Q&A threads) |
| Microsoft Learn challenges | Microsoft | e.g. the 2026 AI Challenge (50% vouchers); expired, but similar challenges recur | Yes (expired) |
| Renewal voucher for expired GitHub certifications | GitHub | One free renewal attempt (email learn@github.com) | Yes |
| Student GitHub Foundations waiver | GitHub Education | Free GH-900 (announced 2024) | **No** (current status unclear) |
| Renewal exams | Google Cloud | 25-50% cheaper renewals | Yes |
| USD 300 trial credits | Google Cloud | Free practice environment | Yes |
| Google Developer Program premium | Google | USD 19.99/month for the full Skills Boost catalogue plus USD 10/month cloud credit | Yes |
| Free retake and killer.sh simulators | Linux Foundation | Included with every exam / performance-based exams | Yes |
| Bundles (THRIVE-ONE, Kubestronaut USD 1,995) | Linux Foundation | Lower cost per exam | Yes |
| Kubestronaut coupons | CNCF | Five 50%-off coupons a year | Yes |
| Seasonal sales (Cyber Monday and similar) | Linux Foundation | Historically large discounts | **No** (2026 terms not yet published) |
| LiFT Scholarship | Linux Foundation | Free training and exams; 2027 applications open in April | Yes |
| One Million Certified in Cybersecurity | ISC2 | Free CC: **closed** 2026-05-20; codes valid to 2026-12-31 | Yes |
| NetAcad discounts | Cisco | Exam vouchers for qualifying students | **No** (amount unverified) |
| Exam Safeguard Plus | Cisco | CCNA with a second attempt for USD 450 | Yes |
| Red Hat Developer programme | Red Hat | No-cost RHEL access for practice | Yes |
| Free retake on Terraform Advanced | HashiCorp | Included in the USD 295 fee | Yes |
| FinOps scholarship and recertification discounts | FinOps Foundation | Scholarships; discounted recertification exams | Yes |

---

## 8. Renamed, retired and re-versioned certifications

| Old | New / status | Date |
|---|---|---|
| AWS SysOps Administrator - Associate (SOA-C02) | CloudOps Engineer - Associate (SOA-C03) | SOA-C02 last exam 2025-09-29 |
| AWS SCS-C02 | SCS-C03 | 2025-12-02 |
| AWS SAP-C02 | SAP-C03 | 2026-11-17 |
| AWS DVA-C02 | DVA-C03 | 2026-12-01 |
| AWS Advanced Networking - Specialty | Retiring, no successor | Last exam 2026-12-31 |
| AWS Machine Learning - Specialty | Retired | Last exam 2026-03-31 |
| Microsoft AZ-204 (Azure Developer Associate) | Retired; AI-200 (Azure AI Cloud Developer Associate) | 2026-07-31 |
| Microsoft AZ-500 (Azure Security Engineer Associate) | Retired; SC-500 (Cloud and AI Security Engineer Associate) | 2026-08-31 |
| Microsoft AZ-800 + AZ-801 (Windows Server Hybrid Administrator) | Retired; AZ-802 (Windows Server Administrator Associate) | 2026-09-30 |
| Microsoft AI-900, AI-102 | Retired (outside this guide's scope) | 2026-06-30 |
| Microsoft Applied Skills: Azure Arc-enabled servers; ASP.NET Core web app | Retired | 2026-01-30 |
| GitHub Foundations | No longer requires renewal | 2026 |
| Cisco DevNet Associate (200-901 DEVASC) | CCNA Automation (200-901 CCNAAUTO) | 2026-02-03 |
| HashiCorp Terraform Associate 003 | 004 | 2026-01-08 |
| HashiCorp Terraform Authoring & Operations Professional | Terraform Authoring & Operations Advanced | Fall 2026 |
| HashiCorp Vault Operations Professional | Vault Operations Advanced | Fall 2026 |
| HashiCorp Consul Associate 003 | Retired, no replacement | 2026-07-15 |
| Red Hat Certified OpenShift Administrator (EX280) | Red Hat Certified System Administrator in OpenShift | 2026-05-11 |
| Red Hat Certified Specialist in Containers (EX188) | Red Hat Certified Developer in Cloud-native Applications | 2026-05-11 |
| Red Hat RHCE exam EX294 | Exam titled Advanced System Administrator in Ansible; RHCE in Ansible = EX200 + EX294 | 2026-05-11 |
| CompTIA Security+ SY0-701 | SY0-801 (V8) | ~2026-11-17; SY0-701 English retires 2027-06-11 |
| LPI Linux Essentials 010-160 | 010-200 (v2.0) | 010-160 available until April 2027 |
| ISC2 One Million Certified in Cybersecurity | Closed to new enrolments | 2026-05-20 |
| Linux Foundation LFCA | Being updated (LFCA-JP retired) | 2026 |

---

## 9. What could not be verified

- **Microsoft, GitHub, Red Hat, CompTIA and ISC2 CCSP/CISSP exam prices.** The official pages calculate prices per country at checkout. The JSON leaves these blank and records the commonly reported figures as unverified.
- **FinOps Foundation details.** learn.finops.org blocked automated access. Only facts from finops.org's FAQ and search snippets of official pages are recorded.
- **GitLab University exam details.** The pages are script-rendered and could not be read.
- **Grafana and Elastic certifications.** No official page could be verified, so they are excluded from the catalogue.
- **Microsoft Virtual Training Day discount, GitHub student waiver, Linux Foundation 2026 Cyber Monday sale, Cisco NetAcad discount amounts.** Marked `verified: false` in the JSON.

---

## 10. Sources (all accessed 2026-11-11)

**AWS**
- https://aws.amazon.com/certification/
- https://aws.amazon.com/certification/certified-cloud-practitioner/
- https://aws.amazon.com/certification/certified-ai-practitioner/
- https://aws.amazon.com/certification/certified-solutions-architect-associate/
- https://aws.amazon.com/certification/certified-developer-associate/
- https://docs.aws.amazon.com/aws-certification/latest/developer-associate-03/developer-associate-03.html
- https://docs.aws.amazon.com/aws-certification/latest/developer-associate-03/dva-03-comparison.html
- https://aws.amazon.com/certification/certified-cloudops-engineer-associate/
- https://aws.amazon.com/certification/coming-soon/
- https://aws.amazon.com/certification/certified-devops-engineer-professional/
- https://aws.amazon.com/certification/certified-solutions-architect-professional/
- https://docs.aws.amazon.com/aws-certification/latest/solutions-architect-professional-03/sap-03-comparison.html
- https://aws.amazon.com/certification/certified-security-specialty/
- https://docs.aws.amazon.com/aws-certification/latest/security-specialty-03/security-specialty-03-appendix-b.html
- https://aws.amazon.com/certification/certified-advanced-networking-specialty/
- https://aws.amazon.com/certification/certified-generative-ai-developer-professional/
- https://aws.amazon.com/certification/certified-machine-learning-specialty/
- https://aws.amazon.com/certification/policies/before-testing/
- https://aws.amazon.com/certification/recertification/
- https://aws.amazon.com/certification/benefits/
- https://aws.amazon.com/education/awseducate/
- https://aws.amazon.com/training/digital/

**Microsoft and GitHub**
- https://learn.microsoft.com/en-us/credentials/certifications/azure-fundamentals/
- https://learn.microsoft.com/en-us/credentials/certifications/azure-administrator/
- https://learn.microsoft.com/en-us/credentials/certifications/azure-ai-cloud-developer-associate/
- https://learn.microsoft.com/en-us/credentials/certifications/resources/study-guides/ai-200
- https://learn.microsoft.com/en-us/credentials/certifications/azure-solutions-architect/
- https://learn.microsoft.com/en-us/credentials/certifications/exams/az-305/
- https://learn.microsoft.com/en-us/credentials/certifications/devops-engineer/
- https://learn.microsoft.com/en-us/credentials/certifications/exams/az-400/
- https://learn.microsoft.com/en-us/credentials/certifications/cloud-and-ai-security-engineer-associate/
- https://learn.microsoft.com/en-us/credentials/certifications/resources/study-guides/sc-500
- https://learn.microsoft.com/en-us/credentials/certifications/azure-network-engineer-associate/
- https://learn.microsoft.com/en-us/credentials/certifications/windows-server-administrator-associate/
- https://learn.microsoft.com/en-us/credentials/certifications/resources/study-guides/az-802
- https://learn.microsoft.com/en-us/credentials/certifications/security-compliance-and-identity-fundamentals/
- https://learn.microsoft.com/en-us/credentials/support/retired-certification-exams
- https://learn.microsoft.com/en-us/credentials/certifications/renew-your-microsoft-certification
- https://learn.microsoft.com/en-us/credentials/certifications/exam-scoring-reports
- https://learn.microsoft.com/en-us/credentials/certifications/student-discounts
- https://learn.microsoft.com/en-us/credentials/certifications/deals
- https://learn.microsoft.com/en-us/credentials/applied-skills/
- https://learn.microsoft.com/en-us/credentials/applied-skills/implement-security-through-pipeline-using-devops/
- https://learn.microsoft.com/en-us/credentials/applied-skills/deploy-and-configure-azure-monitor/
- https://learn.microsoft.com/en-us/credentials/support/assessment-lab-frequently-asked-questions
- https://learn.microsoft.com/en-us/credentials/microsoft-credentials-ai-challenge
- https://arch-center.azureedge.net/Credentials/microsoft-applied-skills-poster.pdf
- https://arch-center.azureedge.net/Credentials/Credential-Journey-DevOps-Engineer.pdf
- https://arch-center.azureedge.net/Credentials/Credential-Journey-Azure-Administrator.pdf
- https://www.microsoft.com/events/category/microsoft-virtual-training-days
- https://learn.microsoft.com/en-us/credentials/certifications/github-foundations/
- https://learn.microsoft.com/en-us/credentials/certifications/github-actions/
- https://learn.microsoft.com/en-us/credentials/certifications/github-advanced-security/
- https://learn.microsoft.com/en-us/credentials/certifications/github-administration/
- https://docs.github.com/en/get-started/showcase-your-expertise-with-github-certifications/about-github-certifications
- https://github.blog/news-insights/company-news/students-start-building-your-skills-with-the-github-foundations-certification/

**Google Cloud**
- https://cloud.google.com/learn/certification/cloud-digital-leader
- https://cloud.google.com/learn/certification/cloud-engineer
- https://cloud.google.com/learn/certification/cloud-architect
- https://cloud.google.com/learn/certification/cloud-devops-engineer
- https://cloud.google.com/learn/certification/cloud-security-engineer
- https://cloud.google.com/learn/certification/cloud-network-engineer
- https://support.google.com/cloud-certification/answer/9907853
- https://developers.google.com/program/plans-and-pricing

**Linux Foundation / CNCF**
- https://www.cncf.io/training/certification/
- https://training.linuxfoundation.org/certification/certified-kubernetes-administrator-cka/
- https://training.linuxfoundation.org/certification/certified-kubernetes-application-developer-ckad/
- https://training.linuxfoundation.org/certification/certified-kubernetes-security-specialist/
- https://training.linuxfoundation.org/certification/kubernetes-cloud-native-associate/
- https://training.linuxfoundation.org/certification/kubernetes-and-cloud-native-security-associate-kcsa/
- https://training.linuxfoundation.org/certification/prometheus-certified-associate/
- https://training.linuxfoundation.org/certification/certified-gitops-associate-cgoa/
- https://training.linuxfoundation.org/certification/cilium-certified-associate-cca/
- https://training.linuxfoundation.org/certification/istio-certified-associate-ica/
- https://training.linuxfoundation.org/certification/opentelemetry-certified-associate-otca/
- https://training.linuxfoundation.org/certification/certified-backstage-associate-cba/
- https://training.linuxfoundation.org/certification/kyverno-certified-associate-kca/
- https://training.linuxfoundation.org/certification/certified-argo-project-associate-capa/
- https://training.linuxfoundation.org/certification/certified-cloud-native-platform-engineering-associate-cnpa/
- https://training.linuxfoundation.org/certification/certified-cloud-native-platform-engineer-cnpe/
- https://training.linuxfoundation.org/certification/certified-kubernetes-network-engineer-ckne/
- https://training.linuxfoundation.org/certification/linux-foundation-certified-sysadmin-lfcs/
- https://training.linuxfoundation.org/certification/linux-foundation-certified-it-associate/
- https://training.linuxfoundation.org/resources/kubestronaut-program/
- https://training.linuxfoundation.org/certification/kubestronaut-bundle/
- https://training.linuxfoundation.org/certification/golden-kubestronaut-bundle/
- https://www.cncf.io/blog/2026/10/27/over-500-golden-kubestronauts-the-evolving-standard-for-cloud-native-mastery/
- https://www.cncf.io/announcements/2025/11/11/cncf-launches-cnpe-certification-to-define-enterprise-scale-platform-engineering-globally/
- https://training.linuxfoundation.org/about/scholarships/
- https://github.com/cncf/curriculum

**FinOps Foundation**
- https://www.finops.org/training-certification/
- https://www.finops.org/training-certification/training-faqs/
- https://www.finops.org/framework/

**HashiCorp**
- https://developer.hashicorp.com/certifications
- https://developer.hashicorp.com/certifications/infrastructure-automation
- https://developer.hashicorp.com/certifications/terraform-associate
- https://developer.hashicorp.com/certifications/terraform-infrastructure-engineer-professional
- https://developer.hashicorp.com/certifications/terraform-advanced
- https://developer.hashicorp.com/terraform/tutorials/pro-cert/adv-update
- https://developer.hashicorp.com/certifications/vault-associate
- https://developer.hashicorp.com/certifications/security-automation
- https://developer.hashicorp.com/certifications/networking-automation
- https://hashicorp-certifications.zendesk.com/hc/en-us/articles/46488759177741 (via search snippet)

**Red Hat**
- https://www.redhat.com/en/services/training/ex200-red-hat-certified-system-administrator-rhcsa-exam
- https://www.redhat.com/en/services/training/ex294-red-hat-certified-engineer-rhce-exam-red-hat-enterprise-linux-9
- https://www.redhat.com/en/services/certification/rhce
- https://www.redhat.com/en/services/training/red-hat-certified-openshift-administrator-exam
- https://www.redhat.com/en/services/training/ex188-red-hat-certified-specialist-containers-exam
- https://www.redhat.com/en/blog/validate-targeted-expertise-major-updates-red-hat-certification
- https://developers.redhat.com/products/rhel/download

**CompTIA**
- https://www.comptia.org/en-us/certifications/a/
- https://www.comptia.org/en-us/certifications/a/core-1-v15/
- https://www.comptia.org/en-us/certifications/network/
- https://www.comptia.org/en-us/certifications/security/
- https://www.comptia.org/en-us/certifications/security/v7/
- https://www.comptia.org/en-us/certifications/security/v8/
- https://www.comptia.org/en-us/certifications/linux/
- https://www.comptia.org/en-us/certifications/cloud/
- https://www.comptia.org/continuing-education

**Cisco**
- https://www.cisco.com/site/us/en/learn/training-certifications/certifications/enterprise/ccna/index.html
- https://www.cisco.com/site/us/en/learn/training-certifications/exams/ccnaauto.html
- https://www.cisco.com/site/us/en/learn/training-certifications/exams/ccst-networking.html
- https://www.cisco.com/site/us/en/learn/training-certifications/exams/ccst-cybersecurity.html
- https://blogs.cisco.com/?p=473181
- https://www.netacad.com/

**ISC2**
- https://www.isc2.org/landing/1mcc
- https://www.isc2.org/certifications/cc
- https://www.isc2.org/certifications/ccsp
- https://www.isc2.org/certifications/cissp
- https://www.isc2.org/register-for-exam

**Other vendors**
- https://training.mirantis.com/certification/dca-certification-exam/
- https://www.lpi.org/our-certifications/linux-essentials-overview/
- https://www.lpi.org/our-certifications/lpic-1-overview/
- https://www.lpi.org/our-certifications/devops-overview/
- https://www.lpi.org/our-certifications/exam-pricing/
- https://www.splunk.com/en_us/training/certification-track/splunk-core-certified-user.html
- https://www.datadoghq.com/certification/overview/
- https://www.peoplecert.org/browse-certifications/devops/DevOps-13/sre-foundation-3782
- https://www.devopsinstitute.com/certifications/sre-foundation/
- https://www.devopsinstitute.com/certifications/
- https://university.gitlab.com/pages/certifications (not machine-readable)
