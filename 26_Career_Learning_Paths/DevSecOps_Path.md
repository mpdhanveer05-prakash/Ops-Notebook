# DevSecOps Engineer - Learning Path

> Stage 1 (absolute beginner) to Stage 7 (job-ready) · Last verified: 2026-11-11 · Part of the DevOps / SRE / Cloud / Platform Engineering learning catalogue

Integrates security into the delivery lifecycle: secure SDLC, automated scanning, secrets management, supply-chain security, cloud and Kubernetes security, runtime detection and compliance evidence.

- **Core (mandatory):** DevOps foundations (CI/CD, containers, Kubernetes, IaC, a cloud) plus OWASP Top 10, SAST/DAST/SCA, secrets management, IAM, container/IaC scanning, policy as code, SBOM/signing, logging/SIEM basics.
- **Optional / specialisation:** Penetration testing depth, threat-intel/SOC skills, compliance auditing, specific commercial tools (Snyk, Prisma, Wiz).

## Stage 1: Absolute fundamentals

**Focus:** How computers, operating systems, networks and software delivery work; first steps on the Linux command line.

| ID | Resource | Type | Level | Cost |
|---|---|---|---|---|
| M01-002 | [Crash Course Computer Science (PBS Digital Studios)](https://www.youtube.com/playlist?list=PL8dPuuaLjXtNlUrzyH5r6jN9ulIgZBpdo) | Video Course | Beginner | Free |
| M01-001 | [CS50x: Introduction to Computer Science](https://cs50.harvard.edu/x/) | Course / Structured Programme | Beginner | Free |
| M01-004 | [The Missing Semester of Your CS Education](https://missing.csail.mit.edu/) | Course / Structured Programme | Beginner | Free |
| M01-005 | [Red Hat Topics (DevOps, virtualization, containers, storage and more)](https://www.redhat.com/en/topics) | Tutorial / Guide | Beginner | Free |
| M01-008 | [Cloud Native Glossary](https://glossary.cncf.io/) | Reference / Tool | Beginner | Free |
| M01-006 | [Atlassian DevOps Guide](https://www.atlassian.com/devops) | Tutorial / Guide | Beginner | Free |
| M02-001 | [Linux Journey](https://labex.io/linuxjourney) | Tutorial / Guide | Beginner | Free |

**Exit criteria:** Can explain processes vs threads, what an OS and a VM do, client-server and the SDLC; comfortable navigating files in a terminal.

## Stage 2: Core technical foundations

**Focus:** Linux administration and Bash, networking fundamentals, Python scripting and Git - the shared core of all seven careers.

| ID | Resource | Type | Level | Cost |
|---|---|---|---|---|
| M02-003 | [Introduction to Linux (LFS101)](https://training.linuxfoundation.org/training/introduction-to-linux/) | Course / Structured Programme | Beginner | Free (registration required) |
| M02-004 | [OverTheWire: Bandit](https://overthewire.org/wargames/bandit/) | Hands-on Lab / Platform | Beginner | Free |
| M02-005 | [The Linux Command Line (William Shotts)](https://linuxcommand.org/) | Book | Beginner | Free |
| M02-007 | [Greg's Wiki BashGuide (with Bash FAQ & Pitfalls)](https://mywiki.wooledge.org/BashGuide) | Tutorial / Guide | Beginner-Intermediate | Free |
| M02-008 | [ShellCheck (shell script linter)](https://www.shellcheck.net/) | Reference / Tool | Beginner-Intermediate | Free |
| M03-002 | [Cisco Networking Academy: Networking Basics](https://www.netacad.com/courses/networking-basics) | Course / Structured Programme | Beginner | Free (registration required) |
| M03-003 | [Professor Messer CompTIA Network+ (N10-009) Training Course](https://www.professormesser.com/network-plus/n10-009/n10-009-video/n10-009-training-course/) | Video Course | Beginner | Free |
| M03-004 | [Practical Networking: Subnetting Mastery](https://www.practicalnetworking.net/stand-alone/subnetting-mastery/) | Tutorial / Guide | Beginner | Free |
| M03-005 | [Cloudflare Learning Center](https://www.cloudflare.com/learning/) | Tutorial / Guide | Beginner | Free |
| M04-003 | [Python for Everybody (PY4E)](https://www.py4e.com/) | Course / Structured Programme | Beginner | Free |
| M04-002 | [Automate the Boring Stuff with Python](https://automatetheboringstuff.com/) | Book | Beginner | Free |
| M05-001 | [Pro Git (book)](https://git-scm.com/book/en/v2) | Book | Beginner-Intermediate | Free |
| M05-002 | [Learn Git Branching](https://learngitbranching.js.org/) | Hands-on Lab / Platform | Beginner | Free |

**Projects:** [B1](../22_GitHub_Projects/README.md#b1), [B2](../22_GitHub_Projects/README.md#b2), [B3](../22_GitHub_Projects/README.md#b3)

**Exit criteria:** Administers a Linux server over SSH, writes linted Bash/Python automation, subnets a /16, explains DNS/HTTP/TLS, uses Git branches and PRs.

## Stage 3: Intermediate technologies

**Focus:** DevOps foundations plus web security basics.

| ID | Resource | Type | Level | Cost |
|---|---|---|---|---|
| M06-001 | [GitHub Actions documentation](https://docs.github.com/en/actions) | Official Documentation | Beginner-Intermediate | Free |
| M07-002 | [Docker: Get started guides and workshop](https://docs.docker.com/get-started/) | Tutorial / Guide | Beginner | Free |
| M08-003 | [Introduction to Kubernetes (LFS158)](https://training.linuxfoundation.org/training/introduction-to-kubernetes/) | Course / Structured Programme | Beginner | Free (registration required) |
| M09-001 | [Terraform documentation](https://developer.hashicorp.com/terraform/docs) | Official Documentation | Beginner-Intermediate | Free |
| M13-001 | [OWASP Top 10 (web application security risks)](https://top10.owasp.org/) | Standard / Framework | Beginner-Intermediate | Free |
| M13-002 | [OWASP API Security Top 10](https://api-security.owasp.org/) | Standard / Framework | Intermediate | Free |
| M13-012 | [PortSwigger Web Security Academy](https://portswigger.net/web-security) | Hands-on Lab / Platform | Intermediate | Free (registration required) |
| M13-020 | [Snyk Learn](https://learn.snyk.io/) | Course / Structured Programme | Beginner-Intermediate | Free |
| M13-010 | [Developing Secure Software (LFD121)](https://training.linuxfoundation.org/training/developing-secure-software-lfd121/) | Course / Structured Programme | Intermediate | Free (registration required) |

**Projects:** [B4](../22_GitHub_Projects/README.md#b4), [B5](../22_GitHub_Projects/README.md#b5)

**Exit criteria:** Builds CI pipelines and containers; explains and exploits OWASP Top 10 issues in labs.

## Stage 4: Advanced technologies

**Focus:** Security tooling, secrets, policy and supply chain.

| ID | Resource | Type | Level | Cost |
|---|---|---|---|---|
| M13-003 | [OWASP Cheat Sheet Series](https://cheatsheetseries.owasp.org/) | Reference / Tool | Intermediate-Advanced | Free |
| M13-004 | [NIST Secure Software Development Framework (SSDF, SP 800-218)](https://csrc.nist.gov/projects/ssdf) | Standard / Framework | Intermediate-Advanced | Free |
| M13-015 | [Gitleaks (secret scanning)](https://github.com/gitleaks/gitleaks) | GitHub Repository / Project | Beginner-Intermediate | Free |
| M13-018 | [Semgrep documentation](https://docs.semgrep.dev/) | Official Documentation | Intermediate | Freemium |
| M13-014 | [SonarQube documentation (Server, Community Build, Cloud)](https://docs.sonarsource.com/) | Official Documentation | Intermediate | Freemium |
| M13-021 | [OWASP Dependency-Check](https://owasp.org/projects/dependency-check) | Official Documentation | Intermediate | Free |
| M13-016 | [Trivy documentation](https://trivy.dev/) | Official Documentation | Intermediate | Free |
| M13-017 | [Checkov documentation](https://www.checkov.io/) | Official Documentation | Intermediate | Free |
| M13-019 | [ZAP (Zed Attack Proxy) documentation](https://www.zaproxy.org/docs/) | Official Documentation | Intermediate | Free |
| M13-023 | [HashiCorp Vault documentation and tutorials](https://developer.hashicorp.com/vault/docs) | Official Documentation | Intermediate-Advanced | Free |
| M13-024 | [Kyverno documentation and policy library](https://kyverno.io/docs/) | Official Documentation | Intermediate | Free |
| M09-015 | [Open Policy Agent (OPA) documentation](https://www.openpolicyagent.org/docs/) | Official Documentation | Intermediate-Advanced | Free |
| M13-008 | [Sigstore documentation (cosign, Fulcio, Rekor)](https://docs.sigstore.dev/) | Official Documentation | Intermediate-Advanced | Free |
| M13-007 | [SLSA: Supply-chain Levels for Software Artifacts](https://slsa.dev/) | Standard / Framework | Intermediate-Advanced | Free |
| M13-009 | [CycloneDX SBOM standard](https://cyclonedx.org/) | Standard / Framework | Intermediate | Free |
| M06-010 | [OWASP Top 10 CI/CD Security Risks](https://owasp.org/projects/top-10-cicd-security-risks) | Standard / Framework | Intermediate-Advanced | Free |
| M06-011 | [GitHub Actions: Secure use reference (security hardening)](https://docs.github.com/en/actions/reference/security/secure-use) | Official Documentation | Intermediate-Advanced | Free |

**Projects:** [I6](../22_GitHub_Projects/README.md#i6)

**Exit criteria:** Runs and tunes SAST/SCA/IaC/image/DAST scans; manages secrets; signs and verifies artifacts.

## Stage 5: Real-world projects

**Focus:** Security projects.

| ID | Resource | Type | Level | Cost |
|---|---|---|---|---|
| M13-011 | [OWASP Juice Shop](https://owasp.org/projects/juice-shop) | Hands-on Lab / Platform | Beginner-Intermediate | Free |
| M08-017 | [Kubernetes Goat](https://github.com/madhuakula/kubernetes-goat) | Hands-on Lab / Platform | Intermediate-Advanced | Free |
| M13-013 | [flAWS and flAWS 2 (AWS security challenges)](http://flaws.cloud/) | Hands-on Lab / Platform | Intermediate | Free |
| M07-006 | [OWASP Docker Security Cheat Sheet](https://cheatsheetseries.owasp.org/cheatsheets/Docker_Security_Cheat_Sheet.html) | Reference / Tool | Intermediate | Free |
| M08-018 | [Kubernetes Security Checklist (with Pod Security Standards)](https://kubernetes.io/docs/concepts/security/security-checklist/) | Official Documentation | Intermediate | Free |

**Projects:** [A4](../22_GitHub_Projects/README.md#a4)

**Exit criteria:** Delivers a secured pipeline and cluster with admission policies and runtime detection.

## Stage 6: Production engineering

**Focus:** Operations: detection, compliance and response.

| ID | Resource | Type | Level | Cost |
|---|---|---|---|---|
| M13-022 | [Falco documentation](https://falco.org/docs/) | Official Documentation | Intermediate-Advanced | Free |
| M13-026 | [Wazuh documentation (open-source SIEM/XDR)](https://documentation.wazuh.com/current/) | Official Documentation | Intermediate | Free |
| M13-006 | [CIS Benchmarks](https://www.cisecurity.org/cis-benchmarks) | Standard / Framework | Intermediate | Free (registration required) |
| M13-005 | [NIST SP 800-207: Zero Trust Architecture](https://csrc.nist.gov/pubs/sp/800/207/final) | Research Paper / Whitepaper | Intermediate-Advanced | Free |
| M13-025 | [Everything you should know about certificates and PKI but are too afraid to ask](https://smallstep.com/blog/everything-pki/) | Engineering Blog / Case Study | Intermediate-Advanced | Free |
| M20-006 | [Prowler (open-source cloud security auditing)](https://github.com/prowler-cloud/prowler) | GitHub Repository / Project | Intermediate | Free |
| M15-003 | [Building Secure and Reliable Systems](https://google.github.io/building-secure-and-reliable-systems/raw/toc.html) | Book | Advanced | Free |

**Projects:** [A8](../22_GitHub_Projects/README.md#a8)

**Exit criteria:** Maps controls to CIS/NIST; produces audit evidence; responds to a simulated security incident.

## Stage 7: Job readiness

**Focus:** Interview preparation.

| ID | Resource | Type | Level | Cost |
|---|---|---|---|---|
| M25-001 | [DevOps Exercises (interview questions and exercises)](https://github.com/bregman-arie/devops-exercises) | GitHub Repository / Project | All levels | Free |
| M13-003 | [OWASP Cheat Sheet Series](https://cheatsheetseries.owasp.org/) | Reference / Tool | Intermediate-Advanced | Free |
| M18-005 | [The System Design Primer](https://github.com/donnemartin/system-design-primer) | GitHub Repository / Project | Intermediate-Advanced | Free |
| M27-001 | [CNCF certification curricula (KCNA, CKA, CKAD, CKS, KCSA and more)](https://github.com/cncf/curriculum) | Reference / Tool | Intermediate-Advanced | Free |

**Exit criteria:** Explains how you would secure a pipeline and a cluster end to end; optional Security+/CKS.

## What employers expect by level

- **Junior (0-2 years):** Solid Linux, networking, Git and scripting; can build and debug CI pipelines and Dockerfiles; has deployed something real to a cloud; follows runbooks and escalates well. Portfolio projects matter more than certificates at product companies; in Indian IT services, an associate-level cloud certification often helps pass HR screening.
- **Mid-level (3-6 years):** Owns services or pipelines end to end; designs IaC modules and Kubernetes deployments; participates in on-call and leads incident resolution; improves reliability, security and cost; mentors juniors.
- **Senior (7+ years):** Designs platforms and architectures across teams; sets standards (golden paths, SLOs, security baselines); leads major incidents and postmortems; makes build-vs-buy and multi-cloud trade-offs; influences roadmap with data (DORA, cost, reliability). System-design and leadership interviews dominate.

See also: [Certifications guide](../27_Certifications/README.md) · [Interview preparation](../25_Interview_Preparation/README.md) · [Job market analysis](../00_Master_Research/Job_Market_Skills_Analysis.md)
