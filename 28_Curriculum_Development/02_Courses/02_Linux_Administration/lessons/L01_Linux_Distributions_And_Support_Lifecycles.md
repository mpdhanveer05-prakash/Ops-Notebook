---
id: C02-L01
course: C02
module: C02-M1
title: Linux, distributions and support lifecycles
level: foundation
type: concept
estimated_minutes: 75
prerequisites: [C01-L03]
environment: local
cost: "Free"
tools: ["Any Linux shell: the c01-ubuntu VM from C01-L05, WSL2, or ubu1/rocky1 once built in C02-L02 (cat, uname, hostnamectl)", "A web browser for the vendors' release and lifecycle pages", "Python 3 (optional, section 7.3)"]
diagrams: [C02-D01]
labs: []
deprecations: [DEP-20, DEP-40a, DEP-58]
status: draft
last_reviewed: 2026-11-12
validated_on: null
---

# Linux, distributions and support lifecycles

## 1. Lesson introduction

On your first week in an operations team you are handed a runbook for "the reporting server". Step 3 says `sudo yum install epel-release`, step 5 says `service httpd restart`, and the server it describes runs CentOS 7. A colleague asks you to build a replacement. Which Linux should it run? Will the runbook still work? Is CentOS 7 even allowed on the network any more?

None of those questions are about commands. They are about **which Linux** you are looking at, **who supports it**, and **for how long**. Linux is not one product: it is a kernel that dozens of organisations package into **distributions**, each with its own tools, release rhythm and end-of-support date. Engineers who can read a distribution's identity in ten seconds, and who know its support date without searching, avoid three expensive mistakes: following a tutorial written for a system that no longer exists, building new servers on a release that is about to lose security updates, and running an unpatched machine for months because nobody noticed it had reached end of life.

This lesson gives you that map. You will separate the Linux kernel from the distribution built on it, compare the two families this course uses (Ubuntu, from the Debian family, and Rocky Linux, from the Red Hat family), learn how release models and support lifecycles work, and practise spotting tutorials that are out of date. In the next lesson you build one server of each family.

**The problem this lesson solves:** without a clear model of distributions and lifecycles, every Linux instruction you find looks equally valid. With it, you can tell in seconds whether an instruction fits your server, and you can justify the release you choose for a new one.

## 2. Prerequisites

| You need to be able to... | Taught in |
|---|---|
| Explain what an operating system and its kernel do, and the difference between kernel space and user space | [C01-L03 Operating systems](../../01_IT_Fundamentals/lessons/L03_Operating_Systems_The_Software_In_Charge.md), sections 4.1-4.2 |
| Name the main operating system families and explain why end-of-life matters | C01-L03, sections 4.9-4.10 |
| Open a terminal in a Linux VM or WSL and run a command | [C01-L05](../../01_IT_Fundamentals/lessons/L05_Install_And_Configure_Your_First_Virtual_Machine.md), [C01-L07](../../01_IT_Fundamentals/lessons/L07_Files_And_Filesystems.md) |

**Refresher (from C01-L03).** The **kernel** is the part of the operating system that runs with full hardware privileges: it schedules processes, manages memory, drives devices and enforces permissions. Everything else, including the shell and every command you type, runs in **user space** and asks the kernel for services through system calls.

**Self-check:**
1. Is the program `ls` part of the kernel or part of user space?
2. If an operating system release has reached "end of life", what stops arriving?
3. Name one Linux distribution you have already used.

Answers: (1) user space; it is an ordinary program that asks the kernel for directory contents. (2) Security fixes and other updates from the vendor. (3) Ubuntu 24.04 Desktop, if you built `c01-ubuntu` in C01-L05.

## 3. Learning objectives

After this lesson you will be able to:

1. **Distinguish** the Linux kernel from a Linux distribution and **name** what a distribution adds (userland, package manager and repositories, installer, init system, defaults, updates and a support lifecycle).
2. **Compare** the Debian/Ubuntu and RHEL/Rocky/AlmaLinux families by package format, release model and typical employer, and **place** SUSE, Alpine and Amazon Linux 2023 on the same map.
3. **Determine** the support end date of a distribution release from its vendor's lifecycle page and **justify** choosing a long-term support (LTS) release for servers.
4. **Identify** outdated tutorials by the distribution versions and tools they use, and **name** the current replacements.
5. **Read** `/etc/os-release` and `uname -r` to identify any Linux machine's distribution, version and kernel.

## 4. Conceptual explanation

### 4.1 The kernel and the distribution

**Linux**, strictly, is only the **kernel**: the program first written by Linus Torvalds in 1991 and now developed by thousands of contributors at kernel.org. A kernel on its own cannot do anything useful for a person. It has no shell to type into, no `ls`, no web server, no way to install software. You cannot download "Linux" and install it.

What you install is a **distribution** (or **distro**): an organisation's tested, packaged collection of the kernel plus everything needed to make a working system. A distribution adds:

| Layer | What it is | Example (Ubuntu 24.04 / Rocky Linux 9) |
|---|---|---|
| **Userland** | The basic programs around the kernel: shell, core file utilities, C library, compiler toolchain | Bash, GNU coreutils (`ls`, `cp`), glibc |
| **Package format and manager** | A file format for software plus a tool that installs, upgrades and removes it with its dependencies | `.deb` with `apt` / `.rpm` with `dnf` |
| **Repositories** | Signed online collections of packages the vendor builds and patches | `archive.ubuntu.com` / Rocky BaseOS and AppStream |
| **Installer** | The program that partitions disks and copies the system | Subiquity / Anaconda |
| **Init system and services** | The first process (PID 1) and the way services are started | systemd on both |
| **Defaults and policy** | Default configuration, filesystem, security framework, firewall tool | ext4, AppArmor, ufw / XFS, SELinux, firewalld |
| **Updates and a lifecycle** | Security fixes for a published period, then end of life | Ubuntu 24.04 to 2029 / Rocky 9 to 2032 |

