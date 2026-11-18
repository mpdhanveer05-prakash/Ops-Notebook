---
id: C04-L09
title: "NAT, port forwarding and connection tracking"
course: C04
module: C04-M3
type: mixed
level: intermediate
duration: 90
lab_id: C04-LAB09
status: draft
last_reviewed: 2026-11-18
validated_on: null
---

# NAT, port forwarding and connection tracking

## 1. Lesson introduction

Brewbase's 40 shops each have a router. Inside each shop: 5 tills, 2 kitchen screens, 1 printer, all with private 10.x.x.x addresses. Outside: one public IP address provided by the ISP. All 8 devices share that one public IP. When a till sends an order to the cloud, the shop router rewrites the till's private source address to the shop's public IP — that is NAT. When the cloud sends a response, the router knows which till to send it back to because it tracks the connection. When the head office VPN needs to reach the shop router itself, the router must forward packets arriving on a specific port to the router's management interface — that is port forwarding.

NAT is everywhere: home routers, cloud VPCs, Kubernetes NodePort, Docker port mapping, AWS NAT Gateway. Understanding it prevents hours of debugging when packets travel one way and not the other.

## 2. Prerequisites

- C04-L04: IP addresses and subnets — private vs routable addresses.
- C04-L07: routing — how packets move between networks.
- C04-L03: ARP — NAT operates at layer 3 but its decisions affect layer-2 reachability.

## 3. Learning objectives

After this lesson you will be able to:

1. **Explain** source NAT (SNAT/masquerade) and how it allows multiple hosts to share one public IP.
2. **Explain** destination NAT (DNAT) and port forwarding.
3. **Describe** connection tracking and explain why it is essential for stateful NAT.
4. **Configure** masquerade and DNAT rules with `nft` or `iptables`.
5. **Read** the `conntrack` table to diagnose NAT issues.

## 4. Conceptual explanation

### 4.1 Key terms

| Term | Definition |
|---|---|
| **NAT** | Network Address Translation — rewriting IP addresses (and sometimes ports) in packet headers |
| **SNAT** | Source NAT — rewrite the source IP/port in outbound packets |
| **DNAT** | Destination NAT — rewrite the destination IP/port in inbound packets |
| **Masquerade** | SNAT variant that automatically uses the outbound interface's current IP as the new source |
| **Port forwarding** | A DNAT rule that redirects packets arriving at a specific port to a different internal host/port |
| **Connection tracking** | The kernel's table of active connections used to automatically reverse-translate return packets |
| **conntrack** | The Linux kernel subsystem (and tool) that manages the connection-tracking table |
| **NAT table** | The netfilter/nftables table where NAT rules live |
| **PREROUTING** | The hook where DNAT rules run (before the routing decision) |
| **POSTROUTING** | The hook where SNAT/masquerade rules run (after the routing decision, before the packet leaves) |

### 4.2 Why NAT exists

IPv4 exhaustion (C04-L04) means there are not enough public addresses for every device. RFC 1918 defines private ranges that are not routed on the internet. NAT allows many private-addressed devices to share a few public addresses. The router maintains a **translation table** so it can match return packets to the right internal host.

### 4.3 Source NAT (SNAT) and masquerade

When a till at `10.1.7.21:50312` sends a packet to `203.0.113.10:443`:

1. The shop router sees the packet leaving via the WAN interface (public IP `1.2.3.4`).
2. SNAT rewrites: source `10.1.7.21:50312` → `1.2.3.4:50312` (or a new port if that port is in use).
3. The packet goes to the internet with public source address.
4. The return packet arrives at `1.2.3.4:50312`.
5. Connection tracking matches it to the original flow and rewrites destination: `1.2.3.4:50312` → `10.1.7.21:50312`.
6. The packet is delivered to the till.

**Masquerade** is a special case of SNAT used when the public IP is dynamic (DHCP from ISP). Instead of specifying the public IP in the rule, `masquerade` reads the outbound interface's current IP at the time of the SNAT.

### 4.4 Destination NAT (DNAT) and port forwarding

DNAT rewrites the destination. The classic use case is port forwarding:

