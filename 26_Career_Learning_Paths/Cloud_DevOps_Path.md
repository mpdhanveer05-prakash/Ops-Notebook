# Cloud DevOps Engineer - Learning Path

> Stage 1 (absolute beginner) to Stage 7 (job-ready) · Last verified: 2026-11-11 · Part of the DevOps / SRE / Cloud / Platform Engineering learning catalogue

A DevOps engineer specialised in one cloud: cloud-native CI/CD, managed Kubernetes and serverless, IaC, cloud networking and security, observability and cost - common in consulting, IT services and cloud-first companies.

- **Core (mandatory):** One cloud in depth, cloud-native CI/CD (GitHub Actions/Azure DevOps/GitLab), Terraform, Docker, managed Kubernetes (EKS/AKS/GKE), cloud networking/IAM, monitoring, cost awareness.
- **Optional / specialisation:** Second cloud, GitOps depth, service mesh, serverless frameworks, FinOps.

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
| M02-006 | [Greg's Wiki BashGuide (with Bash FAQ & Pitfalls)](https://mywiki.wooledge.org/BashGuide) | Tutorial / Guide | Beginner-Intermediate | Free |
| M02-007 | [ShellCheck (shell script linter)](https://www.shellcheck.net/) | Reference / Tool | Beginner-Intermediate | Free |
| M03-002 | [Cisco Networking Academy: Networking Basics](https://www.netacad.com/courses/networking-basics) | Course / Structured Programme | Beginner | Free (registration required) |
| M03-004 | [Professor Messer CompTIA Network+ (N10-009) Training Course](https://www.professormesser.com/network-plus/n10-009/n10-009-video/n10-009-training-course/) | Video Course | Beginner | Free |
| M03-005 | [Practical Networking: Subnetting Mastery](https://www.practicalnetworking.net/stand-alone/subnetting-mastery/) | Tutorial / Guide | Beginner | Free |
| - | [Cloudflare Learning Center](https://www.cloudflare.com/learning/) | Tutorial / Guide | Beginner | Free |
| M04-003 | [Python for Everybody (PY4E)](https://www.py4e.com/) | Course / Structured Programme | Beginner | Free |
| M04-002 | [Automate the Boring Stuff with Python](https://automatetheboringstuff.com/) | Book | Beginner | Free |
| M05-001 | [Pro Git (book)](https://git-scm.com/book/en/v2) | Book | Beginner-Intermediate | Free |
| M05-002 | [Learn Git Branching](https://learngitbranching.js.org/) | Hands-on Lab / Platform | Beginner | Free |

**Projects:** [B1](../22_GitHub_Projects/README.md#b1), [B2](../22_GitHub_Projects/README.md#b2), [B3](../22_GitHub_Projects/README.md#b3)

**Exit criteria:** Administers a Linux server over SSH, writes linted Bash/Python automation, subnets a /16, explains DNS/HTTP/TLS, uses Git branches and PRs.

## Stage 3: Intermediate technologies

**Focus:** Cloud fundamentals, containers and CI/CD.

| ID | Resource | Type | Level | Cost |
|---|---|---|---|---|
| M10-002 | [AWS Skill Builder](https://skillbuilder.aws/) | Course / Structured Programme | Beginner | Freemium |
| M11-002 | [Azure Fundamentals: Describe cloud concepts (Microsoft Learn, AZ-900 path)](https://learn.microsoft.com/en-us/training/paths/microsoft-azure-fundamentals-describe-cloud-concepts/) | Course / Structured Programme | Beginner | Free |
| M10-001 | [AWS Documentation](https://docs.aws.amazon.com/) | Official Documentation | Beginner-Intermediate | Free |
| M11-001 | [Microsoft Azure documentation](https://learn.microsoft.com/en-us/azure/) | Official Documentation | Beginner-Intermediate | Free |
| M07-002 | [Docker: Get started guides and workshop](https://docs.docker.com/get-started/) | Tutorial / Guide | Beginner | Free |
| M06-001 | [GitHub Actions documentation](https://docs.github.com/en/actions) | Official Documentation | Beginner-Intermediate | Free |
| M06-004 | [Azure Pipelines documentation](https://learn.microsoft.com/en-us/azure/devops/pipelines/) | Official Documentation | Beginner-Intermediate | Free |
| M11-007 | [Azure DevOps documentation](https://learn.microsoft.com/en-us/azure/devops/) | Official Documentation | Beginner-Intermediate | Freemium |
| M10-006 | [AWS Free Tier](https://aws.amazon.com/free/) | Reference / Tool | Beginner | Free (registration required) |
| M11-008 | [Azure for Students (and Azure free account)](https://azure.microsoft.com/en-us/free/students/) | Reference / Tool | Beginner | Free (registration required) |

**Projects:** [B4](../22_GitHub_Projects/README.md#b4), [B5](../22_GitHub_Projects/README.md#b5), [B6](../22_GitHub_Projects/README.md#b6)

**Exit criteria:** Deploys containers to a cloud service through a pipeline using OIDC auth.

## Stage 4: Advanced technologies

**Focus:** IaC, managed Kubernetes, cloud networking and observability.

| ID | Resource | Type | Level | Cost |
|---|---|---|---|---|
| M09-001 | [Terraform documentation](https://developer.hashicorp.com/terraform/docs) | Official Documentation | Beginner-Intermediate | Free |
| M09-002 | [HashiCorp Terraform tutorials](https://developer.hashicorp.com/terraform/tutorials) | Tutorial / Guide | Beginner | Free content (cloud usage may cost) |
| M09-011 | [Fundamentals of Bicep (Microsoft Learn learning path)](https://learn.microsoft.com/en-us/training/paths/fundamentals-bicep/) | Course / Structured Programme | Beginner-Intermediate | Free |
| M08-014 | [Amazon EKS Best Practices Guide](https://docs.aws.amazon.com/eks/latest/best-practices/introduction.html) | Official Documentation | Intermediate-Advanced | Free |
| M08-016 | [AKS baseline architecture (Azure Architecture Center)](https://learn.microsoft.com/en-us/azure/architecture/reference-architectures/containers/aks/baseline-aks) | Official Documentation | Intermediate-Advanced | Free |
| M08-017 | [Google Kubernetes Engine (GKE) documentation](https://docs.cloud.google.com/kubernetes-engine/docs) | Official Documentation | Intermediate-Advanced | Free |
| M08-010 | [Helm documentation](https://helm.sh/docs/) | Official Documentation | Intermediate | Free |
| M09-018 | [Argo CD documentation](https://argo-cd.readthedocs.io/en/stable/) | Official Documentation | Intermediate | Free |
| M14-001 | [Prometheus documentation](https://prometheus.io/docs/introduction/overview/) | Official Documentation | Intermediate | Free |
| M10-003 | [AWS Well-Architected Framework](https://docs.aws.amazon.com/wellarchitected/latest/framework/welcome.html) | Standard / Framework | Intermediate-Advanced | Free |
| M11-005 | [Azure Well-Architected Framework](https://learn.microsoft.com/en-us/azure/well-architected/) | Standard / Framework | Intermediate-Advanced | Free |

**Projects:** [I1](../22_GitHub_Projects/README.md#i1), [I3](../22_GitHub_Projects/README.md#i3), [I7](../22_GitHub_Projects/README.md#i7)

**Exit criteria:** Provisions a managed cluster and network with IaC; deploys with Helm/GitOps.

## Stage 5: Real-world projects

**Focus:** Cloud DevOps projects.

| ID | Resource | Type | Level | Cost |
|---|---|---|---|---|
| M08-015 | [EKS Workshop](https://www.eksworkshop.com/) | Hands-on Lab / Platform | Intermediate | Free content (cloud usage may cost) |
| M22-001 | [The Cloud Resume Challenge](https://cloudresumechallenge.dev/) | Project / Challenge | Beginner-Intermediate | Free |
| M09-004 | [terraform-aws-modules (production-grade AWS modules)](https://github.com/terraform-aws-modules) | GitHub Repository / Project | Intermediate-Advanced | Free |
| M08-022 | [Online Boutique (microservices-demo)](https://github.com/GoogleCloudPlatform/microservices-demo) | GitHub Repository / Project | Intermediate-Advanced | Free |
| M10-004 | [AWS Workshops (AWS Builder Center)](https://builder.aws.com/build/workshops) | Hands-on Lab / Platform | Intermediate-Advanced | Free content (cloud usage may cost) |

**Projects:** [I9](../22_GitHub_Projects/README.md#i9), [A1](../22_GitHub_Projects/README.md#a1), [A2](../22_GitHub_Projects/README.md#a2)

**Exit criteria:** Multi-environment cloud platform with CI/CD, IaC and monitoring.

## Stage 6: Production engineering

**Focus:** Security, reliability and cost in production.

| ID | Resource | Type | Level | Cost |
|---|---|---|---|---|
| M06-011 | [GitHub Actions: Secure use reference (security hardening)](https://docs.github.com/en/actions/reference/security/secure-use) | Official Documentation | Intermediate-Advanced | Free |
| M13-016 | [Trivy documentation](https://trivy.dev/) | Official Documentation | Intermediate | Free |
| M13-017 | [Checkov documentation](https://www.checkov.io/) | Official Documentation | Intermediate | Free |
| M20-005 | [Disaster Recovery of Workloads on AWS: Recovery in the Cloud](https://docs.aws.amazon.com/whitepapers/latest/disaster-recovery-workloads-on-aws/disaster-recovery-workloads-on-aws.html) | Research Paper / Whitepaper | Intermediate-Advanced | Free |
| M19-001 | [FinOps Framework (FinOps Foundation)](https://www.finops.org/framework/) | Standard / Framework | Beginner-Intermediate | Free |
| M19-004 | [Infracost](https://www.infracost.io/docs/) | Official Documentation | Intermediate | Freemium |
| M15-006 | [PagerDuty Incident Response Guide](https://docs.pagerduty.com/ops-guides/incident-response-guide) | Tutorial / Guide | Beginner-Intermediate | Free |
| M20-001 | [DORA capabilities catalog and metrics](https://dora.dev/capabilities/) | Standard / Framework | Intermediate | Free |

**Projects:** [I6](../22_GitHub_Projects/README.md#i6), [A9](../22_GitHub_Projects/README.md#a9)

**Exit criteria:** Secured, monitored, cost-tagged environments with DR and incident runbooks.

## Stage 7: Job readiness

**Focus:** Interview and certification preparation.

| ID | Resource | Type | Level | Cost |
|---|---|---|---|---|
| M25-001 | [DevOps Exercises (interview questions and exercises)](https://github.com/bregman-arie/devops-exercises) | GitHub Repository / Project | All levels | Free |
| M21-001 | [KodeKloud Engineer (real-world DevOps task simulator)](https://engineer.kodekloud.com/) | Hands-on Lab / Platform | Beginner-Intermediate | Freemium |
| M18-005 | [The System Design Primer](https://github.com/donnemartin/system-design-primer) | GitHub Repository / Project | Intermediate-Advanced | Free |
| M27-001 | [CNCF certification curricula (KCNA, CKA, CKAD, CKS, KCSA and more)](https://github.com/cncf/curriculum) | Reference / Tool | Intermediate-Advanced | Free |

**Exit criteria:** Optional: AWS DevOps Engineer Professional / AZ-400 / CKA after hands-on experience.

## What employers expect by level

- **Junior (0-2 years):** Solid Linux, networking, Git and scripting; can build and debug CI pipelines and Dockerfiles; has deployed something real to a cloud; follows runbooks and escalates well. Portfolio projects matter more than certificates at product companies; in Indian IT services, an associate-level cloud certification often helps pass HR screening.
- **Mid-level (3-6 years):** Owns services or pipelines end to end; designs IaC modules and Kubernetes deployments; participates in on-call and leads incident resolution; improves reliability, security and cost; mentors juniors.
- **Senior (7+ years):** Designs platforms and architectures across teams; sets standards (golden paths, SLOs, security baselines); leads major incidents and postmortems; makes build-vs-buy and multi-cloud trade-offs; influences roadmap with data (DORA, cost, reliability). System-design and leadership interviews dominate.

See also: [Certifications guide](../27_Certifications/README.md) · [Interview preparation](../25_Interview_Preparation/README.md) · [Job market analysis](../00_Master_Research/Job_Market_Skills_Analysis.md)