Much of the userland comes from the **GNU project**, which began in 1983 to build a free Unix-like system and had most of the tools (shell, compiler, core utilities) before Linux existed. The kernel filled the missing piece. That is why you will sometimes read "GNU/Linux": the name credits both. Not every Linux system uses GNU tools. **Alpine Linux** uses the small **musl** C library and **BusyBox** (one program that provides many commands), and **Android** uses the Linux kernel with Google's own userland. Both are Linux by kernel, but most of the commands in this course behave differently or are missing there.

**Why this matters to an administrator.** The kernel is nearly the same everywhere; almost everything you touch day to day (package commands, configuration file locations, log file names, firewall tools, security frameworks) is decided by the distribution. "How do I install a package on Linux?" has no answer until you know which distribution.

### 4.2 Open-source licences, in outline

Linux distributions are built from **open-source software**: programs whose source code is published under a licence that lets anyone use, study, change and share them. Licences fall into two broad groups:

- **Copyleft** licences, chiefly the **GNU General Public License (GPL)**, allow all of that, but anyone who *distributes* a changed version must also make its source available under the same licence. The Linux kernel is under **GPL version 2**; most GNU tools are under **GPL version 3**.
- **Permissive** licences, such as **MIT**, **BSD** and **Apache 2.0**, allow reuse, even in closed products, with few conditions beyond keeping the copyright notice.

For an administrator the practical points are simple. You may run open-source software on as many servers as you like without paying. What companies like Canonical and Red Hat sell is not the right to run the software but **support, certification and update services**: Red Hat Enterprise Linux needs a subscription; Ubuntu is free, with a paid (and, for personal use on up to five machines, free) **Ubuntu Pro** subscription that extends security coverage. Licence *compliance* questions (what you must publish when your company ships modified software) belong to legal and security teams; C21 touches them under software supply chain.

### 4.3 The distribution families

Hundreds of distributions exist, but almost all descend from a handful of **families**. Members of a family share a package format, a package manager and many conventions, so skills move between them easily.

| Family | Main members | Package format / manager | Typical employers and uses |
|---|---|---|---|
| **Debian** | Debian, **Ubuntu** (Server, Desktop, cloud images), Linux Mint | `.deb` / `apt` (low level: `dpkg`) | Start-ups, SaaS and web companies, most public-cloud VM images, Ubuntu-based container images, many Kubernetes nodes |
| **Red Hat (RHEL)** | Fedora, CentOS Stream, **Red Hat Enterprise Linux**, **Rocky Linux**, **AlmaLinux**, Oracle Linux | `.rpm` / `dnf` (older: `yum`; low level: `rpm`) | Banks, telecoms, government, large enterprises, vendors that certify their software on RHEL; very common in Indian enterprise and services companies |
| **SUSE** | SUSE Linux Enterprise Server (SLES), openSUSE Leap, openSUSE Tumbleweed | `.rpm` / `zypper` | Enterprises running SAP and some European industry |
| **Alpine** | Alpine Linux | `.apk` / `apk` | Small container base images; rarely a full server |
| **Amazon Linux** | **Amazon Linux 2023** (AL2023) | `.rpm` / `dnf` | AWS-only; the default Amazon Linux image on EC2. Based on Fedora, so it feels like the Red Hat family |
| **Arch** | Arch Linux and derivatives | `pkg.tar.zst` / `pacman` | Enthusiast desktops; famous for its documentation (the ArchWiki) |

**How the Red Hat family fits together today.** This is the family whose history confuses most learners, so here it is in order:

1. **Fedora** is the fast-moving community distribution where new technology appears first.
2. **CentOS Stream** is the development branch of the next RHEL minor release: changes land there shortly *before* they appear in RHEL. It is useful for testing but changes continuously.
3. **Red Hat Enterprise Linux (RHEL)** is the commercial, supported product, released from that work.
4. **Rocky Linux** (run by the Rocky Enterprise Software Foundation) and **AlmaLinux** (run by the AlmaLinux OS Foundation) are free, community-built distributions **compatible with RHEL**. Rocky aims to match RHEL bug for bug; AlmaLinux, since 2023, aims for application binary compatibility (software built for RHEL runs on it) and builds from CentOS Stream and other public sources. For an administrator both behave like RHEL: the same `dnf`, `systemctl`, SELinux, firewalld and file locations.

Until 2021 the free RHEL rebuild was **CentOS Linux**. Section 4.6 explains what happened to it and why this course uses Rocky Linux 9.

### 4.4 Release models: LTS, point releases and rolling

A **release model** is a distribution's plan for when new versions appear and how long each is maintained.

- **Long-term support (LTS) releases** are maintained, with security fixes only, for many years. Packages keep the same major versions for the whole life of the release, so a server built today behaves the same in three years. **Ubuntu** publishes an LTS every two years in April: 22.04, 24.04, 26.04. Version numbers are the year and month (`24.04` = April 2024) and each release has a codename (24.04 is *Noble Numbat*, written `noble` in configuration files).
- **Interim releases** (Ubuntu 24.10, 25.04, 25.10...) come out every six months between LTS releases and are supported for only **nine months**. They preview what the next LTS will contain. Never build a server on one.
- **Point releases** refresh an existing release without changing it: Ubuntu **24.04.1, 24.04.2 ... 24.04.5** are the same 24.04 with all updates so far baked into new installation media. Installing 24.04.5 and then updating gives the same system as installing 24.04.1 and updating.
- **Major and minor releases** are the Red Hat family's equivalent. **RHEL 9** (and Rocky 9) is a *major* release with a ten-year life; every six months or so a *minor* release (9.6, 9.7, 9.8...) adds updated packages and hardware support. A Rocky 9 server moves to the next minor release through normal `dnf upgrade`; there is no reinstall. Rocky supports only the **latest** minor release: when 9.8 appears, 9.7 receives no further fixes.
- **Rolling releases** have no versions at all: packages are updated continuously to the newest upstream version (Arch Linux, openSUSE Tumbleweed). Excellent for learning what is new, risky for a server that must behave the same tomorrow as today.
- **Continuously delivered (stream) releases** sit between the two: CentOS Stream gets changes continuously, but only those heading into the next RHEL minor release.

