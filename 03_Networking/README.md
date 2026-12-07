# 03 - Networking

> Module guide · Last verified: 2026-11-11 · Part of the DevOps / SRE / Cloud / Platform Engineering learning catalogue

## Subject overview

Most production incidents involve DNS, TLS, load balancers or routing. This module covers the OSI/TCP-IP models, addressing and subnetting, core protocols, proxies and load balancing, VPNs, firewalls and NAT - the knowledge needed for cloud VPC design and network troubleshooting.

## Important concepts

- OSI and TCP/IP models; encapsulation
- IPv4/IPv6 addressing, CIDR and subnetting
- TCP vs UDP, ports, the three-way handshake
- DNS resolution, record types, TTL and caching
- HTTP/HTTPS, status codes, headers; TLS handshake and certificates
- DHCP, ARP, routing and switching basics, NAT
- Firewalls and security groups; VPNs
- Load balancing (L4/L7), reverse proxies, CDNs
- Network troubleshooting (ping, traceroute, dig, curl -v, tcpdump, Wireshark)
- Cloud networking: VPCs, subnets, route tables, gateways, private endpoints

## Recommended learning order

Work through these in order (sorted by learning stage, then difficulty, theory before practice):

| ID | Resource | Type | Level | Nature | Cost | Stage | Why |
|---|---|---|---|---|---|---|---|
| M03-004 | [Professor Messer CompTIA Network+ (N10-009) Training Course](https://www.professormesser.com/network-plus/n10-009/n10-009-video/n10-009-training-course/) | Video Course | Beginner | Theoretical | Free | Stage 1-2 | Complete free exam-aligned video course; the most popular free structured networking course for beginners |
| M03-002 | [Cisco Networking Academy: Networking Basics](https://www.netacad.com/courses/networking-basics) | Course / Structured Programme | Beginner | Combined | Free (registration required) | Stage 1-2 | Free, self-paced official Cisco course with simulated labs and a digital badge; widely recognised by Indian and global employers |
| M03-005 | [Practical Networking: Subnetting Mastery](https://www.practicalnetworking.net/stand-alone/subnetting-mastery/) | Tutorial / Guide | Beginner | Combined | Free | Stage 1-2 | Clear, practical method for subnetting that many learners find easier than textbook approaches |
| M03-013 | [Tech Fundamentals (Adrian Cantrill)](https://learn.cantrill.io/p/tech-fundamentals) | Course / Structured Programme | Beginner | Combined | Free (registration required) | Stage 1-2 | Free course from a highly rated AWS instructor; teaches the fundamentals his paid AWS courses assume |
| M03-008 | [Mess With DNS](https://messwithdns.net/) | Hands-on Lab / Platform | Beginner | Practical | Free | Stage 1-3 | Free, safe playground that makes DNS concrete; DNS problems cause a large share of real outages |
| M03-012 | [SSH Essentials: Working with SSH Servers, Clients, and Keys](https://www.digitalocean.com/community/tutorials/ssh-essentials-working-with-ssh-servers-clients-and-keys) | Tutorial / Guide | Beginner | Practical | Free | Stage 1-2 | Practical reference for the protocol DevOps engineers use every day |
| M03-003 | [Getting Started with Cisco Packet Tracer](https://www.netacad.com/courses/getting-started-cisco-packet-tracer) | Hands-on Lab / Platform | Beginner | Practical | Free (registration required) | Stage 2-3 | Free official simulator; the most practical way to experiment with routing and switching at zero cost |
| M03-001 | [Computer Networks: A Systems Approach](https://book.systemsapproach.org/) | Book | Beginner-Intermediate | Theoretical | Free | Stage 2-3 | Free, open-source edition of a classic networking textbook, continually updated by its authors |
| M03-006 | [MDN Web Docs: HTTP](https://developer.mozilla.org/en-US/docs/Web/HTTP) | Official Documentation | Beginner-Intermediate | Theoretical | Free | Stage 2-3 | The authoritative open reference for HTTP, used daily when debugging APIs, ingress and load balancers |
| M03-010 | [NGINX documentation](https://nginx.org/en/docs/) | Official Documentation | Beginner-Intermediate | Combined | Free | Stage 2-4 | Official reference for one of the most deployed web servers and reverse proxies |
| M03-007 | [The Illustrated TLS 1.3 Connection](https://tls13.xargs.org/) | Tutorial / Guide | Intermediate | Theoretical | Free | Stage 3-4 | Uniquely clear byte-by-byte walkthrough that demystifies TLS for engineers who manage certificates and ingress |
| M03-009 | [Wireshark User's Guide](https://www.wireshark.org/docs/wsug_html_chunked/) | Official Documentation | Intermediate | Combined | Free | Stage 3-5 | Official guide to the industry-standard packet analyser used in network and SRE troubleshooting |
| M03-011 | [nftables wiki (Linux firewalling)](https://wiki.nftables.org/) | Official Documentation | Intermediate | Combined | Free | Stage 3-4 | Official documentation for the modern Linux packet-filtering framework |

### Also relevant (primary home in another module)

| ID | Resource | Type | Level | Cost |
|---|---|---|---|---|
| M13-025 | [Everything you should know about certificates and PKI but are too afraid to ask](https://smallstep.com/blog/everything-pki/) | Engineering Blog / Case Study | Intermediate-Advanced | Free |
| M08-012 | [Kubernetes Gateway API](https://gateway-api.sigs.k8s.io/) | Official Documentation | Intermediate-Advanced | Free |
| M24-002 | [The Cloudflare Blog (incl. detailed outage postmortems)](https://blog.cloudflare.com/) | Engineering Blog / Case Study | Intermediate-Advanced | Free |

**Coverage:** 6 theoretical · 3 practical · 7 combined; 5 official docs/standards; 3 with hands-on practice.

## Practical exercises

1. Subnet 10.0.0.0/16 into public/private subnets for three availability zones
2. Create DNS records on Mess With DNS and observe resolver queries
3. Capture and annotate a TLS 1.3 handshake in Wireshark
4. Configure NGINX as a reverse proxy and load balancer for two backend containers
5. Write nftables rules that only allow SSH and HTTPS
6. Debug a broken 'website is down' scenario using dig, curl -v and ss

## Related projects

- **B6 - Deploy a web app on a cloud VM with DNS and HTTPS** (Beginner) - see [22_GitHub_Projects](../22_GitHub_Projects/README.md#b6)
- **I7 - Cloud networking design** (Intermediate) - see [22_GitHub_Projects](../22_GitHub_Projects/README.md#i7)

## Career relevance

Core for all; especially weighted in SRE, Cloud and Infrastructure interviews ("what happens when you type a URL").

## Core vs optional

Mandatory: TCP/IP, subnetting, DNS, HTTP/TLS, load balancing basics, troubleshooting tools. Optional: routing protocols, deep packet analysis, network programming.
