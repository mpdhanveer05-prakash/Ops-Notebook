# C04 Computer Networking from Scratch: Course Overview

> Draft · 2026-11-11 · Companion to [`syllabus.yaml`](syllabus.yaml) and [`README.md`](README.md)

## The problem space

Software reaches users over networks, and networks fail in ways that look like application bugs. A checkout page that
"hangs" may be an MTU black hole on a VPN. A "random" 502 may be a reverse proxy whose health check path changed. An
outage that "fixed itself after an hour" may have been a DNS TTL. Engineers who cannot see below HTTP end up restarting
things until the symptom goes away. Engineers who can read a routing table, a DNS trace and a packet capture find the
cause, fix it and stop it happening again.

This course gives learners that second ability. It starts from zero (frames, MAC addresses and binary) and finishes at
the level a mid-level DevOps or SRE engineer needs: building and troubleshooting routed, firewalled, load-balanced
networks and recognising the same building blocks inside cloud platforms.

## Where it sits in the curriculum

| Before | This course | After |
|---|---|---|
| C01 IT Fundamentals (required): computers, operating systems, client-server, virtual machines | C04 owns every protocol, routing and switching, NAT, firewalls, VPNs, load balancing and reverse proxies, CDN concepts, packet analysis, network troubleshooting and cloud networking concepts | C03 and C24 (Windows and enterprise network services), C12 (container networking), C15 (cluster networking: CNI, Services, Gateway API), C16-C19 (cloud network implementations), C20 (hybrid), C22 (incident practice), C26 (service mesh, distributed systems) |
| C02 Linux (recommended) | | |

C04 is core in all seven career paths. Because so many courses depend on it, other courses link back to its lessons
instead of re-teaching: C03-L12 and C03-L13 refresh DNS and DHCP from C04-L12 and C04-L13; C15 builds on routing, NAT and
load balancing from C04-L07, L09 and L18; C16 builds cloud architecture on C04-L24 and L25.

## What the job market says

The research behind this programme analysed 381 real job postings (276 international, 105 Indian, collected 2026-11-11).

- **Networking fundamentals appear in 69.5% of Indian postings**, a core skill, and they are heavily tested in
  interviews, typically through subnetting, DNS and "what happens when you type a URL" questions.
- **Troubleshooting** is asked for in 43.8% of international and 61.0% of Indian postings. Junior roles are scarce and are
  screened on fundamentals and debugging, not tool lists.
- **Incident response and on-call** appear in 47.1% of international and 55.2% of Indian postings; most incidents have a
  network component (DNS, TLS, load balancers, routing).
- **AWS (49.3% / 58.1%) and Azure (29.3% / 41.0%)** dominate cloud demand, and every cloud course assumes VPC-level
  networking knowledge.

The course therefore spends its depth where postings and interviews do: addressing and subnetting (two lessons plus a
drill generator), DNS, TLS and HTTP (four lessons), load balancing (four lessons) and troubleshooting (two dedicated
lessons, a 240-minute gauntlet lab and a broken-environment lab in every module from module 2).

## What learners build

- A **namespace-based virtual network** on one Ubuntu VM that grows through the course: bridges and switching, routed
  subnets for Brewbase head office, data centre and shops, VLANs, NAT, an nftables firewall, IPv6.
- **Network services** for the `brewbase.test` domain: a BIND 9 authoritative server, an Unbound resolver and Kea DHCP with a relay.
- **Secure transport**: a lab certificate authority, HTTPS with NGINX, a bastion with SSH forwarding and a WireGuard site-to-site VPN.
- **Traffic management** for the Brewbase reference application: NGINX and HAProxy in front of three `orders-api`
  replicas, TLS termination, health checks, and an emulated CDN edge with caching.
- **A laptop "VPC"** with public and private subnets, a NAT gateway and security-group-like rules, and a hub-and-spoke model.
- A **troubleshooting portfolio**: incident notes from at least eight broken-environment labs.

## How it is taught

- **Problem first.** Each lesson opens with a symptom a real team would see ("Shop 7 can reach some tills but not others").
- **Build it small, then use the real tool.** Learners address namespaces by hand before using netplan, write raw
  nftables rules before ufw, and resolve names with `dig +trace` before relying on a resolver.
- **Packet-level explanations.** 27 original diagrams (encapsulation, ARP, longest-prefix match, TCP state, DNS
  recursion, DHCP relay, TLS 1.3, NAT, load balancing, VPC) and an annotated capture for every protocol lesson.
- **Theory and practice balance.** About one third concept, two thirds hands-on. Only one lesson (C04-L18 load-balancing
  concepts) has no lab, because its practice is in the two lessons that follow.
- **Lab tiers.** Everything is local and free: `local-vm` for the namespace labs, `local-containers` for HTTP, TLS,
  NGINX, HAProxy and CDN labs, `local` for capture analysis in Wireshark. No cloud spend.
- **Brewbase.** The address plan, DNS zone, VPN and load balancers all serve the Brewbase coffee-shop system, and the
  HAProxy troubleshooting lab uses its built-in failure switches (`DROP_READINESS`, `INVENTORY_LATENCY_MS`).
- **Assessment.** Lesson knowledge checks with calculation and capture-reading questions; four skill validations, two of
  them broken-environment or analysis tasks.

## Deliberately out of scope (and who owns it)

| Topic | Owner |
|---|---|
| Linux administration, including `sshd` hardening and systemd | C02 |
| Windows DNS, DHCP and firewall administration | C03 (C03-L12, L13, L16) |
| Container networking internals and Compose networks | C12 |
| Kubernetes networking: CNI, Services, Gateway API, NetworkPolicy | C15 |
| Cloud provider VPC/VNet, load balancer and DNS services | C17 AWS, C18 Azure, C19 Google Cloud |
| Cloud network architecture and Well-Architected reviews | C16 |
| Cross-cloud and hybrid design at scale | C20 |
| Enterprise network service design (multi-site AD, DNS, DHCP), keepalived HA pairs | C24 |
| Service mesh, mTLS at scale, API gateways | C26 |
| Postmortems and incident management process | C22 |
| Vendor CLI certification content (Cisco IOS configuration) | not taught; concepts transfer, and Cisco NetAcad is listed in further reading |

Routing protocols (OSPF, BGP) are taught as concepts with an optional FRRouting stretch, matching the research guidance
that they are optional for DevOps roles.

## Currency notes

- **net-tools is deprecated.** `ifconfig`, `netstat`, `route` and `arp` are replaced by `ip` and `ss` (C04-L02).
- **iptables to nftables.** New rulesets use nftables; `iptables-nft` is a compatibility layer (C04-L10).
- **ISC DHCP server is end of life**; Kea is its maintained successor (C04-L13).
- **Let's Encrypt changes (DEP-73):** expiry emails stopped, OCSP removed, certificate lifetimes shortening towards 45
  days. Renewal must be fully automated and expiry monitored (C04-L15).
- **ingress-nginx retired (DEP-04):** the Kubernetes community ingress controller is retired; NGINX the web server and
  reverse proxy is unaffected. Kubernetes traffic management uses Gateway API in C15 (C04-L19).
- **Ubuntu 20.04 retired (DEP-40a):** labs use Ubuntu Server 24.04 LTS.
- **TLS 1.0 and 1.1** are deprecated; labs use TLS 1.3 with 1.2 as the floor.

The net-tools, nftables and ISC DHCP changes are not yet in the research deprecation data; they are listed as open
questions in the syllabus so they can be verified and given DEP ids.

## Status

Draft syllabus. No lessons, labs, scripts or diagrams exist yet and nothing has been tested.
