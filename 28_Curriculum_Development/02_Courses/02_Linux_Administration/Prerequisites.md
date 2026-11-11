# C02 Prerequisites

> Draft · 2026-11-11

## Required prior knowledge

C02 requires **C01 Understanding Computers and IT**. Specifically:

| You need to be able to... | Taught in |
|---|---|
| Create a VM, take and restore snapshots, and change its CPU, RAM, disk and network settings | C01-L05, C01-L06 |
| Explain kernel vs user space, drivers and the boot sequence in outline | C01-L03 |
| Explain files, directories, absolute and relative paths, and filesystem types | C01-L07 |
| Distinguish a program, a process, a thread and a service | C01-L08, C01-L09 |
| Explain IP addresses, ports, clients and servers in outline | C01-L10, C01-L12 |
| Read an error message and follow a simple diagnosis routine | C01-L06, C01-L18 |

## Recommended

| Knowledge | Where it is taught | Why it helps |
|---|---|---|
| Networking basics (IP addressing, DNS, TCP ports) | C04 (can be taken in parallel) | Makes C02-M6 easier; C02 explains only the Linux side |
| Touch typing | Not taught | You will type a lot of commands |

## Self-assessment (10 questions)

Answer without searching. The answer key follows.

1. What does a hypervisor's "host-only" network let VMs do that NAT alone does not?
2. What is the difference between `/home/asha/report.txt` and `report.txt` as paths?
3. A process has PID 1 on a Linux system. What is it, in general terms?
4. What is a service (or daemon)?
5. Why can an application be "unreachable from the host" even though it is running inside the VM?
6. What is the difference between RAM and swap?
7. What does a 403 or "Permission denied" usually tell you about a problem?
8. What does it mean that a file is "owned" by a user?
9. In your own words, what is a log file for?
10. You changed a setting and something broke. What should you check first?

### Answer key

1. Talk directly to the host and to each other on a private network, with stable addresses.
2. The first is absolute (from the root); the second is relative to the current working directory.
3. The first process the kernel starts (the init system, systemd on modern distributions), parent of all other services.
4. A program that runs in the background, usually started at boot, waiting to do work such as answering requests.
5. It may listen only on 127.0.0.1, the port may not be forwarded, a firewall may block it, or the VM network may be misconfigured.
6. RAM is physical working memory; swap is disk space the OS uses as overflow when RAM is short, which is much slower.
7. The request reached something that refused it because of the identity or rights of the requester, not because it was missing.
8. That user has the owner's set of rights over it and (with root) can change its permissions.
9. To record what happened, when and why, so that people can understand behaviour and diagnose problems later.
10. The change itself: undo or inspect it first, and look at error messages and logs since the change.

### What your score means

- **Fewer than 6 correct:** take **C01** first (at least C01-M2, M3 and M4 and C01-L18). C02 moves faster than C01 and assumes these ideas.
- **6-8 correct:** start C02, and review the C01 lessons mapped to the questions you missed.
- **9-10 correct:** start C02. If you already work with Linux, read the skip guidance below.

## Hardware, software and accounts

| Item | Requirement | Notes |
|---|---|---|
| Host computer | 8 GB RAM minimum, 16 GB recommended; 40 GB free disk; virtualisation enabled | With 8 GB, run one VM at a time except in M6 (networking), where both are needed at 1.5 GB each |
| Hypervisor | VirtualBox 7.x, Hyper-V, UTM (Apple Silicon) or Multipass | Multipass covers Ubuntu only; use UTM or VirtualBox for Rocky |
| ISO images | Ubuntu Server 24.04 LTS; Rocky Linux 9 (minimal or DVD) | Free downloads; verify checksums (C01-L05) |
| Extra disks | Two or three 5 GB virtual disks in module 5 | Created in the hypervisor during labs |
| Terminal on the host | Windows Terminal, macOS Terminal or any Linux terminal, with an OpenSSH client | Built into Windows 11, macOS and Linux |
| Accounts | None required | Optional free SadServers / OverTheWire for extra practice |
| Cost | Free | No cloud usage |

**Low-spec alternative:** if you cannot run two VMs, do every lab on ubu1 and read the Rocky differences; for M6 use a Multipass second Ubuntu instance (lighter) in place of rocky1. You will miss SELinux practice (C02-L08, C02-L23), so return to those labs when you can.

## Skip guidance for experienced learners

| If you can already... | You may test out of | By passing |
|---|---|---|
| Install Ubuntu and RHEL-family servers and work comfortably in the shell | C02-M1, C02-L04 | C02-LAB02 rebuild step and C02-LAB04 checker |
| Manage users, sudo, permissions, ACLs; fix SELinux labels | C02-M3 | C02-LAB08 without hints |
| Write systemd units and debug failing services from the journal | C02-L11 to C02-L13 | C02-LAB13 (all six rounds) |
| Partition, mount by UUID, grow LVM online | C02-L14, C02-L15 | C02-SV3 |
| Configure netplan/nmcli and harden SSH | C02-L18, C02-L19 | C02-LAB20 without hints |
| Recover from fstab errors and lost root passwords | C02-L23 | C02-LAB23 without hints |

Experienced administrators (two or more years running Linux servers) can attempt **C02-SV1 and C02-SV2 directly**. Pass both and you can move to C06 and project P01; fail either and the failed checks point to the lessons to take. Do not skip the incident-note habit: later courses (C22 SRE, C15 Kubernetes troubleshooting) build on it.