### 4.5 Support lifecycles and why servers run LTS

A **support lifecycle** is the vendor's published promise: until this date, we will fix security problems in this release. After the **end of life (EOL)** date, new vulnerabilities are still discovered, but nobody patches them for that release. An internet-facing server past EOL is a liability, and most security policies and audits forbid it.

Lifecycles have phases. The names differ by vendor; the idea is the same:

| Release | Released | Full / standard support until | Security-only support until | Notes |
|---|---|---|---|---|
| **Ubuntu 24.04 LTS** | April 2024 | **May 2029** (standard security maintenance, free) | May 2034 with **Ubuntu Pro** (Expanded Security Maintenance); Legacy add-on to May 2039 | This course's primary server |
| Ubuntu 26.04 LTS | April 2026 | May 2031 | May 2036 with Ubuntu Pro | Newer LTS; the course stays on 24.04 (see the note below) |
| Ubuntu interim releases | Every 6 months | 9 months | none | Not for servers |
| **Rocky Linux 9** | July 2022 (9.0); latest minor **9.8**, May 2026 | **31 May 2027** (active support: bug fixes and updates) | **31 May 2032** (security and maintenance fixes) | This course's RHEL-family server |
| Rocky Linux 10 | June 2025 | 31 May 2030 | 31 May 2035 | Newer major release |
| RHEL 9 | May 2022 | 31 May 2027 | 31 May 2032 (paid extension beyond) | Red Hat sells an Extended Life Cycle add-on; Rocky has no equivalent |
| Amazon Linux 2023 | March 2023 | 30 June 2027 | 30 June 2029 | AWS only |

Dates from the vendors' lifecycle pages, checked on 12 November 2026: `ubuntu.com/about/release-cycle`, `docs.rockylinux.org/releases/` and AWS's Amazon Linux 2023 support page. Canonical publishes Ubuntu dates as a month; when you need a single day (for a script or a spreadsheet), use the last day of that month and say so.

**Why servers run LTS releases.** A server's job is to keep doing the same thing reliably. An LTS release gives you:

- **Years of security fixes without disruptive change.** A security update to OpenSSH on Ubuntu 24.04 fixes the hole but keeps the same major version and configuration format, so it is safe to apply routinely.
- **Predictable upgrade planning.** You know today that 24.04 servers must be upgraded or replaced before May 2029 (or covered by Ubuntu Pro), so you can schedule the work instead of discovering it.
- **Ecosystem support.** Commercial software, cloud images, configuration-management roles and community answers target LTS releases first.

The cost is age: by the end of its life, an LTS release ships software several years old. Teams that need a newer language runtime install it separately (from a vendor repository or in a container) rather than abandoning LTS.

> **What changed.** Ubuntu 26.04 LTS was released in April 2026. This course deliberately stays on **24.04 LTS**, supported until 2029, so that every lesson, output and lab script matches one tested release. Almost everything transfers to 26.04 unchanged; lessons point out the differences that matter.

### 4.6 The retirements every engineer should know about

You will meet old tutorials, old runbooks and, sooner or later, old servers. These retirements explain most of them.

**CentOS Linux 7 and 8, and CentOS Stream 8 (DEP-20).** For years, **CentOS Linux** was a free rebuild of RHEL and the default server OS of many companies and most RHEL-family tutorials. In December 2020 Red Hat announced a change of direction: CentOS Linux 8 ended on 31 December 2021, CentOS Stream 8 ended on **31 May 2024** and CentOS Linux 7 reached end of life on **30 June 2024**. **CentOS Stream** continues (Stream 9 and 10), but as the development branch *ahead of* RHEL, not as a stable rebuild of it. **Rocky Linux** and **AlmaLinux** were created to fill the gap, and both publish migration tools from CentOS. Today a tutorial that installs CentOS 7 or 8 is out of date; new RHEL-family servers run RHEL, Rocky Linux or AlmaLinux 9 or 10.

**Ubuntu 20.04 LTS (DEP-40a).** Standard support for 20.04 *Focal Fossa* ended on **31 May 2025**. Machines still running it receive security fixes only through Ubuntu Pro (until 2030). Tutorials written for 20.04 often still work on 24.04, but not always: package names, default language versions, the installer and some defaults have changed.

**Amazon Linux 2 (DEP-58).** AWS ended support for Amazon Linux 2 on **30 June 2026** (Amazon EKS had already stopped publishing Amazon Linux 2 node images in November 2025). Its successor, **Amazon Linux 2023**, uses `dnf` and has no `amazon-linux-extras` command: software that AL2 installed through "extras" topics comes from ordinary `dnf` repositories in AL2023. The AWS course (C17) uses AL2023.

**Older Ubuntu LTS releases.** Ubuntu 18.04 (*bionic*) and 16.04 (*xenial*) are long out of standard support. Their codenames in a URL or configuration file (`focal`, `bionic`, `xenial`) are a quick clue that instructions are old.

### 4.7 Spotting an outdated tutorial

Before following any instruction, find **what system it was written for** and **when**. Look at the publication date, the prompts and outputs it shows, and the clues in this table.

