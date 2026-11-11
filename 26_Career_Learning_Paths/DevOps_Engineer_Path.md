# DevOps Engineer - Learning Path

> Stage 1 (absolute beginner) to Stage 7 (job-ready) · Last verified: 2026-11-11 · Part of the DevOps / SRE / Cloud / Platform Engineering learning catalogue

Builds and automates the path from code to production: CI/CD, containers, Kubernetes, infrastructure as code, cloud and monitoring. The broadest of the seven roles and the most common job title, especially in India.

- **Core (mandatory):** Linux, Bash, Python, Git, one CI tool (GitHub Actions/GitLab CI/Jenkins/Azure DevOps), Docker, Kubernetes, Terraform, Ansible, one cloud (AWS or Azure), Prometheus/Grafana.
- **Optional / specialisation:** Second cloud, Go, service mesh, Argo Rollouts, Nexus/Artifactory administration, Pulumi.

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

**Focus:** CI/CD, containers and one cloud.

| ID | Resource | Type | Level | Cost |
|---|---|---|---|---|
| M06-001 | [GitHub Actions documentation](https://docs.github.com/en/actions) | Official Documentation | Beginner-Intermediate | Free |
| M06-002 | [GitLab CI/CD documentation](https://docs.gitlab.com/ci/) | Official Documentation | Beginner-Intermediate | Free |
| M06-003 | [Jenkins User Documentation (Pipeline)](https://www.jenkins.io/doc/) | Official Documentation | Beginner-Intermediate | Free |
| M06-005 | [Continuous Integration (Martin Fowler)](https://martinfowler.com/articles/continuousIntegration.html) | Tutorial / Guide | Beginner | Free |
| M07-002 | [Docker: Get started guides and workshop](https://docs.docker.com/get-started/) | Tutorial / Guide | Beginner | Free |
| M07-004 | [Docker: Building best practices](https://docs.docker.com/build/building/best-practices/) | Official Documentation | Intermediate | Free |
| M07-003 | [Docker Compose documentation](https://docs.docker.com/compose/) | Official Documentation | Beginner-Intermediate | Free |
| M07-010 | [Docker Tutorial for Beginners: Full Course (TechWorld with Nana)](https://www.youtube.com/watch?v=3c-iBn73dDE) | Video Course | Beginner | Free |
| M10-002 | [AWS Skill Builder](https://skillbuilder.aws/) | Course / Structured Programme | Beginner | Freemium |
| M10-001 | [AWS Documentation](https://docs.aws.amazon.com/) | Official Documentation | Beginner-Intermediate | Free |
| M11-002 | [Azure Fundamentals: Describe cloud concepts (Microsoft Learn, AZ-900 path)](https://learn.microsoft.com/en-us/training/paths/microsoft-azure-fundamentals-describe-cloud-concepts/) | Course / Structured Programme | Beginner | Free |

**Projects:** [B4](../22_GitHub_Projects/README.md#b4), [B5](../22_GitHub_Projects/README.md#b5), [B6](../22_GitHub_Projects/README.md#b6)

**Exit criteria:** Builds a pipeline that tests and ships a container image; deploys an app on a cloud VM securely.

## Stage 4: Advanced technologies

**Focus:** Kubernetes, IaC, configuration management and observability.

| ID | Resource | Type | Level | Cost |
|---|---|---|---|---|
| M08-003 | [Introduction to Kubernetes (LFS158)](https://training.linuxfoundation.org/training/introduction-to-kubernetes/) | Course / Structured Programme | Beginner | Free (registration required) |
| M08-001 | [Kubernetes documentation](https://kubernetes.io/docs/home/) | Official Documentation | Beginner-Intermediate | Free |
| M08-019 | [Kubernetes Tutorial for Beginners: Full Course in 4 Hours (TechWorld with Nana)](https://www.youtube.com/watch?v=X48VuDVv0do) | Video Course | Beginner | Free |
| M08-004 | [Killercoda interactive scenarios](https://killercoda.com/) | Hands-on Lab / Platform | Beginner-Intermediate | Freemium |
| M08-010 | [Helm documentation](https://helm.sh/docs/) | Official Documentation | Intermediate | Free |
| M08-011 | [Kustomize: declarative management of Kubernetes objects](https://kubernetes.io/docs/tasks/manage-kubernetes-objects/kustomization/) | Official Documentation | Intermediate | Free |
| M09-001 | [Terraform documentation](https://developer.hashicorp.com/terraform/docs) | Official Documentation | Beginner-Intermediate | Free |
| M09-002 | [HashiCorp Terraform tutorials](https://developer.hashicorp.com/terraform/tutorials) | Tutorial / Guide | Beginner | Free content (cloud usage may cost) |
| M09-006 | [Ansible documentation](https://docs.ansible.com/) | Official Documentation | Beginner-Intermediate | Free |
| M09-018 | [Argo CD documentation](https://argo-cd.readthedocs.io/en/stable/) | Official Documentation | Intermediate | Free |
| M14-001 | [Prometheus documentation](https://prometheus.io/docs/introduction/overview/) | Official Documentation | Intermediate | Free |
| M14-002 | [Grafana documentation and tutorials](https://grafana.com/docs/grafana/latest/) | Official Documentation | Beginner-Intermediate | Free |

**Projects:** [I2](../22_GitHub_Projects/README.md#i2), [I3](../22_GitHub_Projects/README.md#i3), [I4](../22_GitHub_Projects/README.md#i4)

**Exit criteria:** Deploys an app to Kubernetes with Helm, provisions infra with Terraform modules and remote state, configures servers with Ansible roles.

## Stage 5: Real-world projects

**Focus:** End-to-end portfolio projects.

| ID | Resource | Type | Level | Cost |
|---|---|---|---|---|
| M07-009 | [Example Voting App (Docker samples)](https://github.com/dockersamples/example-voting-app) | GitHub Repository / Project | Beginner-Intermediate | Free |
| M08-021 | [Online Boutique (microservices-demo)](https://github.com/GoogleCloudPlatform/microservices-demo) | GitHub Repository / Project | Intermediate-Advanced | Free |
| M06-012 | [Jenkins Zero to Hero (Abhishek Veeramalla)](https://github.com/iam-veeramalla/Jenkins-Zero-To-Hero) | GitHub Repository / Project | Beginner-Intermediate | Free |
| M07-011 | [DevOps Directive Docker Course](https://github.com/sidpalas/devops-directive-docker-course) | GitHub Repository / Project | Beginner-Intermediate | Free |
| M09-004 | [terraform-aws-modules (production-grade AWS modules)](https://github.com/terraform-aws-modules) | GitHub Repository / Project | Intermediate-Advanced | Free |
| M22-001 | [The Cloud Resume Challenge](https://cloudresumechallenge.dev/) | Project / Challenge | Beginner-Intermediate | Free |
| M26-001 | [roadmap.sh DevOps Roadmap (with project ideas)](https://roadmap.sh/devops) | Roadmap / Curriculum | All levels | Free |

**Projects:** [I1](../22_GitHub_Projects/README.md#i1), [I5](../22_GitHub_Projects/README.md#i5), [I6](../22_GitHub_Projects/README.md#i6), [I9](../22_GitHub_Projects/README.md#i9), [A3](../22_GitHub_Projects/README.md#a3)

**Exit criteria:** Two or three documented, working projects in public repos with diagrams and READMEs.

## Stage 6: Production engineering

**Focus:** Production readiness, incidents, security and delivery metrics.

| ID | Resource | Type | Level | Cost |
|---|---|---|---|---|
| M06-011 | [GitHub Actions: Secure use reference (security hardening)](https://docs.github.com/en/actions/reference/security/secure-use) | Official Documentation | Intermediate-Advanced | Free |
| M06-010 | [OWASP Top 10 CI/CD Security Risks](https://owasp.org/projects/top-10-cicd-security-risks) | Standard / Framework | Intermediate-Advanced | Free |
| M13-016 | [Trivy documentation](https://trivy.dev/) | Official Documentation | Intermediate | Free |
| M15-001 | [Site Reliability Engineering (the Google SRE book)](https://sre.google/sre-book/table-of-contents/) | Book | Intermediate-Advanced | Free |
| M15-006 | [PagerDuty Incident Response Guide](https://docs.pagerduty.com/ops-guides/incident-response-guide) | Tutorial / Guide | Beginner-Intermediate | Free |
| M20-001 | [DORA capabilities catalog and metrics](https://dora.dev/capabilities/) | Standard / Framework | Intermediate | Free |
| M20-005 | [Disaster Recovery of Workloads on AWS: Recovery in the Cloud](https://docs.aws.amazon.com/whitepapers/latest/disaster-recovery-workloads-on-aws/disaster-recovery-workloads-on-aws.html) | Research Paper / Whitepaper | Intermediate-Advanced | Free |
| M20-004 | [Run Book template (Skelton Thatcher)](https://github.com/SkeltonThatcher/run-book-template) | GitHub Repository / Project | Intermediate | Free |

**Projects:** [I8](../22_GitHub_Projects/README.md#i8), [A8](../22_GitHub_Projects/README.md#a8)

**Exit criteria:** Can explain rollback strategy, secrets handling, an incident you simulated, and your project's DORA metrics.

## Stage 7: Job readiness

**Focus:** Interview preparation and certification (optional).

| ID | Resource | Type | Level | Cost |
|---|---|---|---|---|
| M25-001 | [DevOps Exercises (interview questions and exercises)](https://github.com/bregman-arie/devops-exercises) | GitHub Repository / Project | All levels | Free |
| M02-014 | [SadServers: Linux troubleshooting scenarios](https://sadservers.com/) | Hands-on Lab / Platform | Intermediate-Advanced | Freemium |
| M21-001 | [KodeKloud Engineer (real-world DevOps task simulator)](https://engineer.kodekloud.com/) | Hands-on Lab / Platform | Beginner-Intermediate | Freemium |
| M25-002 | [Tech Interview Handbook](https://www.techinterviewhandbook.org/) | Tutorial / Guide | Intermediate-Advanced | Free |
| M18-005 | [The System Design Primer](https://github.com/donnemartin/system-design-primer) | GitHub Repository / Project | Intermediate-Advanced | Free |
| M27-001 | [CNCF certification curricula (KCNA, CKA, CKAD, CKS, KCSA and more)](https://github.com/cncf/curriculum) | Reference / Tool | Intermediate-Advanced | Free |

**Exit criteria:** Passes mock troubleshooting and pipeline-design interviews; optional CKA / AWS SAA / AZ-104 / Terraform Associate.

## What employers expect by level

- **Junior (0-2 years):** Solid Linux, networking, Git and scripting; can build and debug CI pipelines and Dockerfiles; has deployed something real to a cloud; follows runbooks and escalates well. Portfolio projects matter more than certificates at product companies; in Indian IT services, an associate-level cloud certification often helps pass HR screening.
- **Mid-level (3-6 years):** Owns services or pipelines end to end; designs IaC modules and Kubernetes deployments; participates in on-call and leads incident resolution; improves reliability, security and cost; mentors juniors.
- **Senior (7+ years):** Designs platforms and architectures across teams; sets standards (golden paths, SLOs, security baselines); leads major incidents and postmortems; makes build-vs-buy and multi-cloud trade-offs; influences roadmap with data (DORA, cost, reliability). System-design and leadership interviews dominate.

See also: [Certifications guide](../27_Certifications/README.md) · [Interview preparation](../25_Interview_Preparation/README.md) · [Job market analysis](../00_Master_Research/Job_Market_Skills_Analysis.md)