- The shop router has public IP `1.2.3.4`.
- A DNAT rule: "packets arriving at `1.2.3.4:22` → rewrite destination to `10.1.7.253:22`" (the shop router's internal management IP).
- Packets arriving at the public IP port 22 are silently redirected to the internal host.
- The internal host sees the packet as if it were addressed to itself.

DNAT runs in the **PREROUTING** hook — before the routing decision — so the kernel routes the rewritten destination address.

### 4.5 Connection tracking

NAT alone would work for one packet but packets travel in flows. The kernel's **connection tracking** (conntrack) subsystem tracks every connection:

```
proto  src             dst             state
tcp    10.1.7.21:50312  203.0.113.10:443  ESTABLISHED
```

For each tracked connection, conntrack stores the **original** and **reply** tuples. When a return packet arrives, conntrack matches the reply tuple, retrieves the original, and reverses the NAT automatically — without needing to re-evaluate the NAT rules.

```bash
# View the conntrack table
sudo conntrack -L
# or
sudo cat /proc/net/nf_conntrack
```

Conntrack has a maximum size (default 65536 entries on many systems). Under heavy load (thousands of short connections) it can fill up, causing new connections to fail with "table full" errors.

### 4.6 NAT in Docker and Kubernetes

Docker uses iptables DNAT for port mapping. `docker run -p 8080:80` creates a DNAT rule: packets to host:8080 → container:80. `docker ps` shows the port mapping; `iptables -t nat -L -n` shows the actual rules.

Kubernetes NodePort works the same way: a NodePort service creates DNAT rules on every node, redirecting traffic from nodeIP:nodePort to the pod's clusterIP and port. kube-proxy manages these rules.

## 5. Architecture and working principles

```mermaid
%% C04-D10
sequenceDiagram
    participant T as Till 10.1.7.21:50312
    participant R as Shop Router<br/>private: 10.1.7.1<br/>public: 1.2.3.4
    participant S as Cloud API 203.0.113.10:443

    Note over R: conntrack table initially empty

    T->>R: SYN<br/>src: 10.1.7.21:50312<br/>dst: 203.0.113.10:443
    Note over R: POSTROUTING SNAT<br/>src rewritten to 1.2.3.4:50312<br/>conntrack: 10.1.7.21:50312 ↔ 1.2.3.4:50312
    R->>S: SYN<br/>src: 1.2.3.4:50312<br/>dst: 203.0.113.10:443

    S->>R: SYN-ACK<br/>src: 203.0.113.10:443<br/>dst: 1.2.3.4:50312
    Note over R: conntrack match → reverse SNAT<br/>dst rewritten to 10.1.7.21:50312
    R->>T: SYN-ACK<br/>src: 203.0.113.10:443<br/>dst: 10.1.7.21:50312

    Note over T,S: Connection established; subsequent packets follow same conntrack entry
```

## 6. Real-world engineering examples

**Brewbase scenario — NAT at the shop router:** Every shop has a consumer-grade router running masquerade. The ISP assigns a dynamic public IP. The rule is a single `masquerade` on the WAN interface. When the ISP changes the public IP (e.g. router reboot), masquerade automatically picks up the new address. This is why tills can reach the cloud without static public IPs.

**DevOps scenario — NAT gateway in AWS:** AWS VPC private subnets have no direct internet route. A NAT Gateway (a managed AWS service, essentially SNAT) in the public subnet allows instances in private subnets to reach the internet for updates and API calls. The instances never get a public IP; only outbound traffic is allowed. This is the standard Brewbase cloud architecture for the API servers (C04-L24).

## 7. Technical demonstration

Configure masquerade and port forwarding with `nft` on the course VM:

```bash
# View current NAT rules
sudo nft list table ip nat 2>/dev/null || echo "No nat table"

# Create a NAT table
sudo nft add table ip nat
sudo nft add chain ip nat POSTROUTING '{ type nat hook postrouting priority 100; }'
sudo nft add chain ip nat PREROUTING '{ type nat hook prerouting priority -100; }'

# Masquerade all outbound traffic on eth0 (SNAT)
sudo nft add rule ip nat POSTROUTING oif eth0 masquerade

# Port forwarding: redirect inbound port 2222 to 10.1.7.253:22
sudo nft add rule ip nat PREROUTING iif eth0 tcp dport 2222 dnat to 10.1.7.253:22

# View rules
sudo nft list table ip nat

# Check conntrack table
sudo conntrack -L tcp
```

## 8. Hands-on lab

**Lab C04-LAB09**: Build a three-namespace topology (client, router, server). Configure SNAT on the router namespace so the client can reach the server using the router's IP. Then add a DNAT rule to forward port 8080 on the router to port 80 on the server. Verify with `curl` and inspect the conntrack table. See `labs/LAB09_NAT_And_Port_Forwarding/README.md`.

## 9. Common mistakes and troubleshooting

| Symptom | Likely cause | Fix |
|---|---|---|
| Outbound works, nothing reaches internal hosts | No DNAT rule | Add a port-forwarding DNAT rule |
| Connections randomly fail under load | conntrack table full | Increase `net.netfilter.nf_conntrack_max`; tune timeouts |
| Docker port mapping not working | iptables DOCKER chain not populated | Restart Docker; check `iptables -t nat -L DOCKER -n` |
| Return traffic dropped | IP forwarding disabled | `sysctl net.ipv4.ip_forward=1` |
| Public service unreachable but server is healthy | DNAT rule missing or on wrong hook | Verify DNAT is in PREROUTING; check rule order |
| NAT breaks after IP change on WAN | SNAT rule with hard-coded old IP | Use `masquerade` instead of a fixed SNAT IP |

## 10. Best practices

1. Use masquerade (not a fixed SNAT address) on interfaces with dynamic IPs.
2. Monitor conntrack table utilisation on heavily loaded routers; tune `nf_conntrack_max` before hitting the limit.
3. Use DNAT for port forwarding to internal services; never expose those services directly on the public interface.
4. Log dropped/invalid conntrack states separately from firewall drops — they indicate different root causes.
5. In Docker and Kubernetes, understand that port-mapping rules are managed by the runtime; do not add conflicting manual rules.
6. Prefer stateful firewall rules (using conntrack state: `ct state established,related accept`) over stateless rules — they are more efficient and correct.

## 11. Knowledge check

1. What does SNAT stand for and what does it rewrite?
   - a) Stateful NAT; rewrites destination IP
   - **b) Source NAT; rewrites the source IP/port in outbound packets** ★
   - c) Secure NAT; encrypts the IP header
   - d) Secondary NAT; adds a second IP address