| Clue in the tutorial | What it tells you | What to do today |
|---|---|---|
| "CentOS 7", "CentOS 8", `yum install` on CentOS | Written for a retired distribution | Use Rocky Linux 9 (or AlmaLinux 9) and `dnf install`. `yum` still works on Rocky 9 as another name for `dnf` |
| "Ubuntu 18.04 / 20.04", `bionic`, `focal` | Written for a release out of standard support | Check each step on 24.04; prefer instructions that name 24.04 (`noble`) |
| `apt-key add` | A repository-key method deprecated on current Debian and Ubuntu | Keyrings referenced with `signed-by` (C02-L09) |
| `ifconfig`, `netstat`, `route` | The old `net-tools` package, not installed by default | `ip address`, `ss`, `ip route` (C02-L18) |
| `service httpd start`, `chkconfig httpd on`, `/etc/init.d/...` | Pre-systemd service management | `systemctl start` / `enable` (C02-L11) |
| `/etc/sysconfig/network-scripts/ifcfg-eth0` on RHEL | Old network script files; RHEL 9 uses NetworkManager keyfiles | `nmcli` (C02-L18) |
| `amazon-linux-extras install` | Amazon Linux 2 | `dnf install` on Amazon Linux 2023 |
| `python` meaning Python 2, `sudo pip install` | Pre-2020 Python practice | `python3`; distribution packages or virtual environments (C05) |
| Hand-typed `iptables -A ...` rules on a server | Low-level rules, lost on reboot unless saved | `ufw` (Ubuntu) or `firewalld` (Rocky) (C02-L21) |

An old tutorial is not automatically wrong: many commands have not changed for decades. The point is to notice the risk and check each step against your system.

### 4.8 Where Linux runs

Linux is the operating system you will meet most often in this programme, in more forms than a server in a rack:

- **Cloud instances.** Most virtual machines in public clouds run Linux; the cloud courses (C17-C19) use Ubuntu and Amazon Linux images.
- **Containers.** A container shares the **host's Linux kernel** and brings only a userland (C12). The `ubuntu:24.04` container image contains Ubuntu's files but no kernel, so `uname -r` inside it shows the host's kernel.
- **Kubernetes nodes.** Every worker in a Kubernetes cluster is a Linux machine running a container runtime (C15).
- **Appliances and embedded devices.** Routers, storage arrays, smart TVs and many network appliances run a cut-down Linux.
- **Android.** Phones run the Linux kernel with Google's userland; most commands in this course do not apply.
- **Supercomputers.** Every system on the TOP500 list of the fastest supercomputers has run Linux since November 2017.

### 4.9 Desktop and server installations

The same distribution can be installed as a **desktop** (graphical interface, browser, office tools) or a **server**. In C01 you installed **Ubuntu Desktop**. From the next lesson you install **Ubuntu Server** and a **minimal** Rocky Linux. A server installation is **headless**: no graphical desktop, only a text console, normally managed remotely over **SSH** (C02-L19). Servers are headless because:

- **Fewer resources.** A graphical desktop uses one to two gigabytes of RAM and many background processes; a minimal server idles in a few hundred megabytes, leaving memory for the applications it exists to run.
- **Smaller attack surface.** Every installed package is code that may need security fixes. No desktop means hundreds fewer packages to patch and fewer programs listening on the network.
- **Nobody is there.** Servers live in data centres and clouds; no one sits at their screens. Everything is done over the network.
- **Automation works with text.** Scripts, Ansible (C14) and pipelines (C11) drive commands and configuration files, not mouse clicks.

### 4.10 Identifying a Linux machine: `/etc/os-release` and `uname -r`

When you log in to an unfamiliar machine, two commands tell you what it is.

**`/etc/os-release`** is a small text file present on every modern distribution (it was defined by the systemd project but exists even on systems without systemd, such as Alpine). It holds `KEY=value` lines; the most useful are:

| Key | Meaning | Ubuntu 24.04 | Rocky Linux 9.8 |
|---|---|---|---|
| `ID` | Short lowercase distribution name, safe for scripts | `ubuntu` | `rocky` |
| `ID_LIKE` | The families it is compatible with | `debian` | `rhel centos fedora` |
| `VERSION_ID` | Version number | `24.04` | `9.8` |
| `PRETTY_NAME` | Human-readable name including the point or minor release | `Ubuntu 24.04.5 LTS` | `Rocky Linux 9.8 (Blue Onyx)` |
| `VERSION_CODENAME` | Codename (Debian family) | `noble` | (not set) |
| `SUPPORT_END` | Support end date, where the vendor sets it | (not set) | `2032-05-31` |

Scripts use `ID` and `ID_LIKE` to choose the right commands: "if `ID_LIKE` contains `rhel`, use `dnf`; if it contains `debian`, use `apt`". This course's lab scripts do exactly that.

**`uname -r`** prints the **kernel release**, which is separate from the distribution version. Two typical values:

```text
6.8.0-87-generic               Ubuntu 24.04: upstream kernel 6.8.0, Ubuntu build 87, "generic" flavour
5.14.0-687.5.1.el9_8.x86_64    Rocky 9.8: upstream base 5.14.0, Red Hat build 687.5.1, el9_8 = Enterprise Linux 9.8, CPU architecture
```

Two lessons hide in those numbers. First, an enterprise kernel's upstream number says little about its age: Red Hat keeps the 5.14 base for the whole life of RHEL 9 and back-ports thousands of fixes and drivers into it, so a "5.14" kernel built in 2026 contains fixes that the original 5.14 never had. Ubuntu does the same within its 6.8 series. Second, the distribution and the kernel are updated separately: an Ubuntu 24.04 server installed from the Server ISO stays on the 6.8 series (the "GA", general availability, kernel) unless you choose the newer hardware enablement (HWE) kernel. Never judge a server's patch level by the kernel's first three numbers; ask the package manager (C02-L09).

Other sources: `hostnamectl` (operating system, kernel and whether the machine is virtual), `/etc/lsb-release` and `lsb_release -a` on Ubuntu, and `/etc/redhat-release` on the Red Hat family.

### Key terms

