# C03 Windows Server and PowerShell Fundamentals: Prerequisites

> Draft · 2026-11-11 · Companion to [`syllabus.yaml`](syllabus.yaml)

C03 starts at beginner level. You do not need any Windows Server or PowerShell experience, but you must be comfortable
with computers, virtual machines and basic networking vocabulary.

## Required knowledge

| You should be able to... | Taught in |
|---|---|
| Explain operating systems, processes, services and file systems | C01 |
| Explain the client-server model | C01 |
| Create a VM from an ISO, attach virtual disks and take snapshots or checkpoints | C01 (virtualisation lab) |
| Use a terminal: run a command, read its output and error messages | C01 |

## Recommended knowledge

| Helpful to have | Taught in | If you skip it |
|---|---|---|
| IPv4 addressing, subnet masks, default gateway | C04-L04, C04-L05 | C03-L02 gives the lab IP plan with exact values |
| How DNS resolution works (recursive and authoritative) | C04-L12 | C03-L12 includes a short refresher; troubleshooting will be harder |
| How DHCP works (DORA, relays) | C04-L13 | C03-L13 includes a short refresher |
| HTTP status codes and TLS certificates | C04-L14, C04-L15 | C03-L14 and L15 include refreshers |
| Firewall concepts (stateful filtering, default deny) | C04-L10 | C03-L16 includes a refresher |
| PowerShell pipeline and objects | C07-L02, C07-L03 | C03-L04 teaches the administrator's subset |

## Self-assessment (10 questions)

1. What is the difference between a process and a service?
2. Your VM has 4 GB RAM and you start three more VMs with 4 GB each on a 16 GB host. What problem do you expect?
3. What is a checkpoint (snapshot), and why is it not a backup?
4. What does a subnet mask of 255.255.255.0 (/24) mean for how many hosts can share the network?
5. What does a DNS server do, in one sentence?
6. What does a DHCP server give a client? Name three things.
7. A website returns HTTP 503. Is the problem more likely on the client or the server side?
8. What is the difference between authentication and authorisation?
9. Why is it risky to give every user administrator rights on their computer?
10. In a terminal, what is the difference between a command's output and its error message?

### Answer key

1. A process is any running program; a service is a long-running background process managed by the operating system, usually started without a user logging on.
2. The host runs out of memory (16 GB total for 16 GB of VMs plus the host OS), causing failures to start or heavy paging.
3. A saved point-in-time state of a VM stored with it; it lives on the same storage, depends on the parent disk and is not an independent copy, so a lost disk loses both.
4. 254 usable host addresses on one network (256 minus network and broadcast addresses).
5. It translates names such as `app.brewbase.test` into IP addresses (and back).
6. Any three of: IP address, subnet mask, default gateway, DNS servers, domain name, lease time.
7. Server side (the server or a proxy in front of it is unavailable or overloaded).
8. Authentication proves who you are; authorisation decides what you are allowed to do.
9. Malware or mistakes run with full rights, can disable protections and spread; least privilege limits damage.
10. Output is the normal result (standard output); errors go to a separate error stream and explain what failed.

**Scoring:** if you got **fewer than 6 right**, take **C01** first. If you missed questions 4-7, take at least **C04
modules 2 and 4** (C04-L04 to C04-L13) before C03 modules 3 and 4, or expect to rely on the refreshers.

## Hardware, software and accounts

| Item | Requirement |
|---|---|
| Host RAM | 16 GB recommended (four VMs); 8 GB minimum running DC01, APP01 and CLIENT01 only |
| Host disk | 120 GB free (SSD strongly recommended) |
| CPU | 64-bit x86 with virtualisation enabled in firmware (Apple-silicon Macs are not supported for this course) |
| Hypervisor | Hyper-V on Windows 11 Pro/Enterprise/Education, or VirtualBox 7 elsewhere |
| Server media | Windows Server 2025 evaluation ISO (180 days); Windows Server 2022 evaluation as fallback |
| Client media | Windows 11 Enterprise evaluation (90 days) |
| Tools | PowerShell 7 (current LTS), Windows Admin Center, RSAT (installed from Optional Features), VS Code with the PowerShell extension |
| Supplied with labs | Rebuild scripts, fault-injection scripts, Brewbase web build and inventory API, staff CSV |
| Accounts | None. The Microsoft Evaluation Center may ask for registration details to download evaluation media |

## Skip guidance for experienced learners

| If you can already... | Consider skipping | Prove it with |
|---|---|---|
| Build Server Core VMs and manage them remotely | M1 (but run the C03-L02 build so later labs match) | C03-LAB03 |
| Manage services, disks, shares and event logs with PowerShell | M2 | C03-LAB05 and C03-LAB07 without hints |
| Deploy and administer AD DS and Group Policy | M3 | C03-SV1 |
| Run Windows DNS and DHCP with failover | M4 | C03-LAB12 |
| Host ASP.NET Core on IIS over HTTPS | M5 | C03-SV2 (IIS part) |

Everyone should complete **C03-L19** (hardening), **C03-L20** (scripted builds) and **C03-L21** (multi-fault
operations): these produce the evidence the Infrastructure path's job-readiness gate asks for.
