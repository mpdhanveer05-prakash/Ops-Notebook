# C02 Course Overview: Linux Administration from Scratch

> Draft · 2026-11-11 · Companion to `syllabus.yaml`

## The problem space

Cloud instances, container images, Kubernetes nodes, CI runners, network appliances and most databases run on Linux. When something goes wrong in production, the engineer on call ends up in a Linux shell asking the same questions: is the service running, what do the logs say, is the disk full, who can read this file, can I reach the next machine? An engineer who answers those questions quickly and safely is useful on day one, whatever the job title says.

Most Linux courses teach commands one by one and leave diagnosis to the end, if at all. This course is designed the other way round: every module teaches a slice of administration and then hands the learner a server broken in exactly that slice, with only a symptom to start from.

## Where it sits in the curriculum

| Before | This course | After |
|---|---|---|
| C01 (VMs, processes, services, client-server, in outline) | C02, Part B, core on all seven paths | C06 Bash, C05 Python, C09 Git, C12 Docker, C14 Ansible, C15 Kubernetes, C24 Infrastructure |

C02 **owns** Linux administration, Linux security and hardening basics, systemd, Linux performance tools and the Linux boot process (`Curriculum_Design_Principles.md` §4). Later courses refresh these in a paragraph and link to the lesson here; C24 adds fleet-scale hardening (CIS).

## What the job market says

From the 381 postings analysed on 2026-11-11 (`00_Master_Research/Job_Market_Skills_Analysis.md`):

| Signal | International | India | What we did about it |
|---|---|---|---|
| Troubleshooting / debugging | 43.8% | 61.0% (core) | Seven broken-environment labs plus a timed break-fix validation (C02-SV2) |
| Linux named explicitly | 26.8% (38% of SRE roles) | 41.0% | Treated as mandatory: it is under-counted because employers assume it |
| Bash / shell | (inside automation asks) | 39.0% | Shell from L03, introductory Bash in L24; depth in C06 |
| Incident response / on-call | 47.1% / 38.8% | 55.2% | Every troubleshooting lab ends with an incident note |
| IAM / RBAC / least privilege | 17.8% | 31.4% | Users, sudo, permissions, ACLs and MAC taught as least-privilege design, not just commands |

The research also notes that junior roles are scarce and "tested on fundamentals (coding, troubleshooting) rather than tool stacks", and that SadServers-style break-fix rounds mirror interviews. So C02 is the longest foundation course, and most of its depth goes into services, logs, storage, permissions, networking and recovery.

## What learners build

- A two-server lab (**ubu1** on Ubuntu Server 24.04 LTS, **rocky1** on Rocky Linux 9) that can be rebuilt from a cloud-init file.
- A small Brewbase stand-in, `brewbase-orders.service`: an orders-API stub run as a hardened systemd service under a dedicated account, with an environment file, resource limits, persistent logs and log rotation.
- A shared team directory with setgid, sticky bit and ACLs; a data disk and LVM volumes grown online.
- Static networking, name resolution and key-only SSH across both servers, with a host firewall and fail2ban.
- `onboard.sh`, an idempotent account-onboarding script that passes ShellCheck.
- A set of incident notes and a server runbook, which feed directly into project **P01 Linux administration environment** (the course capstone, seeded by research brief B1).

## How the course is taught

- **Problem first.** Each lesson opens with an operational situation ("the release went out but the site serves yesterday's menu", "orders fail intermittently and the server is slow").
- **Ubuntu primary, Rocky alongside.** Every lab runs on Ubuntu; steps that differ on the RHEL family (package tools, firewall, SELinux, log file names, sudo group, network configuration) are repeated on Rocky so learners can work for either kind of employer.
- **Theory and practice balance.** About 35% explanation and 65% hands-on. 24 of 25 lessons have a lab.
- **Lab tiers.** Everything runs in `local-vm`. Browser platforms (SadServers, Bandit) are optional extra practice listed in Further Reading.
- **Troubleshooting labs** (C02-LAB05, 08, 13, 17, 20, 23, 25) start from a setup script that introduces faults; the learner gets a symptom, not instructions, and may not restore a snapshot to "fix" it. Each produces an incident note. The same scenario bank feeds C02-SV2.
- **Build it small, then the real tool.** Learners run the stub with `nohup` before writing a unit file, rotate a log by hand before writing a logrotate policy, and copy keys manually before using `ssh-copy-id`.
- **Brewbase.** A stub of the `orders-api` (port 3000, `/healthz`) stands in for the real service until the reference application exists; directory names, accounts and ports follow `Reference_Application.md`.

## Deliberately out of scope (and who owns it)

| Topic | Treatment here | Owner |
|---|---|---|
| Bash in depth: quoting rules, error handling, functions, traps, testing | Introductory scripting only (L24) | C06 |
| Regular expressions, grep/sed/awk, jq/yq | `grep` for simple searches only | C06 |
| cron and systemd timers | Named; scheduling labs are in C06-L17/L18 | C06 |
| Protocols, subnetting, DNS internals, packet capture, firewall theory and nftables | Linux commands and host firewall basics only | C04 |
| Containers, namespaces and cgroups as container building blocks | cgroup v2 appears only as systemd resource control | C12 |
| Configuration management of many servers | "copy before edit" habits only | C14 |
| Fleet hardening (CIS benchmarks), RAID, SAN/NAS, backup engineering | Named with links | C24 |
| Performance methodology (USE/RED), capacity planning | Tools only | C22 |
| Centralised logging and metrics | Local logs only | C25 |
| Windows Server | Not covered | C03 |

## Currency notes

- **Distributions.** CentOS Linux 7 and CentOS Stream 8 are end of life (DEP-20); we use **Rocky Linux 9** for the RHEL family. Ubuntu 20.04 is out of standard support (DEP-40a); we use **Ubuntu Server 24.04 LTS**. Amazon Linux 2 reached end of life in 2026 (DEP-58); L01 tells learners to expect Amazon Linux 2023 (`dnf`, no `amazon-linux-extras`) in AWS courses.
- **cgroup v2.** cgroup v1 is in maintenance mode and Kubernetes now refuses it by default (DEP-06). Both lab distributions use cgroup v2; L11 teaches systemd resource controls on it.
- **Repositories move.** L09 teaches the current `signed-by` keyring and deb822 `.sources` approach (no `apt-key`) and uses the move from `apt.kubernetes.io` to `pkgs.k8s.io` (DEP-45) as an example of why repository definitions go stale.
- **Legacy tools.** `ifconfig`, `netstat` and `route` are shown only to recognise them in old tutorials; labs use `ip` and `ss`.
- **Ubuntu 24.04 specifics.** SSH uses socket activation (`ssh.socket`), which changes how a port change takes effect; L19 covers it.

## Assessment approach

Lesson knowledge checks are formative. Competence is shown by four skill validations: building a server to a specification (C02-SV1, junior), a 60-minute break-fix with three unseen faults (C02-SV2, intermediate), growing storage live (C02-SV3, junior) and writing a read-only account-audit script (C02-SV4, junior). The capstone is project P01.

## Quality and honesty

This syllabus is a **draft**. No lesson, lab or break script exists yet and nothing has been executed. Hour estimates are design targets; they will be checked when labs are run and recorded with the date, OS and tool versions (`Curriculum_Design_Principles.md` §10).