| Term | What it means | Often confused with |
|---|---|---|
| Kernel | The core program that manages hardware, processes and memory with full privileges | The whole operating system or distribution |
| Distribution (distro) | A tested collection of kernel, userland, package manager, installer, defaults and updates, supported for a period | The kernel ("Linux") |
| Userland | The programs outside the kernel: shell, utilities, libraries | Kernel modules (drivers, which are part of the kernel) |
| GNU | The project that wrote most of the classic userland tools | The Linux kernel |
| Package manager | Tool that installs, upgrades and removes software and its dependencies from repositories | An app store (similar idea, but scriptable and system-wide) |
| LTS | A release maintained for many years with security fixes and few disruptive changes | "Latest", which on a rolling distribution means newest |
| Point / minor release | A refresh of an existing release (24.04.5, Rocky 9.8) with updates included | A new major release (24.04 to 26.04, 9 to 10) |
| Rolling release | A distribution with no versions; packages update continuously | A stream release (continuous, but staged ahead of an enterprise release) |
| End of life (EOL) | The date after which the vendor publishes no more fixes | End of *standard* support, after which paid coverage may still exist |
| RHEL-compatible | A distribution built to run RHEL's software and behave like RHEL (Rocky, AlmaLinux) | CentOS Stream, which is RHEL's development branch |
| Headless | Installed and run without a graphical desktop | "No console at all": a headless server still has a text console |

## 5. Architecture and working principles

```mermaid
%% C02-D01 Linux distribution families and lineage
flowchart LR
    K["Linux kernel<br/>kernel.org, GPLv2"]
    G["GNU userland<br/>bash, coreutils, glibc"]
    subgraph DEB["Debian family: .deb + apt"]
      DEBIAN["Debian<br/>stable every ~2 years"] --> UBU["Ubuntu<br/>LTS every 2 years<br/>24.04 LTS = ubu1"]
    end
    subgraph RH["Red Hat family: .rpm + dnf"]
      FED["Fedora<br/>fast-moving"] --> STREAM["CentOS Stream<br/>RHEL development branch"]
      STREAM --> RHEL["RHEL<br/>commercial, 10-year life"]
      RHEL -.->|"rebuilt as compatible"| ROCKY["Rocky Linux<br/>9 = rocky1"]
      STREAM -.->|"built from, ABI-compatible"| ALMA["AlmaLinux"]
      FED --> AL["Amazon Linux 2023<br/>AWS only"]
      OLD["CentOS Linux 7 / 8<br/>retired 2021-2024"]
    end
    subgraph SUSEF["SUSE family: .rpm + zypper"]
      SLES["SLES and openSUSE"]
    end
    subgraph SMALL["Minimal: .apk + apk"]
      ALP["Alpine<br/>musl + BusyBox"]
    end
    K --> DEB
    K --> RH
    K --> SUSEF
    K --> SMALL
    G --> DEB
    G --> RH
    G --> SUSEF
    K --> AND["Android<br/>Linux kernel, Google userland"]
```

*Figure C02-D01: Linux distribution families and lineage. Every distribution starts from the same kernel; families differ in userland choices, package format and release model.*

1. Every distribution uses the Linux kernel. Most also use the GNU userland; Alpine uses musl and BusyBox instead, and Android uses its own userland.
2. In the **Debian family**, Ubuntu is built from Debian packages and adds its own release schedule, installer and long-term support. `ubu1`, the course's main server, is Ubuntu 24.04 LTS.
3. In the **Red Hat family**, work flows from Fedora to CentOS Stream to RHEL. Rocky Linux rebuilds RHEL to be compatible with it; AlmaLinux builds from CentOS Stream and other sources for binary compatibility. Amazon Linux 2023 is based on Fedora. `rocky1` is Rocky Linux 9.
4. CentOS Linux, once the free RHEL rebuild, is retired (dotted box, no successor arrow): its users moved to Rocky, AlmaLinux or RHEL.
5. SUSE and Alpine are separate families with their own package tools; this course does not use them, but the skills transfer.

*Alt text: A lineage diagram. The Linux kernel and the GNU userland feed four families. Debian leads to Ubuntu (ubu1). Fedora leads to CentOS Stream, which leads to RHEL; Rocky Linux (rocky1) is rebuilt from RHEL and AlmaLinux from CentOS Stream; Amazon Linux 2023 comes from Fedora; retired CentOS Linux sits alone. SUSE and Alpine are separate families; Android uses only the kernel.*

**The layers of one distribution.** Inside any single distribution, the pieces stack like this, from the bottom up: the **kernel**; the **init system** (systemd on both course servers) as process 1, which starts every service; **system services** such as the SSH server, the logging service and the time service; the **userland** tools you type at the shell; the **package manager** and its repositories, which install and update everything above the kernel and the kernel itself; and your **applications** on top. Distribution choices (which init system, which security framework, which filesystem) are made at each layer and are what make Ubuntu and Rocky feel different, even though the kernel underneath is the same idea.

**How updates flow.** A vulnerability is found in, say, OpenSSH. The upstream project fixes it; each distribution's security team back-ports the fix into the exact version it ships in each supported release, builds new packages, signs them and publishes them in its repositories with a security notice (Ubuntu Security Notices, Rocky's errata). Your server's package manager downloads and installs them the next time it updates. If your release is past EOL, the second step never happens: the fix exists upstream, but nobody builds it for you.

## 6. Real-world engineering examples

