# Infrastructure Engineer - Learning Path

> Stage 1 (absolute beginner) to Stage 7 (job-ready) · Last verified: 2026-11-11 · Part of the DevOps / SRE / Cloud / Platform Engineering learning catalogue

Runs and automates core infrastructure: Linux and Windows servers, Active Directory, DNS/DHCP, virtualization, storage, backup/DR, high availability, patching and hardening, increasingly in hybrid cloud.

- **Core (mandatory):** Linux and Windows Server administration, PowerShell and Bash, networking, Active Directory, virtualization (VMware/Hyper-V/Proxmox), backup and recovery, monitoring, Ansible, one cloud for hybrid scenarios.
- **Optional / specialisation:** Kubernetes, Terraform, clustering depth, storage-vendor specialisation, VMware certifications.

## Stage 1: Absolute fundamentals

**Focus:** How computers, operating systems and networks work; first steps with Linux and Windows.

| ID | Resource | Type | Level | Cost |
|---|---|---|---|---|
| M01-002 | [Crash Course Computer Science (PBS Digital Studios)](https://www.youtube.com/playlist?list=PL8dPuuaLjXtNlUrzyH5r6jN9ulIgZBpdo) | Video Course | Beginner | Free |
| M01-009 | [Professor Messer CompTIA A+ Training Course (Core 1)](https://www.professormesser.com/free-a-plus-training/220-1201/220-1201-video/220-1201-training-course/) | Video Course | Beginner | Free |
| M01-004 | [The Missing Semester of Your CS Education](https://missing.csail.mit.edu/) | Course / Structured Programme | Beginner | Free |
| M01-005 | [Red Hat Topics (DevOps, virtualization, containers, storage and more)](https://www.redhat.com/en/topics) | Tutorial / Guide | Beginner | Free |
| M02-001 | [Linux Journey](https://labex.io/linuxjourney) | Tutorial / Guide | Beginner | Free |

**Exit criteria:** Explains hardware, OS and networking basics; navigates Linux and Windows confidently.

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

**Focus:** Windows Server, PowerShell, AD and virtualization.

| ID | Resource | Type | Level | Cost |
|---|---|---|---|---|
| M02-015 | [Windows Server documentation](https://learn.microsoft.com/en-us/windows-server/) | Official Documentation | Beginner-Intermediate | Free |
| M02-016 | [PowerShell documentation](https://learn.microsoft.com/en-us/powershell/) | Official Documentation | Beginner-Intermediate | Free |
| M02-017 | [Under The Wire (PowerShell wargames)](https://underthewire.tech/) | Hands-on Lab / Platform | Beginner-Intermediate | Free |
| M17-001 | [Active Directory Domain Services overview](https://learn.microsoft.com/en-us/windows-server/identity/ad-ds/get-started/virtual-dc/active-directory-domain-services-overview) | Official Documentation | Beginner-Intermediate | Free |
| M17-002 | [Hyper-V on Windows Server documentation](https://learn.microsoft.com/en-us/windows-server/virtualization/hyper-v/) | Official Documentation | Beginner-Intermediate | Free |
| M17-004 | [Proxmox VE documentation](https://pve.proxmox.com/wiki/Main_Page) | Official Documentation | Beginner-Intermediate | Freemium |
| M02-011 | [Red Hat Enterprise Linux documentation](https://docs.redhat.com/en/documentation/red_hat_enterprise_linux/) | Official Documentation | Intermediate-Advanced | Free |
| M02-010 | [systemd documentation (systemd.io and man pages)](https://systemd.io/) | Official Documentation | Intermediate | Free |
| M03-011 | [nftables wiki (Linux firewalling)](https://wiki.nftables.org/) | Official Documentation | Intermediate | Free |
| M03-009 | [Wireshark User's Guide](https://www.wireshark.org/docs/wsug_html_chunked/) | Official Documentation | Intermediate | Free |

**Projects:** [B1](../22_GitHub_Projects/README.md#b1), [B6](../22_GitHub_Projects/README.md#b6)

**Exit criteria:** Builds a home lab with AD, DNS, DHCP and VMs; automates admin tasks with PowerShell.

## Stage 4: Advanced technologies

**Focus:** Automation, HA, backups and monitoring.

| ID | Resource | Type | Level | Cost |
|---|---|---|---|---|
| M09-006 | [Ansible documentation](https://docs.ansible.com/) | Official Documentation | Beginner-Intermediate | Free |
| M09-008 | [Red Hat Interactive Labs (Ansible, RHEL, OpenShift)](https://www.redhat.com/en/interactive-labs) | Hands-on Lab / Platform | Beginner-Intermediate | Free (registration required) |
| M17-003 | [VMware Hands-on Labs](https://labs.hol.vmware.com/HOL) | Hands-on Lab / Platform | Intermediate-Advanced | Free (registration required) |
| M17-005 | [ClusterLabs Pacemaker documentation (incl. Clusters from Scratch)](https://clusterlabs.org/projects/pacemaker/doc/) | Official Documentation | Advanced | Free |
| M17-006 | [Velero documentation (Kubernetes backup and restore)](https://velero.io/docs/) | Official Documentation | Intermediate-Advanced | Free |
| M14-001 | [Prometheus documentation](https://prometheus.io/docs/introduction/overview/) | Official Documentation | Intermediate | Free |
| M14-002 | [Grafana documentation and tutorials](https://grafana.com/docs/grafana/latest/) | Official Documentation | Beginner-Intermediate | Free |
| M13-006 | [CIS Benchmarks](https://www.cisecurity.org/cis-benchmarks) | Standard / Framework | Intermediate | Free (registration required) |
| M09-001 | [Terraform documentation](https://developer.hashicorp.com/terraform/docs) | Official Documentation | Beginner-Intermediate | Free |

**Projects:** [I4](../22_GitHub_Projects/README.md#i4), [I8](../22_GitHub_Projects/README.md#i8)

**Exit criteria:** Automates configuration and patching; builds an HA service; tests restores.

## Stage 5: Real-world projects

**Focus:** Infrastructure projects.

| ID | Resource | Type | Level | Cost |
|---|---|---|---|---|
| M09-007 | [Ansible for DevOps examples (Jeff Geerling)](https://github.com/geerlingguy/ansible-for-devops) | GitHub Repository / Project | Intermediate | Free |
| M08-001 | [Kubernetes documentation](https://kubernetes.io/docs/home/) | Official Documentation | Beginner-Intermediate | Free |
| M07-002 | [Docker: Get started guides and workshop](https://docs.docker.com/get-started/) | Tutorial / Guide | Beginner | Free |
| M11-001 | [Microsoft Azure documentation](https://learn.microsoft.com/en-us/azure/) | Official Documentation | Beginner-Intermediate | Free |

**Projects:** [I5](../22_GitHub_Projects/README.md#i5), [I7](../22_GitHub_Projects/README.md#i7)

**Exit criteria:** Hybrid lab with monitoring, automated patching and documented DR.

## Stage 6: Production engineering

**Focus:** Operations, change management and audits.

| ID | Resource | Type | Level | Cost |
|---|---|---|---|---|
| M15-001 | [Site Reliability Engineering (the Google SRE book)](https://sre.google/sre-book/table-of-contents/) | Book | Intermediate-Advanced | Free |
| M15-006 | [PagerDuty Incident Response Guide](https://docs.pagerduty.com/ops-guides/incident-response-guide) | Tutorial / Guide | Beginner-Intermediate | Free |
| M20-004 | [Run Book template (Skelton Thatcher)](https://github.com/SkeltonThatcher/run-book-template) | GitHub Repository / Project | Intermediate | Free |
| M20-005 | [Disaster Recovery of Workloads on AWS: Recovery in the Cloud](https://docs.aws.amazon.com/whitepapers/latest/disaster-recovery-workloads-on-aws/disaster-recovery-workloads-on-aws.html) | Research Paper / Whitepaper | Intermediate-Advanced | Free |
| M20-006 | [Prowler (open-source cloud security auditing)](https://github.com/prowler-cloud/prowler) | GitHub Repository / Project | Intermediate | Free |

**Projects:** [A8](../22_GitHub_Projects/README.md#a8)

**Exit criteria:** Writes runbooks, runs a change with rollback plan, completes a hardening audit.

## Stage 7: Job readiness

**Focus:** Interview preparation.

| ID | Resource | Type | Level | Cost |
|---|---|---|---|---|
| M25-001 | [DevOps Exercises (interview questions and exercises)](https://github.com/bregman-arie/devops-exercises) | GitHub Repository / Project | All levels | Free |
| M02-014 | [SadServers: Linux troubleshooting scenarios](https://sadservers.com/) | Hands-on Lab / Platform | Intermediate-Advanced | Freemium |
| M21-001 | [KodeKloud Engineer (real-world DevOps task simulator)](https://engineer.kodekloud.com/) | Hands-on Lab / Platform | Beginner-Intermediate | Freemium |

**Exit criteria:** Passes Linux/Windows troubleshooting and networking interviews; optional RHCSA / AZ-104 / CCNA.

## What employers expect by level

- **Junior (0-2 years):** Solid Linux, networking, Git and scripting; can build and debug CI pipelines and Dockerfiles; has deployed something real to a cloud; follows runbooks and escalates well. Portfolio projects matter more than certificates at product companies; in Indian IT services, an associate-level cloud certification often helps pass HR screening.
- **Mid-level (3-6 years):** Owns services or pipelines end to end; designs IaC modules and Kubernetes deployments; participates in on-call and leads incident resolution; improves reliability, security and cost; mentors juniors.
- **Senior (7+ years):** Designs platforms and architectures across teams; sets standards (golden paths, SLOs, security baselines); leads major incidents and postmortems; makes build-vs-buy and multi-cloud trade-offs; influences roadmap with data (DORA, cost, reliability). System-design and leadership interviews dominate.

See also: [Certifications guide](../27_Certifications/README.md) · [Interview preparation](../25_Interview_Preparation/README.md) · [Job market analysis](../00_Master_Research/Job_Market_Skills_Analysis.md)
