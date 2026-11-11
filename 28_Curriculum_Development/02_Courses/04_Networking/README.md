# C04 Computer Networking from Scratch

> Status: **draft** (syllabus only; no lessons written yet) · Version 0.1 · Updated 2026-11-11
> Level: foundation → intermediate · About 78 hours · 8 modules · 25 lessons · 24 labs
> Source of truth: [`syllabus.yaml`](syllabus.yaml). `Course_Syllabus.md`, `Learning_Objectives.md` and `Further_Reading.md` are generated from it.

## What this course is

Most production incidents involve a name that does not resolve, a route that does not return, a firewall that drops, a
certificate that expired or a load balancer that has no healthy backend. This course teaches networking from the wire
upwards so you can reason about all of them. You build a small virtual network on one Linux VM out of network
namespaces, bridges and a Linux router, then add DNS, DHCP, NAT, a firewall, TLS, SSH tunnels, a WireGuard VPN, NGINX and
HAProxy load balancers and an emulated CDN edge. Every protocol is opened up in a packet capture, and every module from the
second onwards includes a lab that starts broken.

## Who it is for

- Beginners who have finished C01 and need the networking every DevOps, SRE, cloud and infrastructure role assumes.
- Developers who cannot yet explain why a request times out, returns 502 or fails TLS.
- Administrators who use `ping` and `ipconfig` and want packet-level understanding and a troubleshooting method.
- Anyone preparing for interviews built around subnetting and "what happens when you type a URL".

## What you will be able to do

- Explain encapsulation and the job of each layer, and read headers in a packet capture.
- Subnet IPv4 networks in your head, design a VLSM address plan and run dual-stack IPv6.
- Build routed networks with VLANs, NAT and a default-deny stateful firewall on Linux.
- Run and trace DNS (BIND 9, Unbound) and DHCP (Kea), including relays.
- Inspect TCP, HTTP/1.1, HTTP/2, HTTP/3 and TLS 1.3, and fix certificate errors.
- Use SSH bastions and tunnels and build a WireGuard site-to-site VPN, including MTU fixes.
- Put NGINX and HAProxy in front of replicated services with TLS and health checks.
- Diagnose broken networks with a layered method and write a clear incident note.
- Map VPCs, subnets, route tables, gateways, security groups and peering to the concepts underneath.

## How the course is organised

| Module | Title | Lessons | Broken-environment lab |
|---|---|---|---|
| C04-M1 | How networks carry data | L01-L03 | (foundations) |
| C04-M2 | IP addressing and subnetting | L04-L06 | LAB05 wrong masks and gateway |
| C04-M3 | Moving packets between networks | L07-L10 | LAB10 routing, forwarding and firewall faults |
| C04-M4 | Transport and the services every network needs | L11-L13 | LAB13 DHCP relay and options |
| C04-M5 | Application protocols and security on the wire | L14-L17 | LAB15 certificate errors |
| C04-M6 | Load balancing, reverse proxies and CDNs | L18-L21 | LAB20 502/503 behind HAProxy |
| C04-M7 | Packet analysis and network troubleshooting | L22-L23 | LAB22 captures, LAB23 the gauntlet |
| C04-M8 | Cloud networking concepts | L24-L25 | LAB25 hub-and-spoke reachability |

Skill validations: C04-SV1 plan and build a routed network, C04-SV2 publish a service securely behind a load balancer,
C04-SV3 troubleshoot a broken network under time pressure, C04-SV4 analyse an unseen packet capture.

## Time

About 60 hours of lessons and labs plus about 18 hours of assignments and skill validations. At 8-10 hours a week, plan
on eight to ten weeks. Module 7 is the densest; do not rush the gauntlet lab.

## Environment you need

- A computer with 8 GB RAM (16 GB recommended) and 40 GB free disk.
- One **Ubuntu Server 24.04 LTS** VM (2 vCPU, 4 GB RAM, 25 GB disk) in Hyper-V, VirtualBox, UTM or Multipass. WSL2 works for most labs, but the VM is the reference.
- Inside the VM: `iproute2`, `nftables`, `tcpdump`, `tshark`, `dnsutils`, BIND 9, Unbound, Kea DHCP, WireGuard tools, Docker Engine with Compose v2. The first lab installs them.
- Wireshark on your host for the capture labs.
- Our `netlab` scripts (namespaces, topologies and fault injection), supplied with the labs.

**Cost: free.** No cloud account is needed. Cloud provider implementations are taught in C16-C19.

## How to study it

1. Read each lesson's problem statement before the theory and try to predict the answer.
2. Do every lab, and keep your captures. Comparing your capture with the lesson's annotated one is where most learning happens.
3. For broken-environment labs, write your hypothesis before running a command, and finish with the incident note.
4. Repeat the subnetting drill generator until you reach 90% accuracy. Interviewers still ask.
5. Take the skill validations only after the related module labs pass their validators.

## Where it fits

- **Before:** C01 (required). C02 Linux is recommended but not required; C04-L02 gives the minimum Linux you need.
- **After:** C03, C12, C15 (cluster networking), C16-C19 (cloud networks), C20 (hybrid), C22 and C24 all build on it.
- **Paths:** core in every career path.

## Status and honesty note

This is a draft syllabus. No lesson, lab or script exists yet and nothing here has been tested. Tool versions will be
pinned and recorded in each lab when it is written.