**Choosing a base for a new service.** A team at Brewbase is building the orders API on a VM in the cloud. Their options are Ubuntu 24.04 LTS, Rocky Linux 9 and an interim Ubuntu release that has a newer Node.js. The interim release would be unsupported within nine months. They choose Ubuntu 24.04 LTS (standard support until May 2029, and the cloud's default image) and install the Node.js version they need from the vendor's repository, keeping the operating system itself on LTS. Their design note records the EOL date and a calendar reminder 12 months before it.

**The audit finding.** A security audit at a logistics company lists 14 servers running CentOS 7, which reached end of life on 30 June 2024. The operations team cannot simply update them: CentOS 7 has no in-place path to a supported release. They build Rocky Linux 9 replacements with configuration management, move each application, and decommission the old machines. The audit item that took ten minutes to write took four months to close, which is why lifecycle tracking belongs in planning, not in audits.

**Two families, one runbook.** An Indian IT services company supports customers on both RHEL and Ubuntu. Its engineers write runbooks with a short "family" table at the top: package command, firewall tool, log file and admin group for each family. A new engineer who learned on Ubuntu can follow a RHEL runbook on day one because the differences are listed, not discovered. You will build the same table for yourself during this course.

## 7. Technical demonstration

You can run sections 7.1 and 7.4 on any Linux shell you have: the `c01-ubuntu` VM from C01, WSL2 on Windows, or (after the next lesson) `ubu1` and `rocky1`. Nothing here changes the system. Outputs are from Ubuntu 24.04.5 and Rocky Linux 9.8; your point release, kernel build and machine ID will differ.

### 7.1 What is this machine? (Ubuntu 24.04)

```bash
# Ubuntu 24.04 (ubu1, c01-ubuntu or WSL2 Ubuntu 24.04)
cat /etc/os-release
uname -r
```

```text
PRETTY_NAME="Ubuntu 24.04.5 LTS"
NAME="Ubuntu"
VERSION_ID="24.04"
VERSION="24.04.5 LTS (Noble Numbat)"
VERSION_CODENAME=noble
ID=ubuntu
ID_LIKE=debian
HOME_URL="https://www.ubuntu.com/"
SUPPORT_URL="https://help.ubuntu.com/"
BUG_REPORT_URL="https://bugs.launchpad.net/ubuntu/"
PRIVACY_POLICY_URL="https://www.ubuntu.com/legal/terms-and-policies/privacy-policy"
UBUNTU_CODENAME=noble
LOGO=ubuntu-logo
6.8.0-87-generic
```

`cat` prints a file's contents (C02-L05 covers it properly). Notice that the file uses quotes only where a value contains spaces or special characters, which is why scripts can load it directly into the shell, as 7.4 shows.

`hostnamectl` summarises the same facts and adds whether the machine is virtual:

```bash
hostnamectl
```

```text
 Static hostname: ubu1
       Icon name: computer-vm
         Chassis: vm
      Machine ID: 6b0f3c1d9a2e4c7f8e5d4b3a29181716
         Boot ID: 0d5c9e7a3b1f4e2d8c6a5b4e3f2d1c0b
  Virtualization: oracle
Operating System: Ubuntu 24.04.5 LTS
          Kernel: Linux 6.8.0-87-generic
    Architecture: x86-64
 Hardware Vendor: innotek GmbH
  Hardware Model: VirtualBox
```

(Some lines omitted. `Virtualization: oracle` means VirtualBox; Hyper-V shows `microsoft`, UTM shows `qemu` or `apple`, WSL2 shows `wsl`. The hostname is `c01-ubuntu` on the C01 VM.)

### 7.2 The same questions on Rocky Linux 9

```bash
# Rocky Linux 9 (rocky1)
cat /etc/os-release
uname -r
cat /etc/redhat-release
```

```text
NAME="Rocky Linux"
VERSION="9.8 (Blue Onyx)"
ID="rocky"
ID_LIKE="rhel centos fedora"
VERSION_ID="9.8"
PLATFORM_ID="platform:el9"
PRETTY_NAME="Rocky Linux 9.8 (Blue Onyx)"
ANSI_COLOR="0;32"
LOGO="fedora-logo-icon"
CPE_NAME="cpe:/o:rocky:rocky:9::baseos"
HOME_URL="https://rockylinux.org/"
VENDOR_NAME="RESF"
VENDOR_URL="https://resf.org/"
BUG_REPORT_URL="https://bugs.rockylinux.org/"
SUPPORT_END="2032-05-31"
ROCKY_SUPPORT_PRODUCT="Rocky-Linux-9"
ROCKY_SUPPORT_PRODUCT_VERSION="9.8"
REDHAT_SUPPORT_PRODUCT="Rocky Linux"
REDHAT_SUPPORT_PRODUCT_VERSION="9.8"
5.14.0-687.5.1.el9_8.x86_64
Rocky Linux release 9.8 (Blue Onyx)
```

What to notice: `ID_LIKE` lists `rhel centos fedora`, so scripts written for RHEL recognise Rocky; `SUPPORT_END` is published in the file itself; `PLATFORM_ID` says `el9` (Enterprise Linux 9), the label that RHEL-family repositories use; and the kernel's `el9_8` suffix matches the minor release.

### 7.3 How long is left? (Python 3, any OS)

A small script turns lifecycle dates into "days left", the number a planning meeting actually needs. Save it as `eol.py` and run `python3 eol.py` (or `py eol.py` on Windows).

```python
from datetime import date

TODAY = date(2026, 11, 12)          # use date.today() for the real date
RELEASES = {
    "Ubuntu 24.04 LTS (standard)":  date(2029, 5, 31),
    "Ubuntu 24.04 LTS (Pro/ESM)":   date(2034, 5, 31),
    "Rocky Linux 9 (active)":       date(2027, 5, 31),
    "Rocky Linux 9 (security)":     date(2032, 5, 31),
    "Amazon Linux 2023":            date(2029, 6, 30),
    "Amazon Linux 2":               date(2026, 6, 30),
}

for name, end in RELEASES.items():
    days = (end - TODAY).days
    state = f"{days:5d} days left" if days >= 0 else f"ENDED {-days} days ago"
    print(f"{name:30s} {end}  {state}")
```

```text
Ubuntu 24.04 LTS (standard)    2029-05-31    931 days left
Ubuntu 24.04 LTS (Pro/ESM)     2034-05-31   2757 days left
Rocky Linux 9 (active)         2027-05-31    200 days left
Rocky Linux 9 (security)       2032-05-31   2027 days left
Amazon Linux 2023              2029-06-30    961 days left
Amazon Linux 2                 2026-06-30  ENDED 135 days ago
```

Ubuntu's dates are published as months, so the script uses the last day of the month, as section 4.5 recommends. Note that Rocky 9's *active* support ends in about 200 days: after 31 May 2027 it receives security and maintenance fixes only, which is still fine for servers. **Common error:** `TypeError: unsupported operand type(s) for -: 'str' and 'datetime.date'` means a date was written as a string (`"2029-05-31"`) instead of `date(2029, 5, 31)`.

### 7.4 Let a script decide which package tool to use (Bash, any Linux)

```bash
# Any Linux with Bash. The parentheses run the block in a subshell, so the
# variables loaded from os-release do not stay in your interactive shell.
(
  . /etc/os-release
  case " $ID $ID_LIKE " in
    *" debian "*|*" ubuntu "*)          echo "$PRETTY_NAME: Debian family, use apt" ;;
    *" rhel "*|*" fedora "*|*" rocky "*) echo "$PRETTY_NAME: Red Hat family, use dnf" ;;
    *)                                    echo "$PRETTY_NAME: other family ($ID), check its docs" ;;
  esac
  echo "Support ends: ${SUPPORT_END:-not in this file, check the vendor lifecycle page}"
)
```

```text
Ubuntu 24.04.5 LTS: Debian family, use apt
Support ends: not in this file, check the vendor lifecycle page
```

On rocky1 the same block prints `Rocky Linux 9.8 (Blue Onyx): Red Hat family, use dnf` and `Support ends: 2032-05-31`.

- `. /etc/os-release` (a dot, a space, then the file) **sources** the file: the shell reads its `KEY=value` lines as variable assignments. Only source files you trust; this one is owned by root and part of the OS.
- `case ... in ... esac` compares a string with patterns. Surrounding the values with spaces lets the pattern `*" debian "*` match the word `debian` anywhere in the list without matching `debian-like` by accident. Bash scripting is taught properly in C02-L24 and C06.
- `${SUPPORT_END:-text}` prints the variable, or the text if the variable is empty or unset.

**Common errors.** `bash: /etc/os-release: No such file or directory` means a very old or unusual system; try `/usr/lib/os-release`, which is where the file really lives on both course distributions (`/etc/os-release` is a symbolic link to it, C02-L04). On macOS there is no `/etc/os-release` at all, because macOS is not Linux; use `sw_vers`.

## 8. Hands-on lab

This is a concept lesson: it has no separate lab folder. Its practical work is the **distribution audit** below (about 30 minutes). In C02-L02 you build the course servers.

- **Objective:** identify real systems and outdated instructions with the tools from this lesson.
- **Environment and cost:** any Linux shell (the `c01-ubuntu` VM or WSL2), plus a web browser. Free.
- **Steps:**
  1. Run section 7.1's commands on the Linux system you have. Record `ID`, `ID_LIKE`, `VERSION_ID`, `PRETTY_NAME`, the kernel release and the `Virtualization` line from `hostnamectl` (WSL2 and browser terminals may not have `hostnamectl`; note that).
  2. Find the support end date of that release on the vendor's own lifecycle page (not a blog). Write the URL and the date you checked it.
  3. Run section 7.4's block and check that it names the right family.
  4. Read these five lines from an old runbook and, for each, write which distribution and era it comes from and the current equivalent on Ubuntu 24.04 or Rocky Linux 9: (a) `yum install -y httpd && chkconfig httpd on`; (b) `sudo apt-key add repo.gpg`; (c) `ifconfig eth0`; (d) `sudo amazon-linux-extras install nginx1`; (e) `deb http://archive.ubuntu.com/ubuntu focal main`.
  5. Write two sentences: which release you would choose for a new production server today and why, citing its support end date.
- **Validation:** your record has all six facts; the date has a source URL; each runbook line has an era and a modern equivalent. Model answers are at the end of [`../exercises/L01_answers.md`](../exercises/L01_answers.md).


## 9. Common mistakes and troubleshooting

| Symptom or mistake | Likely cause | Fix |
|---|---|---|
| `sudo: apt: command not found` | You are on a Red Hat-family system (or Alpine) | Check `/etc/os-release`; use `dnf` on Rocky, `apk` on Alpine |
| `sudo: dnf: command not found` | You are on a Debian-family system | Use `apt` |
| A tutorial's package name does not exist (`httpd` on Ubuntu, `apache2` on Rocky) | Families name the same software differently | Search the package index: `apt search apache` / `dnf search httpd` (C02-L09) |
| "The kernel is 5.14, so this server is three years out of date" | Reading an enterprise kernel's upstream number as its age | Check the build suffix and the package manager's update history, not the first three numbers |
| A new server built on an interim release (Ubuntu 25.10) | Took the newest version from the download page | Rebuild on the LTS release; interim releases lose support after nine months |
| A "CentOS" server that nobody owns, still answering on the network | Missed end of life on 30 June 2024 | Treat as a security incident: isolate, plan replacement on Rocky/Alma/RHEL 9, migrate, decommission |
| Instructions for "Linux" fail half-way | They were written for another family or an older release | Find the tutorial's date and distribution first (section 4.7) |
| `uname -r` inside a container shows a kernel that does not match the container's distribution | Containers share the host's kernel | Expected; read the container's `/etc/os-release` instead |
| A script that sources `/etc/os-release` breaks on another machine | It assumed a key that only some distributions set (such as `SUPPORT_END` or `VERSION_CODENAME`) | Provide a default (`${KEY:-unknown}`) and test on both families |

**A debugging habit to start now.** Whenever a command behaves unexpectedly on a server you did not build, run `cat /etc/os-release` and `uname -r` *before* searching the internet, and include both in any question you ask a colleague or a forum. Half of all "this command does not work" problems are "this command is for another distribution".

**Security mistakes.** Running end-of-life releases; assuming a free rebuild is "unsupported" and therefore not patching it (Rocky and AlmaLinux publish security updates just like RHEL); adding random third-party repositories to get newer software on an LTS release without checking who signs them (C02-L09).

## 10. Best practices

- **Servers run LTS (or enterprise major) releases**, from the vendor's newest point or minor release, fully updated.
- **Record the support end date when you build a server**, in the same place as its hostname and IP (C02-L02's lab inventory), and set a reminder at least 12 months before it.
- **Check lifecycle dates on the vendor's own page** (Canonical, the Rocky Enterprise Software Foundation, Red Hat, AWS), not on blogs, and write down the date you checked.
- **Standardise on as few distributions as possible** within a team: usually one Debian-family and, if the business needs it, one RHEL-family release. Every extra distribution multiplies patching, scripts and knowledge.
- **Write family-aware automation.** Detect the family from `ID`/`ID_LIKE`, not from file paths or the presence of a command.
- **Prefer replacing to upgrading in place** for servers that are defined in code (cloud-init, Ansible, images): building a fresh 26.04 server and moving the service is often safer than a release upgrade. You practise building from code in C02-L02.
- **Read tutorials critically.** Check the date and the distribution; translate commands to your family; never run steps for a retired release on a production server.

## 11. Knowledge check

1. **(Multiple choice)** Which of these is part of the Linux kernel rather than the distribution?
   a) `apt` b) the process scheduler c) Bash d) the installer
