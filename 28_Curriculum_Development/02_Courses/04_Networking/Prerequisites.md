# C04 Computer Networking from Scratch: Prerequisites

> Draft · 2026-11-11 · Companion to [`syllabus.yaml`](syllabus.yaml)

C04 is a foundation-level course: it assumes no networking knowledge. It does assume you can use a computer confidently,
run a virtual machine and type commands.

## Required knowledge

| You should be able to... | Taught in |
|---|---|
| Explain what an operating system, a process, a file system and an application are | C01 |
| Explain the client-server model and what an API call is at a high level | C01 |
| Create, start, snapshot and delete a virtual machine | C01 (virtualisation and VM lab) |
| Convert small numbers between decimal and binary | C01 (how computers represent data) |

## Recommended knowledge

| Helpful to have | Taught in | If you skip it |
|---|---|---|
| Linux terminal basics: `sudo`, navigating directories, editing a file, reading command output | C02 | C04-L02 gives a minimal refresher sufficient for every lab |
| Installing packages with `apt` and managing services with `systemctl` | C02 | Lab steps give exact commands |
| Running containers with Docker Compose | C12 | M5 and M6 labs give exact commands; the deep explanation is in C12 |

## Self-assessment (10 questions)

Answer without looking anything up.

1. What is the difference between RAM and disk storage?
2. Name two things an operating system does for applications.
3. In a client-server application, which side usually starts the conversation?
4. What is 11000000 in decimal?
5. What is 37 in binary?
6. What is a virtual machine, and what is a snapshot of one?
7. In a terminal, what does `sudo` do?
8. If a web page loads in a browser, roughly which two computers are communicating?
9. What is a "port" on a server, in one sentence?
10. You run a command and it prints "Permission denied". What is the most likely cause?

### Answer key

1. RAM is fast, temporary working memory lost at power-off; disk keeps data persistently but is slower.
2. Any two of: schedules processes on the CPU, manages memory, provides file systems, controls hardware access through drivers, enforces permissions.
3. The client.
4. 192.
5. 100101.
6. A VM is a software-emulated computer running on a host; a snapshot saves its state so you can return to it later.
7. Runs the command with administrator (root) privileges.
8. Your computer (the client) and a web server (often via other machines such as proxies or CDNs).
9. A number that identifies which program on a host should receive network traffic.
10. Your user lacks the rights for that file or action; you may need `sudo` or different permissions.

**Scoring:** if you got **fewer than 7 right**, take **C01** first (questions 1-6 and 8 are C01 material). If you missed
7 and 10, read the C04-L02 Linux refresher carefully or take the first modules of **C02**.

## Hardware, software and accounts

| Item | Requirement |
|---|---|
| Host | 8 GB RAM minimum, 16 GB recommended; 40 GB free disk; CPU virtualisation enabled in firmware |
| Hypervisor | Hyper-V (Windows Pro/Enterprise/Education), VirtualBox 7, UTM (Apple silicon) or Multipass |
| Lab VM | Ubuntu Server 24.04 LTS, 2 vCPU, 4 GB RAM, 25 GB disk |
| Host tools | Wireshark (current stable), an SSH client, a text editor |
| VM tools (installed in C04-LAB02) | iproute2, nftables, tcpdump, tshark, dnsutils, BIND 9, Unbound, Kea DHCP, WireGuard tools, radvd, FRRouting (optional), Docker Engine with Compose v2, curl, openssl, iperf3, mtr |
| Low-spec option | WSL2 with the same packages runs most labs; capture-analysis labs (C04-LAB01, C04-LAB22) need only Wireshark |
| Accounts | None required. Mess With DNS (optional) needs no account |

## Skip guidance for experienced learners

You can test out of a module by passing the related skill validation or the module's broken-environment lab without help.

| If you can already... | Consider skipping | Prove it with |
|---|---|---|
| Explain OSI/TCP-IP, ARP and switching and configure Linux interfaces with `ip` | M1 (L01-L03) | C04-LAB03 without notes |
| Subnet any IPv4 prefix in under a minute and design VLSM plans | M2 L04-L05 (keep L06 IPv6 if new to you) | 90% on the drill generator and C04-LAB05 |
| Build routed networks with NAT and nftables | M3 | C04-SV1 |
| Run DNS and DHCP servers and read TCP in captures | M4 | C04-LAB13 and C04-LAB11 questions |
| Configure TLS, SSH tunnels and VPNs | M5 | C04-LAB15 and C04-LAB17 |
| Run NGINX or HAProxy load balancers in production | M6 | C04-SV2 |

Do not skip **M7** (troubleshooting) or **M8** (cloud networking concepts) even if you are experienced: the gauntlet lab
and the hub-and-spoke model are what later courses assume, and C04-SV3 is part of every path's job-readiness evidence.
