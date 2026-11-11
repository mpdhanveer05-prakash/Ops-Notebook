# 02 - Linux & Operating Systems

> Module guide · Last verified: 2026-11-11 · Part of the DevOps / SRE / Cloud / Platform Engineering learning catalogue

## Subject overview

Linux is the operating system of the cloud, containers and Kubernetes. Fluency in the shell, permissions, processes, services, logs and troubleshooting is the single most consistently requested skill in DevOps/SRE job descriptions. Windows Server and PowerShell matter for infrastructure and Azure-heavy roles.

## Important concepts

- Filesystem hierarchy, paths, links, permissions (chmod/chown, umask, sudo)
- Users, groups and authentication
- Processes, signals, systemd units, timers and journald
- Package management (apt/dnf), repositories
- Bash scripting: variables, quoting, conditionals, loops, functions, exit codes
- Networking commands (ip, ss, dig, curl, tcpdump)
- Disk, memory and CPU troubleshooting (df, du, free, vmstat, iostat, top)
- Log analysis (journalctl, /var/log, grep/awk/sed)
- Kernel basics: namespaces, cgroups, sysctl
- Windows Server roles and PowerShell automation

## Recommended learning order

Work through these in order (sorted by learning stage, then difficulty, theory before practice):

| ID | Resource | Type | Level | Nature | Cost | Stage | Why |
|---|---|---|---|---|---|---|---|
| M02-001 | [Linux Journey](https://labex.io/linuxjourney) | Tutorial / Guide | Beginner | Combined | Free | Stage 1-2 | Short, sequenced lessons with quizzes that make Linux approachable for absolute beginners |
| M02-003 | [Introduction to Linux (LFS101)](https://training.linuxfoundation.org/training/introduction-to-linux/) | Course / Structured Programme | Beginner | Combined | Free (registration required) | Stage 1-2 | Official, comprehensive and free from the organisation behind Linux; roughly 60 hours spanning Debian, Red Hat and SUSE families |
| M02-005 | [The Linux Command Line (William Shotts)](https://linuxcommand.org/) | Book | Beginner | Combined | Free | Stage 1-2 | Classic beginner-friendly book, legally free to download under Creative Commons |
| M02-004 | [OverTheWire: Bandit](https://overthewire.org/wargames/bandit/) | Hands-on Lab / Platform | Beginner | Practical | Free | Stage 1-2 | Free, gamified, real-shell practice that builds the investigative mindset needed for troubleshooting |
| M02-002 | [Linux Upskill Challenge](https://linuxupskillchallenge.org/) | Course / Structured Programme | Beginner | Practical | Free | Stage 2 | Month-long hands-on course built around operating your own VM server, mirroring real sysadmin work |
| M02-006 | [GNU Bash Reference Manual](https://www.gnu.org/software/bash/manual/) | Official Documentation | Beginner-Intermediate | Theoretical | Free | Stage 2-3 | The authoritative reference for Bash semantics, essential when scripts behave unexpectedly |
| M02-007 | [Greg's Wiki BashGuide (with Bash FAQ & Pitfalls)](https://mywiki.wooledge.org/BashGuide) | Tutorial / Guide | Beginner-Intermediate | Combined | Free | Stage 2-3 | Community-standard guide that teaches correct Bash, complemented by the famous Bash Pitfalls and FAQ pages |
| M02-012 | [Ubuntu Server documentation](https://ubuntu.com/server/docs/) | Official Documentation | Beginner-Intermediate | Combined | Free | Stage 2-4 | Official docs for the most widely deployed Linux on public clouds, including tutorials and how-to guides |
| M02-015 | [Windows Server documentation](https://learn.microsoft.com/en-us/windows-server/) | Official Documentation | Beginner-Intermediate | Combined | Free | Stage 2-5 | Authoritative docs for the server OS that still dominates enterprise infrastructure |
| M02-016 | [PowerShell documentation](https://learn.microsoft.com/en-us/powershell/) | Official Documentation | Beginner-Intermediate | Combined | Free | Stage 2-4 | Official docs and learning content for the automation shell used across Windows and Azure |
| M02-008 | [ShellCheck (shell script linter)](https://www.shellcheck.net/) | Reference / Tool | Beginner-Intermediate | Practical | Free | Stage 2-5 | Industry-standard linter; every warning links to an explanation, so it teaches good scripting while you work |
| M02-017 | [Under The Wire (PowerShell wargames)](https://underthewire.tech/) | Hands-on Lab / Platform | Beginner-Intermediate | Practical | Free | Stage 2-3 | Rare free hands-on PowerShell practice environment: the Windows counterpart to OverTheWire |
| M02-010 | [systemd documentation (systemd.io and man pages)](https://systemd.io/) | Official Documentation | Intermediate | Theoretical | Free | Stage 2-4 | Authoritative source for the init and service manager used by virtually every modern distribution |
| M02-009 | [ArchWiki](https://wiki.archlinux.org/) | Reference / Tool | Intermediate-Advanced | Combined | Free | Stage 3-6 | Widely regarded as the best Linux reference wiki; most pages apply to any distribution |
| M02-011 | [Red Hat Enterprise Linux documentation](https://docs.redhat.com/en/documentation/red_hat_enterprise_linux/) | Official Documentation | Intermediate-Advanced | Combined | Free | Stage 3-6 | Authoritative enterprise Linux documentation used across banks, telcos and IT services; maps to RHCSA/RHCE |
| M02-014 | [SadServers: Linux troubleshooting scenarios](https://sadservers.com/) | Hands-on Lab / Platform | Intermediate-Advanced | Practical | Freemium | Stage 3-7 | Browser-accessible broken VMs (often called LeetCode for Linux) that mirror troubleshooting interviews and on-call work |
| M02-013 | [Brendan Gregg: Linux Performance](https://www.brendangregg.com/linuxperf.html) | Reference / Tool | Advanced | Combined | Free | Stage 4-6 | The definitive free collection on Linux performance from the industry's best-known performance engineer |

### Also relevant (primary home in another module)

| ID | Resource | Type | Level | Cost |
|---|---|---|---|---|
| M04-008 | [Learn X in Y Minutes (YAML, JSON, Bash, Python, Go, HCL and more)](https://learnxinyminutes.com/) | Reference / Tool | Beginner | Free |
| M01-004 | [The Missing Semester of Your CS Education](https://missing.csail.mit.edu/) | Course / Structured Programme | Beginner | Free |
| M03-012 | [SSH Essentials: Working with SSH Servers, Clients, and Keys](https://www.digitalocean.com/community/tutorials/ssh-essentials-working-with-ssh-servers-clients-and-keys) | Tutorial / Guide | Beginner | Free |
| M01-003 | [Operating Systems: Three Easy Pieces (OSTEP)](https://pages.cs.wisc.edu/~remzi/OSTEP/) | Book | Beginner-Intermediate | Free |
| M17-001 | [Active Directory Domain Services overview](https://learn.microsoft.com/en-us/windows-server/identity/ad-ds/get-started/virtual-dc/active-directory-domain-services-overview) | Official Documentation | Beginner-Intermediate | Free |
| M04-009 | [jq Manual](https://jqlang.org/manual/) | Official Documentation | Beginner-Intermediate | Free |
| M09-008 | [Red Hat Interactive Labs (Ansible, RHEL, OpenShift)](https://www.redhat.com/en/interactive-labs) | Hands-on Lab / Platform | Beginner-Intermediate | Free (registration required) |
| M07-005 | [Podman documentation](https://docs.podman.io/en/latest/) | Official Documentation | Beginner-Intermediate | Free |
| M21-001 | [KodeKloud Engineer (real-world DevOps task simulator)](https://engineer.kodekloud.com/) | Hands-on Lab / Platform | Beginner-Intermediate | Freemium |
| M07-008 | [Containers From Scratch (Liz Rice, GOTO 2018)](https://www.youtube.com/watch?v=8fi7uSYlOdc) | Video Course | Intermediate | Free |

**Coverage:** 5 theoretical · 9 practical · 13 combined; 9 official docs/standards; 9 with hands-on practice.

## Practical exercises

1. Finish OverTheWire Bandit levels 0-20
2. Write a Bash script that checks disk usage and emails/logs a warning above 80% (lint it with ShellCheck)
3. Create a systemd service and timer for your script; inspect logs with journalctl
4. Solve 10 SadServers scenarios and write down your debugging steps
5. Harden SSH on a VM (keys only, no root login, fail2ban/ufw)
6. Automate a Windows task (user creation or log export) in PowerShell

## Related projects

- **B1 - Linux server administration home lab** (Beginner) - see [22_GitHub_Projects](../22_GitHub_Projects/README.md#b1)
- **B2 - Bash + Python automation toolkit** (Beginner) - see [22_GitHub_Projects](../22_GitHub_Projects/README.md#b2)

## Career relevance

Core for every path; deepest for SRE and Infrastructure Engineer (troubleshooting rounds), PowerShell/Windows for Infrastructure and Azure-focused Cloud roles.

## Core vs optional

Mandatory: CLI, permissions, processes, systemd, Bash, troubleshooting. Optional/specialisation: kernel internals, performance engineering (SRE), Windows Server/PowerShell (Infrastructure, Azure).

## Outdated-tutorial warnings

If a tutorial predates these changes, adjust accordingly (full list: [Deprecated_And_Changed_Technologies.md](../00_Master_Research/Deprecated_And_Changed_Technologies.md)):

- **Windows Server Update Services (WSUS)** (Deprecated, 2024-09-20 (no further development)): Plan for cloud-based update management (e.g. Windows Autopatch/Intune for clients, Azure Update Manager for servers); WSUS and Configuration Manager integration keep working.
- **CentOS Linux 7 / CentOS Stream 8** (Retired, 2024-06-30): Rocky Linux or AlmaLinux (RHEL-compatible), RHEL (no-cost developer subscription), or CentOS Stream 9/10 (upstream of RHEL).
- **VMware ESXi free edition (vSphere Hypervisor)** (Changed, 2024-02-12 (removed); 2025-04-10 (8.0U3e free edition)): For home labs: free ESXi 8.0U3e (no support, feature limits), Proxmox VE or KVM/libvirt. VMUG Advantage lab licences now require a VCP certification (2026).
- **VMware Workstation Pro / Fusion Pro** (Changed, 2024-11-11): Download from the Broadcom Support Portal (free account); alternatives VirtualBox, Hyper-V, UTM.
- **Ubuntu 20.04 LTS (Focal Fossa)** (Retired, 2025-05-31): Use Ubuntu 22.04 or 24.04 LTS (cgroup v2 by default).
- **Windows Server 2012 / 2012 R2** (Retired, 2023-10-10 (ESU ended 2026-10-13)): Windows Server 2022 or 2025.
- **Windows 10** (Retired, 2025-10-14): Windows 11 (WSL2 for Linux labs) or a supported LTSC edition.
- **Amazon Linux 2 (and EKS AL2 AMIs)** (Retired, 2025-11-26 (EKS AL2 AMIs); 2026-06-30 (AL2)): Amazon Linux 2023 (dnf; no amazon-linux-extras; no EPEL) or Bottlerocket for EKS nodes.