2. **(Multiple choice)** A server shows `ID_LIKE="rhel centos fedora"`. Which package manager should you expect?
   a) `apt` b) `zypper` c) `dnf` d) `apk`
3. **(Conceptual)** In two or three sentences, explain the difference between CentOS Linux, CentOS Stream and Rocky Linux today.
4. **(Practical)** A colleague pastes this output: `5.14.0-687.5.1.el9_8.x86_64`. Which distribution family and release is the machine most likely running, and on which CPU architecture?
5. **(Scenario)** Your manager wants the newest Ubuntu for a new production database server and points to Ubuntu 25.10 on the download page. Write a short reply recommending a release, with its support end date.
6. **(Conceptual)** Why might a Rocky Linux 9 kernel numbered 5.14 be better patched than a laptop running an upstream 6.1 kernel that has not been updated for a year?
7. **(Scenario)** A tutorial for setting up a web server begins with `sudo amazon-linux-extras install nginx1` and later uses `service nginx start`. List two things that tell you it is out of date and what you would use instead.
8. **(Multiple choice)** On 12 November 2026, which of these releases still receives free standard security updates from its vendor?
   a) Ubuntu 20.04 LTS b) CentOS Linux 7 c) Ubuntu 24.04 LTS d) Amazon Linux 2
9. **(Conceptual)** Give three reasons servers are installed headless.

