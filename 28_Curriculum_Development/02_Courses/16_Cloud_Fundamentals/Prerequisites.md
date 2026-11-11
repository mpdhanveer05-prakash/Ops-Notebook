# C16 Cloud Computing Fundamentals: Prerequisites

> Status: **draft** · 2026-11-11

## Required prior knowledge

| You need to be able to... | Taught in | Used in |
|---|---|---|
| Explain what a virtual machine, an operating system, a process and a client-server application are | C01 | L01, L05, L06 |
| Calculate subnets in CIDR notation and identify network, broadcast and usable addresses | C04 (subnetting lessons) | L08, L10, L27 |
| Explain DNS resolution, NAT, TCP/UDP ports and what a stateful firewall does | C04 | L08-L12 |
| Explain HTTP, HTTPS and the role of TLS certificates | C04 | L12, L17 |
| Explain what a load balancer and a reverse proxy do | C04 | L10, L20, L21 |

## Recommended prior knowledge

| Helpful to have | Taught in | Why |
|---|---|---|
| Linux command line: navigate files, read logs, use `systemctl` and `journalctl`, SSH to a host | C02 | Labs use Ubuntu Server 24.04 VMs (L05, L07, L08-L11) |
| Basic container use: `docker run`, `docker compose up` | C12 | M4 and M6 labs run Brewbase with Compose; every command is given, but familiarity helps |
| Reading YAML and JSON | C06 | cloud-init files (L05) and access policies (L16) |

Lesson-level prerequisites inside other courses are recorded as course IDs (C01, C02, C04) in `syllabus.yaml` until
those syllabuses are final.

## Self-assessment (10 questions)

1. How many usable host addresses does a /26 IPv4 subnet have in a traditional network?
2. Split 10.20.0.0/16 into four equal subnets. What is the third one?
3. A laptop at 192.168.1.10 reaches a website through a home router. Which device changes the source address, and why?
4. What is the difference between a stateful and a stateless firewall when a reply packet returns?
5. Which DNS record type maps a name to an IPv4 address, and which maps a name to another name?
6. What does a TLS certificate prove to a browser?
7. What is a hypervisor?
8. On Linux, which command shows which process is listening on TCP port 5432?
9. A load balancer sends traffic to three servers. One crashes. What mechanism stops traffic going to it?
10. What is the difference between a process and a service?

### Answer key

1. 62 (64 addresses minus network and broadcast). (Clouds reserve more; you will learn why in L08.)
2. 10.20.128.0/18 (the four are .0.0/18, .64.0/18, .128.0/18, .192.0/18).
3. The home router performs source NAT (masquerading) so replies come back to its public address.
4. A stateful firewall tracks the connection and allows the reply automatically; a stateless one needs an explicit rule
   for the reply, usually for the ephemeral port range.
5. A record; CNAME record.
6. That the server controls the private key for a certificate issued for that name by a certificate authority the
   browser trusts.
7. Software (or firmware) that creates and runs virtual machines and shares physical hardware between them.
8. `ss -ltnp` (or `sudo ss -ltnp | grep 5432`).
9. Health checks: the load balancer probes each server and removes ones that fail.
10. A process is a running program; a service is a program managed to run in the background, usually started and
    restarted by a service manager such as systemd.

**Scoring.** Questions 1-6 and 9 check C04; 7 and 10 check C01; 8 checks C02.
- Fewer than 5 of questions 1-6 and 9 right: take **C04 Computer Networking** first (at least the subnetting, DNS, NAT
  and firewall modules).
- Question 7 or 10 wrong: review the virtualisation and processes lessons of **C01**.
- Question 8 wrong: you can start, but do the first two modules of **C02 Linux** alongside M2.
- 8 or more right: start the course.

## Hardware, software and accounts

- **Computer:** 8 GB RAM minimum (16 GB recommended), 40 GB free disk, virtualisation enabled in firmware.
- **Software (all free):** Multipass, or VirtualBox / Hyper-V with an Ubuntu Server 24.04 LTS image; Docker Engine or
  Podman with Compose v2 (WSL2 on Windows works); Git; a text editor; Python 3 for the policy evaluator and billing
  analysis (DuckDB optional).
- **Accounts:** none required. For the optional cloud labs (L04, L12) you need one account with AWS, Azure or Google
  Cloud. Read the current free-offer terms first: AWS new accounts get a credit-based Free plan (DEP-17); Azure free
  accounts need a card and have a 30-day credit window, while Azure for Students needs an academic email but no card;
  Google Cloud offers trial credit plus Always Free limits. Verify current terms on each provider's page.
- **Low-spec machines:** if you cannot run VMs, the M3 network labs can run in a single browser-based Linux playground
  session (for example Killercoda) and the Compose labs can be run one service group at a time; times will be longer.

## Skip guidance for experienced learners

| If you can already... | You may test out of | How to test out |
|---|---|---|
| Explain service and deployment models, regions/zones and shared responsibility | M1 (L01-L03) | Score 80%+ on the M1 knowledge checks; still do L04 (account safety) |
| Bootstrap VMs with cloud-init and debug boot failures | M2 | Complete C16-LAB07 (troubleshooting) within 45 minutes |
| Design VPCs with public/private subnets, NAT and firewall rules on any provider | M3 (except L11) | Complete C16-LAB11 within 60 minutes |
| Explain policy evaluation including explicit deny and guardrails | L16 | Complete C16-LAB18 within 45 minutes |
| Calculate availability and set RTO/RPO with a tested restore | L21-L22 | Complete C16-LAB23 and present a DR runbook |

Nobody tests out of M7: the capstone architecture package (L27) and the skill validations are required to complete the
course. Learners who already hold a provider associate certification usually skip M1-M2 and move quickly through M3-M4.
