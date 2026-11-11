# Site Reliability Engineer - Learning Path

> Stage 1 (absolute beginner) to Stage 7 (job-ready) · Last verified: 2026-11-11 · Part of the DevOps / SRE / Cloud / Platform Engineering learning catalogue

Keeps services reliable at scale using software engineering: SLOs and error budgets, observability, incident response, capacity, performance and resilient design. Product companies expect strong coding, Linux and networking depth and system design.

- **Core (mandatory):** Linux internals and troubleshooting, networking, Python or Go, Kubernetes, observability (Prometheus/Grafana/OpenTelemetry), SLOs, incident management, distributed systems and system design.
- **Optional / specialisation:** Chaos engineering tooling, eBPF/performance engineering, service mesh, specific databases/queues.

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

**Focus:** Go/Python depth, containers, Kubernetes and monitoring basics.

| ID | Resource | Type | Level | Cost |
|---|---|---|---|---|
| M04-005 | [A Tour of Go](https://go.dev/tour/) | Tutorial / Guide | Beginner-Intermediate | Free |
| M04-006 | [Go by Example](https://gobyexample.com/) | Reference / Tool | Beginner-Intermediate | Free |
| M04-004 | [Exercism (Python, Go, Bash and 70+ language tracks)](https://exercism.org/) | Hands-on Lab / Platform | Beginner-Intermediate | Free (registration required) |
| M07-002 | [Docker: Get started guides and workshop](https://docs.docker.com/get-started/) | Tutorial / Guide | Beginner | Free |
| M08-003 | [Introduction to Kubernetes (LFS158)](https://training.linuxfoundation.org/training/introduction-to-kubernetes/) | Course / Structured Programme | Beginner | Free (registration required) |
| M08-001 | [Kubernetes documentation](https://kubernetes.io/docs/home/) | Official Documentation | Beginner-Intermediate | Free |
| M14-001 | [Prometheus documentation](https://prometheus.io/docs/introduction/overview/) | Official Documentation | Intermediate | Free |
| M14-002 | [Grafana documentation and tutorials](https://grafana.com/docs/grafana/latest/) | Official Documentation | Beginner-Intermediate | Free |
| M15-004 | [Introduction to DevOps and Site Reliability Engineering (LFS162)](https://training.linuxfoundation.org/training/introduction-to-devops-and-site-reliability-engineering-lfs162/) | Course / Structured Programme | Beginner | Free (registration required) |
| M03-006 | [MDN Web Docs: HTTP](https://developer.mozilla.org/en-US/docs/Web/HTTP) | Official Documentation | Beginner-Intermediate | Free |
| M03-007 | [The Illustrated TLS 1.3 Connection](https://tls13.xargs.org/) | Tutorial / Guide | Intermediate | Free |

**Projects:** [B4](../22_GitHub_Projects/README.md#b4), [B5](../22_GitHub_Projects/README.md#b5)

**Exit criteria:** Writes non-trivial Go/Python tools; runs apps on Kubernetes; builds dashboards and alerts.

## Stage 4: Advanced technologies

**Focus:** SRE principles, observability, distributed systems and performance.

| ID | Resource | Type | Level | Cost |
|---|---|---|---|---|
| M15-001 | [Site Reliability Engineering (the Google SRE book)](https://sre.google/sre-book/table-of-contents/) | Book | Intermediate-Advanced | Free |
| M15-002 | [The Site Reliability Workbook](https://sre.google/workbook/table-of-contents/) | Book | Intermediate-Advanced | Free |
| M15-005 | [The Art of SLOs (Google workshop materials)](https://sre.google/resources/practices-and-processes/art-of-slos/) | Course / Structured Programme | Intermediate | Free |
| M14-004 | [OpenTelemetry documentation](https://opentelemetry.io/docs/) | Official Documentation | Intermediate | Free |
| M14-003 | [Grafana Loki documentation](https://grafana.com/docs/loki/latest/) | Official Documentation | Intermediate | Free |
| M02-013 | [Brendan Gregg: Linux Performance](https://www.brendangregg.com/linuxperf.html) | Reference / Tool | Advanced | Free |
| M18-002 | [Distributed Systems lecture notes (Martin Kleppmann, University of Cambridge)](https://www.cl.cam.ac.uk/teaching/2122/ConcDisSys/dist-sys-notes.pdf) | Book | Intermediate-Advanced | Free |
| M10-005 | [The Amazon Builders' Library](https://builder.aws.com/learn/topics/builders-library) | Research Paper / Whitepaper | Advanced | Free |
| M18-004 | [The Raft Consensus Algorithm (paper, visualisation and resources)](https://raft.github.io/) | Research Paper / Whitepaper | Advanced | Free |
| M08-005 | [Kubernetes The Hard Way](https://github.com/kelseyhightower/kubernetes-the-hard-way) | GitHub Repository / Project | Advanced | Free |
| M08-006 | [A visual guide on troubleshooting Kubernetes deployments](https://learnkube.com/troubleshooting-deployments) | Tutorial / Guide | Intermediate | Free |

**Projects:** [I2](../22_GitHub_Projects/README.md#i2), [I5](../22_GitHub_Projects/README.md#i5)

**Exit criteria:** Defines SLIs/SLOs, writes burn-rate alerts, explains replication/consensus trade-offs, diagnoses performance with the USE method.

## Stage 5: Real-world projects

**Focus:** Reliability projects.

| ID | Resource | Type | Level | Cost |
|---|---|---|---|---|
| M14-005 | [OpenTelemetry Demo (Astronomy Shop)](https://github.com/open-telemetry/opentelemetry-demo) | GitHub Repository / Project | Intermediate-Advanced | Free |
| M14-012 | [kube-prometheus (Prometheus Operator stack for Kubernetes)](https://github.com/prometheus-operator/kube-prometheus) | GitHub Repository / Project | Intermediate-Advanced | Free |
| M15-010 | [Chaos Mesh documentation](https://chaos-mesh.org/docs/) | Official Documentation | Intermediate-Advanced | Free |
| M15-011 | [Grafana k6 documentation (load testing)](https://grafana.com/docs/k6/latest/) | Official Documentation | Intermediate | Free |
| M08-021 | [Online Boutique (microservices-demo)](https://github.com/GoogleCloudPlatform/microservices-demo) | GitHub Repository / Project | Intermediate-Advanced | Free |
| M18-001 | [MIT 6.5840 (formerly 6.824): Distributed Systems](https://pdos.csail.mit.edu/6.824/) | Course / Structured Programme | Advanced | Free |

**Projects:** [A5](../22_GitHub_Projects/README.md#a5), [A7](../22_GitHub_Projects/README.md#a7), [I8](../22_GitHub_Projects/README.md#i8)

**Exit criteria:** Shows a service meeting its SLOs under load and fault injection, with dashboards and runbooks.

## Stage 6: Production engineering

**Focus:** Incident response, postmortems, capacity and DR.

| ID | Resource | Type | Level | Cost |
|---|---|---|---|---|
| M15-006 | [PagerDuty Incident Response Guide](https://docs.pagerduty.com/ops-guides/incident-response-guide) | Tutorial / Guide | Beginner-Intermediate | Free |
| M15-007 | [Post-mortems collection (Dan Luu)](https://github.com/danluu/post-mortems) | GitHub Repository / Project | Intermediate-Advanced | Free |
| M15-008 | [How Complex Systems Fail (Richard I. Cook)](https://how.complexsystems.fail/) | Research Paper / Whitepaper | Intermediate-Advanced | Free |
| M15-009 | [Principles of Chaos Engineering](https://principlesofchaos.org/) | Standard / Framework | Intermediate-Advanced | Free |
| M08-007 | [Kubernetes Failure Stories](https://k8s.af/) | Engineering Blog / Case Study | Intermediate-Advanced | Free |
| M20-005 | [Disaster Recovery of Workloads on AWS: Recovery in the Cloud](https://docs.aws.amazon.com/whitepapers/latest/disaster-recovery-workloads-on-aws/disaster-recovery-workloads-on-aws.html) | Research Paper / Whitepaper | Intermediate-Advanced | Free |
| M20-003 | [AWS Operational Readiness Reviews (ORR)](https://docs.aws.amazon.com/wellarchitected/latest/operational-readiness-reviews/wa-operational-readiness-reviews.html) | Standard / Framework | Intermediate-Advanced | Free |
| M15-003 | [Building Secure and Reliable Systems](https://google.github.io/building-secure-and-reliable-systems/raw/toc.html) | Book | Advanced | Free |

**Projects:** [A8](../22_GitHub_Projects/README.md#a8)

**Exit criteria:** Runs a game day and writes a blameless postmortem; explains RTO/RPO strategies and launch readiness.

## Stage 7: Job readiness

**Focus:** Interview preparation.

| ID | Resource | Type | Level | Cost |
|---|---|---|---|---|
| M02-014 | [SadServers: Linux troubleshooting scenarios](https://sadservers.com/) | Hands-on Lab / Platform | Intermediate-Advanced | Freemium |
| M18-005 | [The System Design Primer](https://github.com/donnemartin/system-design-primer) | GitHub Repository / Project | Intermediate-Advanced | Free |
| M15-002 | [The Site Reliability Workbook](https://sre.google/workbook/table-of-contents/) | Book | Intermediate-Advanced | Free |
| M25-001 | [DevOps Exercises (interview questions and exercises)](https://github.com/bregman-arie/devops-exercises) | GitHub Repository / Project | All levels | Free |
| M25-002 | [Tech Interview Handbook](https://www.techinterviewhandbook.org/) | Tutorial / Guide | Intermediate-Advanced | Free |
| M15-012 | [School of SRE (LinkedIn)](https://linkedin.github.io/school-of-sre/) | Course / Structured Programme | Beginner-Intermediate | Free |

**Exit criteria:** Solves timed Linux troubleshooting, a coding round and a non-abstract large system design (NALSD) problem.

## What employers expect by level

- **Junior (0-2 years):** Solid Linux, networking, Git and scripting; can build and debug CI pipelines and Dockerfiles; has deployed something real to a cloud; follows runbooks and escalates well. Portfolio projects matter more than certificates at product companies; in Indian IT services, an associate-level cloud certification often helps pass HR screening.
- **Mid-level (3-6 years):** Owns services or pipelines end to end; designs IaC modules and Kubernetes deployments; participates in on-call and leads incident resolution; improves reliability, security and cost; mentors juniors.
- **Senior (7+ years):** Designs platforms and architectures across teams; sets standards (golden paths, SLOs, security baselines); leads major incidents and postmortems; makes build-vs-buy and multi-cloud trade-offs; influences roadmap with data (DORA, cost, reliability). System-design and leadership interviews dominate.

See also: [Certifications guide](../27_Certifications/README.md) · [Interview preparation](../25_Interview_Preparation/README.md) · [Job market analysis](../00_Master_Research/Job_Market_Skills_Analysis.md)