Answers with explanations: [`../exercises/L01_answers.md`](../exercises/L01_answers.md)

## 12. Practical assignment

**Brewbase operating system policy.** Brewbase is writing its first one-page "server operating system policy". You are asked for a draft.

**Requirements:**
1. Choose one Debian-family and one RHEL-family release for new servers. For each give: the exact release, its current point or minor release, standard/active support end date, security-only support end date, and the URL and date you checked them.
2. State a rule for when existing servers must be replaced or upgraded (for example, "12 months before end of standard support").
3. Add a short "do not use" list naming at least three retired or unsuitable releases, each with its end date or reason.
4. Translate this five-line legacy runbook into commands for your chosen Debian-family release, marking any line whose modern equivalent you will only learn later in C02 with the lesson ID: `yum update -y`; `yum install -y httpd`; `chkconfig httpd on`; `service httpd start`; `ifconfig eth0`.
5. Add a one-paragraph explanation, for a non-technical manager, of why "newest" is not the same as "best" for a server.

**Acceptance criteria:**
- Every date matches the vendor's published lifecycle page on the day you checked, and each has a source URL.
- No interim, rolling or end-of-life release is recommended.
- The runbook translation uses the right package name for the Debian family (the web server package is not called `httpd` there).
- The manager paragraph contains no unexplained jargon.

Hints (open only after a real attempt): [`../exercises/L01_hints.md`](../exercises/L01_hints.md) · Reference solution (open last): [`../exercises/L01_solution.md`](../exercises/L01_solution.md)

## 13. Lesson summary

- **Linux is the kernel**; what you install is a **distribution** that adds userland, a package manager and repositories, an installer, an init system, defaults and a support lifecycle.
- The **Debian family** (Ubuntu) uses `.deb` and `apt`; the **Red Hat family** (RHEL, Rocky, AlmaLinux, and Fedora-based Amazon Linux 2023) uses `.rpm` and `dnf`. SUSE and Alpine are separate families.
- **Release models:** LTS and enterprise major releases for servers; interim releases expire after nine months; rolling releases never stand still.
- **Ubuntu 24.04 LTS** has standard support until May 2029 (Ubuntu Pro to 2034); **Rocky Linux 9** has active support until 31 May 2027 and security support until 31 May 2032.
- **Retired:** CentOS Linux 7/8 and CentOS Stream 8 (2021-2024), Ubuntu 20.04 standard support (May 2025), Amazon Linux 2 (June 2026). Tutorials that use them, or tools such as `yum` on CentOS, `apt-key`, `ifconfig` and `service`, need checking.
- `/etc/os-release` (`ID`, `ID_LIKE`, `VERSION_ID`) identifies the distribution; `uname -r` identifies the kernel, whose upstream number is not a measure of its patch level.
- Servers are **headless** for resources, security and automation.

## 14. Further learning

Optional. This lesson is complete without these.

- [Ubuntu Server documentation](https://ubuntu.com/server/docs/) (Canonical): the official guide to the server edition you build in C02-L02, including the release cycle.
- [Red Hat Enterprise Linux documentation](https://docs.redhat.com/en/documentation/red_hat_enterprise_linux/) (Red Hat): the reference for the RHEL family; everything in it applies to Rocky Linux 9 unless it mentions subscriptions.
- [Introduction to Linux (LFS101)](https://training.linuxfoundation.org/training/introduction-to-linux/) (The Linux Foundation): a free course whose first chapters compare distribution families.
- [The Debian Administrator's Handbook](https://debian-handbook.info/) (Raphaël Hertzog and Roland Mas): explains how a distribution is built and maintained, from the project behind Ubuntu.