2. At which Netfilter hook does DNAT run?
   - a) POSTROUTING
   - b) FORWARD
   - **c) PREROUTING** ★
   - d) OUTPUT

3. Why is connection tracking essential for NAT?
   - a) To count how many hosts are behind the NAT
   - b) To encrypt return traffic
   - **c) To match return packets to the original flow and reverse the address translation automatically** ★
   - d) To block incoming connections

4. What happens when the conntrack table is full?
   - a) Old connections are compressed
   - b) The router reboots
   - **c) New connections fail because they cannot be tracked** ★
   - d) Connections are queued

5. What is the difference between SNAT and masquerade?
   - a) SNAT works on TCP, masquerade works on UDP
   - **b) SNAT uses a fixed source IP; masquerade automatically uses the current outgoing interface IP** ★
   - c) Masquerade is stateless; SNAT is stateful
   - d) They are identical

6. Which command shows the Linux kernel connection-tracking table?
   - a) `ip route show`
   - b) `ss -tn`
   - **c) `conntrack -L`** ★
   - d) `netstat -s`

7. How does Docker implement the `-p 8080:80` port mapping?
   - a) By creating a VLAN sub-interface
   - b) By configuring a software load balancer
   - **c) By adding a DNAT rule in the iptables nat table** ★
   - d) By proxy-forwarding all packets through dockerd

8. A client in `10.0.0.0/8` sends a packet to a server at `203.0.113.5:443` through a router. The router uses SNAT to rewrite the source to its public IP `5.6.7.8`. What address does the server see as the source?
   - a) 10.0.0.1
   - **b) 5.6.7.8** ★
   - c) The router's private IP
   - d) 0.0.0.0

## 12. Practical assignment

1. On the course VM, run `sudo conntrack -L` while browsing a web page (or running `curl https://example.com`). Identify the connection entry. Record the original and reply tuples. Explain what each field means.
2. Write the `nft` commands to configure a NAT table with: (a) masquerade on the WAN interface `eth0`, and (b) a DNAT rule forwarding TCP port 2222 on `eth0` to `192.168.1.10:22`. Show the full `nft list ruleset` output you would expect.
3. Explain why a server behind NAT cannot receive an inbound TCP connection without port forwarding, even if the NAT router has a public IP.

## 13. Lesson summary

NAT rewrites IP addresses (and ports) in packet headers to allow private-addressed hosts to communicate with the internet (SNAT) and to redirect inbound connections to internal services (DNAT). The Linux kernel's connection-tracking subsystem maintains a table of active flows; when a return packet arrives, conntrack matches it to the original flow and automatically reverses the translation. Masquerade is a convenient SNAT variant for dynamic IPs. DNAT runs in the PREROUTING hook; SNAT in POSTROUTING. NAT is fundamental to home routers, cloud NAT gateways, Docker port mapping and Kubernetes NodePort.

## 14. Further learning

- RFC 3022: Traditional IP Network Address Translator (NAT) — the original specification.
- `nft(8)` man page and the nftables wiki at wiki.nftables.org.
- `conntrack-tools` documentation at conntrack-tools.netfilter.org.
- C04-L10: firewalls and packet filtering — stateful NAT and stateful firewall rules are closely related.
- Kubernetes NodePort and kube-proxy documentation.
