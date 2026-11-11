# Platform Engineer - Learning Path

> Stage 1 (absolute beginner) to Stage 7 (job-ready) · Last verified: 2026-11-11 · Part of the DevOps / SRE / Cloud / Platform Engineering learning catalogue

Builds the internal developer platform: self-service infrastructure, golden paths, CI/CD templates, Kubernetes platforms, GitOps and developer portals, run as a product for internal developers.

- **Core (mandatory):** Kubernetes (deep), Terraform/IaC, GitOps (Argo CD/Flux), CI/CD templating, Go or Python, observability, policy as code, developer-experience and product thinking.
- **Optional / specialisation:** Backstage plugin development (TypeScript), Crossplane, operators, service mesh, multi-cluster management.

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

**Focus:** Containers, Kubernetes, CI/CD and IaC.

| ID | Resource | Type | Level | Cost |
|---|---|---|---|---|
| M07-002 | [Docker: Get started guides and workshop](https://docs.docker.com/get-started/) | Tutorial / Guide | Beginner | Free |
| M08-003 | [Introduction to Kubernetes (LFS158)](https://training.linuxfoundation.org/training/introduction-to-kubernetes/) | Course / Structured Programme | Beginner | Free (registration required) |
| M08-001 | [Kubernetes documentation](https://kubernetes.io/docs/home/) | Official Documentation | Beginner-Intermediate | Free |
| M08-010 | [Helm documentation](https://helm.sh/docs/) | Official Documentation | Intermediate | Free |
| M08-011 | [Kustomize: declarative management of Kubernetes objects](https://kubernetes.io/docs/tasks/manage-kubernetes-objects/kustomization/) | Official Documentation | Intermediate | Free |
| M06-001 | [GitHub Actions documentation](https://docs.github.com/en/actions) | Official Documentation | Beginner-Intermediate | Free |
| M09-001 | [Terraform documentation](https://developer.hashicorp.com/terraform/docs) | Official Documentation | Beginner-Intermediate | Free |
| M04-005 | [A Tour of Go](https://go.dev/tour/) | Tutorial / Guide | Beginner-Intermediate | Free |
| M01-007 | [The Twelve-Factor App](https://12factor.net/) | Standard / Framework | Beginner-Intermediate | Free |

**Projects:** [B4](../22_GitHub_Projects/README.md#b4), [B5](../22_GitHub_Projects/README.md#b5), [I2](../22_GitHub_Projects/README.md#i2)

**Exit criteria:** Packages and deploys apps to Kubernetes via CI; writes reusable Terraform modules.

## Stage 4: Advanced technologies

**Focus:** GitOps, policy, operators and platform concepts.

| ID | Resource | Type | Level | Cost |
|---|---|---|---|---|
| M09-018 | [Argo CD documentation](https://argo-cd.readthedocs.io/en/stable/) | Official Documentation | Intermediate | Free |
| M09-019 | [Flux documentation](https://fluxcd.io/flux/) | Official Documentation | Intermediate | Free |
| M09-017 | [OpenGitOps principles](https://opengitops.dev/) | Standard / Framework | Beginner-Intermediate | Free |
| M13-024 | [Kyverno documentation and policy library](https://kyverno.io/docs/) | Official Documentation | Intermediate | Free |
| M09-015 | [Open Policy Agent (OPA) documentation](https://www.openpolicyagent.org/docs/) | Official Documentation | Intermediate-Advanced | Free |
| M08-013 | [The Kubebuilder Book (Operators and CRDs)](https://book.kubebuilder.io/) | Book | Advanced | Free |
| M16-008 | [Crossplane documentation](https://docs.crossplane.io/latest/) | Official Documentation | Advanced | Free |
| M16-001 | [CNCF Platforms White Paper](https://tag-app-delivery.cncf.io/whitepapers/platforms/) | Research Paper / Whitepaper | Intermediate | Free |
| M16-006 | [What I Talk About When I Talk About Platforms (Evan Bottcher)](https://martinfowler.com/articles/talk-about-platforms.html) | Tutorial / Guide | Intermediate | Free |
| M16-005 | [Team Topologies (key concepts)](https://teamtopologies.com/key-concepts) | Book | Intermediate-Advanced | Paid |

**Projects:** [I3](../22_GitHub_Projects/README.md#i3), [A3](../22_GitHub_Projects/README.md#a3)

**Exit criteria:** Runs GitOps across environments; enforces guardrails with policy; explains platform-as-a-product.

## Stage 5: Real-world projects

**Focus:** Platform projects.

| ID | Resource | Type | Level | Cost |
|---|---|---|---|---|
| M16-003 | [Backstage documentation](https://backstage.io/docs/overview/what-is-backstage) | Official Documentation | Intermediate-Advanced | Free |
| M16-007 | [Platform Engineering on Kubernetes: companion repository (Mauricio Salatino)](https://github.com/salaboy/platforms-on-k8s) | GitHub Repository / Project | Advanced | Free |
| M08-020 | [podinfo (sample Go microservice for Kubernetes)](https://github.com/stefanprodan/podinfo) | GitHub Repository / Project | Intermediate | Free |
| M08-021 | [Online Boutique (microservices-demo)](https://github.com/GoogleCloudPlatform/microservices-demo) | GitHub Repository / Project | Intermediate-Advanced | Free |
| M24-003 | [How We Use Golden Paths to Solve Fragmentation in Our Software Ecosystem (Spotify)](https://engineering.atspotify.com/2020/08/how-we-use-golden-paths-to-solve-fragmentation-in-our-software-ecosystem/) | Engineering Blog / Case Study | Intermediate | Free |

**Projects:** [A2](../22_GitHub_Projects/README.md#a2), [A6](../22_GitHub_Projects/README.md#a6)

**Exit criteria:** Delivers a working golden path and self-service capability with documentation for 'internal users'.

## Stage 6: Production engineering

**Focus:** Operating the platform: reliability, security, cost and measurement.

| ID | Resource | Type | Level | Cost |
|---|---|---|---|---|
| M16-002 | [CNCF Platform Engineering Maturity Model](https://tag-app-delivery.cncf.io/whitepapers/platform-eng-maturity-model/) | Standard / Framework | Intermediate-Advanced | Free |
| M20-001 | [DORA capabilities catalog and metrics](https://dora.dev/capabilities/) | Standard / Framework | Intermediate | Free |
| M08-018 | [Kubernetes Security Checklist (with Pod Security Standards)](https://kubernetes.io/docs/concepts/security/security-checklist/) | Official Documentation | Intermediate | Free |
| M08-014 | [Amazon EKS Best Practices Guide](https://docs.aws.amazon.com/eks/latest/best-practices/introduction.html) | Official Documentation | Intermediate-Advanced | Free |
| M19-003 | [OpenCost](https://opencost.io/) | Official Documentation | Intermediate-Advanced | Free |
| M15-002 | [The Site Reliability Workbook](https://sre.google/workbook/table-of-contents/) | Book | Intermediate-Advanced | Free |

**Projects:** [A9](../22_GitHub_Projects/README.md#a9)

**Exit criteria:** Defines platform SLOs and adoption metrics; manages upgrades, multi-tenancy and cost allocation.

## Stage 7: Job readiness

**Focus:** Interview preparation.

| ID | Resource | Type | Level | Cost |
|---|---|---|---|---|
| M18-005 | [The System Design Primer](https://github.com/donnemartin/system-design-primer) | GitHub Repository / Project | Intermediate-Advanced | Free |
| M25-001 | [DevOps Exercises (interview questions and exercises)](https://github.com/bregman-arie/devops-exercises) | GitHub Repository / Project | All levels | Free |
| M16-004 | [PlatformEngineering.org (community, blog and resources)](https://platformengineering.org/) | Community / Newsletter | Intermediate-Advanced | Freemium |
| M24-012 | [CNCF YouTube channel (KubeCon + CloudNativeCon talks)](https://www.youtube.com/@cncf) | Conference Talks | Intermediate-Advanced | Free |
| M27-001 | [CNCF certification curricula (KCNA, CKA, CKAD, CKS, KCSA and more)](https://github.com/cncf/curriculum) | Reference / Tool | Intermediate-Advanced | Free |

**Exit criteria:** Can present a platform design, its trade-offs and how you would measure developer experience.

## What employers expect by level

- **Junior (0-2 years):** Solid Linux, networking, Git and scripting; can build and debug CI pipelines and Dockerfiles; has deployed something real to a cloud; follows runbooks and escalates well. Portfolio projects matter more than certificates at product companies; in Indian IT services, an associate-level cloud certification often helps pass HR screening.
- **Mid-level (3-6 years):** Owns services or pipelines end to end; designs IaC modules and Kubernetes deployments; participates in on-call and leads incident resolution; improves reliability, security and cost; mentors juniors.
- **Senior (7+ years):** Designs platforms and architectures across teams; sets standards (golden paths, SLOs, security baselines); leads major incidents and postmortems; makes build-vs-buy and multi-cloud trade-offs; influences roadmap with data (DORA, cost, reliability). System-design and leadership interviews dominate.

See also: [Certifications guide](../27_Certifications/README.md) · [Interview preparation](../25_Interview_Preparation/README.md) · [Job market analysis](../00_Master_Research/Job_Market_Skills_Analysis.md)
