---
id: C04-L04
title: "IPv4 addresses, masks and CIDR"
course: C04
module: C04-M2
type: mixed
level: beginner
duration: 90
lab_id: C04-LAB04
status: draft
last_reviewed: 2026-11-18
validated_on: null
---

# IPv4 addresses, masks and CIDR

## 1. Lesson introduction

Every device on the internet has an address. IPv4 addresses have been the currency of internet routing for over 40 years — 32 bits, written as four decimal octets separated by dots. The internet ran out of them in 2011. Yet they are still everywhere: every cloud instance, every container, every Kubernetes pod gets one (or borrows one through NAT). Understanding how to read, write and divide IPv4 address space is the prerequisite for routing, firewalls, VLANs, cloud networking and security groups.

This lesson teaches the mechanics: binary structure, subnet masks, CIDR notation, and how a host decides whether a destination is on the same network or needs a router. Without these mechanics, every IP-related tool — `ip route`, security groups, VPC CIDR blocks, `nftables` rules — is a black box.

## 2. Prerequisites

- C04-L01: OSI layers, IP as the layer-3 protocol.
- C04-L03: Ethernet and ARP — why a host needs to know whether a destination is local or remote.
- Comfort with binary representation of small numbers (8-bit values).

## 3. Learning objectives

After this lesson you will be able to:

1. **Convert** an IPv4 address between dotted-decimal and binary.
2. **Apply** a subnet mask to determine network and host portions of an address.
3. **Interpret** CIDR notation and calculate the network address, broadcast address, and usable host range.
4. **Determine** whether two IP addresses are on the same subnet using bitwise AND.
5. **Identify** private address ranges (RFC 1918) and explain why they exist.

## 4. Conceptual explanation

### 4.1 Key terms

| Term | Definition |
|---|---|
| **IPv4 address** | A 32-bit number identifying a network interface, written as four 0–255 octets: `192.168.1.10` |
| **Octet** | One 8-bit group in a dotted-decimal address |
| **Subnet mask** | A 32-bit mask in which consecutive 1s define the network portion and 0s the host portion |
| **CIDR notation** | Compact form: address followed by prefix length, e.g. `192.168.1.0/24` |
| **Network address** | The first address in a block; all host bits are 0; used to identify the subnet |
| **Broadcast address** | The last address in a block; all host bits are 1; sent to all hosts on the subnet |
| **Host range** | All addresses between network and broadcast; usable for assignment to interfaces |
| **RFC 1918** | The standard defining private address ranges not routable on the public internet |
| **Prefix length** | The number of 1-bits in the mask; `/24` means 24 leading 1s |
| **Bitwise AND** | The operation used to find the network address: `address AND mask` |

### 4.2 Binary structure

An IPv4 address is 32 bits. Written as four octets in decimal:

```
192       .168      .1        .10
11000000  10101000  00000001  00001010
```

Each octet is 8 bits, so the decimal values run 0–255.

**Converting decimal to binary** (or the reverse) by powers of 2:

```
Bit weights:  128  64  32  16   8   4   2   1
Octet 192:      1   1   0   0   0   0   0   0  = 128+64 = 192
Octet 168:      1   0   1   0   1   0   0   0  = 128+32+8 = 168
Octet 10:       0   0   0   0   1   0   1   0  = 8+2 = 10
```

You do not need to convert by hand in day-to-day work, but doing it once per subnet calculation builds intuition. `ipcalc` and `sipcalc` on Linux do it instantly.

### 4.3 Subnet masks

A **subnet mask** has the same 32-bit structure. The leading 1s mark the **network** portion of the address (shared by all hosts on the subnet); the trailing 0s mark the **host** portion (unique per host).

```
Mask 255.255.255.0 in binary:
11111111 11111111 11111111 00000000
│────────── 24 ones ──────────│ 8 zeros │
```

To find the **network address**, perform bitwise AND of the IP address with the mask:

```
IP:   192.168.1.10   →  11000000 10101000 00000001 00001010
Mask: 255.255.255.0  →  11111111 11111111 11111111 00000000
AND:                 →  11000000 10101000 00000001 00000000  = 192.168.1.0
```

Result `192.168.1.0` is the network address.

### 4.4 CIDR notation

Writing `255.255.255.0` for every subnet is verbose. CIDR (Classless Inter-Domain Routing, RFC 4632) instead writes the prefix length after a slash:

```
192.168.1.0/24   →  network 192.168.1.0, mask has 24 ones (255.255.255.0)
10.0.0.0/8       →  mask 255.0.0.0 (8 ones)
172.16.5.0/22    →  mask 255.255.252.0 (22 ones)
```

The host bit count = 32 − prefix. For /24: 8 host bits → 2⁸ = 256 addresses, 254 usable (subtract network and broadcast).

| CIDR | Mask | Addresses | Usable hosts |
|---|---|---|---|
| /30 | 255.255.255.252 | 4 | 2 |
| /29 | 255.255.255.248 | 8 | 6 |
| /28 | 255.255.255.240 | 16 | 14 |
| /27 | 255.255.255.224 | 32 | 30 |
| /26 | 255.255.255.192 | 64 | 62 |
| /25 | 255.255.255.128 | 128 | 126 |
| /24 | 255.255.255.0 | 256 | 254 |
| /23 | 255.255.254.0 | 512 | 510 |
| /22 | 255.255.252.0 | 1024 | 1022 |
| /16 | 255.255.0.0 | 65536 | 65534 |

**Network and broadcast**: for `192.168.1.0/24`, the network address is `192.168.1.0` and the broadcast is `192.168.1.255` (all host bits set to 1). The usable range is `192.168.1.1` – `192.168.1.254`.

### 4.5 Is the destination local or remote?

This is the question the kernel asks for every packet it sends:

1. Apply the interface's mask to both the source IP and the destination IP using bitwise AND.
2. If the results are equal, the destination is **on the same subnet**: send a frame directly (after ARP if needed).
3. If not, the destination is **on a different subnet**: send the frame to the **default gateway**.

```bash
# Your IP: 10.1.0.25/24
# Destination: 10.1.0.1  → 10.1.0.1 AND 255.255.255.0 = 10.1.0.0  SAME (local)
# Destination: 10.2.0.5  → 10.2.0.5 AND 255.255.255.0 = 10.2.0.0  DIFFERENT (via gateway)
```

This is why MAC addresses and ARP matter: when the destination is local, the frame goes directly to it; when remote, the frame goes to the gateway.

### 4.6 Private address ranges (RFC 1918)

Three ranges are reserved for use within private networks. Routers on the public internet do not forward packets with these addresses as the destination.

| Range | CIDR | Addresses |
|---|---|---|
| 10.0.0.0 – 10.255.255.255 | 10.0.0.0/8 | ~16.7 million |
| 172.16.0.0 – 172.31.255.255 | 172.16.0.0/12 | ~1 million |
| 192.168.0.0 – 192.168.255.255 | 192.168.0.0/16 | ~65,500 |

Cloud providers (AWS, Azure, GCP) use 10.0.0.0/8 internally for VPC address space. Docker uses 172.16.0.0/12 by default for bridge networks. Home routers typically use 192.168.1.0/24. If two private networks need to communicate, their address ranges must not overlap.

**Loopback**: 127.0.0.0/8 is reserved for the local loopback interface. `127.0.0.1` is `localhost`; packets sent there never leave the machine.

**Link-local**: 169.254.0.0/16 is assigned automatically by a host when DHCP fails (APIPA on Windows, `169.254.x.x`). Seeing one in production means DHCP is broken.

## 5. Architecture and working principles

```mermaid
%% C04-D05
graph LR
    subgraph "32-bit IPv4 address"
        direction LR
        A["11000000"] --- B["10101000"] --- C["00000001"] --- D["00001010"]
        A2["192"] --- B2["168"] --- C2["1"] --- D2["10"]
    end

    subgraph "Subnet /24"
        NET["Network: 192.168.1.0"]
        BC["Broadcast: 192.168.1.255"]
        RANGE["Usable: 192.168.1.1 – 192.168.1.254 (254 hosts)"]
    end

    subgraph "CIDR prefix /24"
        MASK["Mask: 255.255.255.0\n11111111.11111111.11111111.00000000\n24 ones + 8 zeros"]
    end
```

## 6. Real-world engineering examples

**Brewbase scenario — VPC design:** Brewbase's cloud environment uses `10.10.0.0/16` for all infrastructure. Within it: `10.10.1.0/24` for web tier (256 addresses), `10.10.2.0/24` for API tier, `10.10.3.0/24` for database tier, and `10.10.4.0/22` (1022 addresses) for Kubernetes pod CIDR. When a firewall rule says `source 10.10.1.0/24 → dest 10.10.2.0/24 port 3000`, that is exactly the range calculation from this lesson.

**DevOps scenario — overlapping Docker networks:** A developer runs two Docker Compose stacks. Both use the default `172.17.0.0/16`. When both stacks are up, containers from one stack cannot reach containers from the other by IP because the networks overlap and routing is ambiguous. Fix: assign non-overlapping CIDR blocks to each project (`networks: ipam: config: - subnet: 172.20.0.0/24`).

## 7. Technical demonstration

```bash
# ipcalc — the fastest way to dissect a CIDR block
ipcalc 10.10.2.0/26
# Address:   10.10.2.0
# Netmask:   255.255.255.192 = 26
# Network:   10.10.2.0/26
# HostMin:   10.10.2.1
# HostMax:   10.10.2.62
# Broadcast: 10.10.2.63
# Hosts/Net: 62

# Check whether two addresses are on the same subnet
python3 -c "
import ipaddress
a = ipaddress.ip_interface('10.10.2.5/26')
b = ipaddress.ip_interface('10.10.2.70/26')
print('same?', a.network == b.network)   # False — 10.10.2.64/26 vs 10.10.2.0/26
"

# Show the route a packet to 8.8.8.8 would take
ip route get 8.8.8.8
# 8.8.8.8 via 10.1.0.1 dev eth0 src 10.1.0.25 uid 1000
```

## 8. Hands-on lab

**Lab C04-LAB04**: Given a set of Brewbase office addresses and a /22 block, calculate the correct /26 subnets for each zone (web, API, DB, management), verify them with `ipcalc`, and configure two network namespace interfaces to show that hosts in different /26s cannot reach each other without a router. See `labs/LAB04_Subnetting_And_Route_Decisions/README.md`.

## 9. Common mistakes and troubleshooting

| Symptom | Likely cause | Fix |
|---|---|---|
| Two hosts on same switch cannot ping each other | Assigned to different subnets; each thinks the other is remote | Verify subnet masks are identical on both hosts |
| `169.254.x.x` address visible | DHCP failed; host used APIPA | Check DHCP server availability; check network connectivity |
| Cloud route table has no route for a subnet | CIDR block not added to route table | Add a route entry in the VPC route table |
| Container cannot reach another container | Overlapping Docker bridge subnets | Assign unique CIDR to each Docker network |
| Security group rule blocks too much | Mask too broad (e.g. /8 instead of /24) | Recalculate the specific /24 or /32 needed |

## 10. Best practices

1. Document your IP address plan in an IPAM tool (phpIPAM, NetBox) before allocating addresses — reclaiming overlapping space later is painful.
2. Leave room to grow: allocate /24s even if you only need 20 hosts today; renumbering a live subnet is disruptive.
3. Assign addresses consistently: .1 for the gateway, .2–.9 for infrastructure, .10–.254 for DHCP range, .0 and .255 for network/broadcast.
4. Use RFC 1918 ranges for all private infrastructure; avoid 192.168.0.0/24 and 192.168.1.0/24 (home-router defaults) in cloud or office environments.
5. When splitting a block for Kubernetes, reserve a /22 or larger for pod CIDR — node counts grow.
6. Never route 169.254.0.0/16 or 127.0.0.0/8 on your network; block them at the perimeter.

## 11. Knowledge check

1. How many usable host addresses does a /28 subnet provide?
   - a) 16
   - b) 30
   - **c) 14** ★
   - d) 32

2. What is the network address of `172.16.5.130/26`?
   - a) 172.16.5.0
   - b) 172.16.5.64
   - **c) 172.16.5.128** ★
   - d) 172.16.5.192

3. Which RFC 1918 range is used by default for Docker bridge networks?
   - a) 10.0.0.0/8
   - **b) 172.16.0.0/12** ★
   - c) 192.168.0.0/16
   - d) 100.64.0.0/10

4. A host at `10.0.1.5/24` wants to reach `10.0.2.5`. What happens?
   - a) Direct ARP to 10.0.2.5
   - b) The packet is dropped as unreachable
   - **c) The frame is sent to the default gateway** ★
   - d) The host broadcasts to find 10.0.2.5

5. What does the broadcast address `10.1.0.255` in network `10.1.0.0/24` mean?
   - **a) A packet to this address is delivered to every host in 10.1.0.0/24** ★
   - b) It is the gateway address
   - c) It is the first usable host address
   - d) It is unroutable and reserved

6. In CIDR `192.168.10.0/22`, what is the last usable host address?
   - a) 192.168.10.254
   - b) 192.168.11.255
   - **c) 192.168.13.254** ★
   - d) 192.168.12.254

7. What does seeing `169.254.x.x` on a production server indicate?
   - a) The server is using a link-local address by design
   - **b) DHCP failed and the server assigned itself an APIPA address** ★
   - c) The server is a DHCP server
   - d) The server has two IP addresses

8. How do you determine whether two IPs are on the same subnet?
   - a) Compare the first two octets
   - b) Check if both IPs are RFC 1918
   - **c) Apply bitwise AND with the mask to both IPs and compare results** ★
   - d) Ping them from a third host

## 12. Practical assignment

1. Using only pen and paper (then verify with `ipcalc`): divide `10.20.0.0/22` into four equal subnets. For each, state: network address, broadcast address, first and last usable host, and mask in dotted-decimal.
2. Write a short Python script that takes a CIDR string from the command line and prints: network address, broadcast, usable host range, and number of usable hosts. Use only the `ipaddress` module from the standard library.
3. On the course VM, run `ip addr show` on each interface. For each interface that has an IPv4 address, state whether the destination `8.8.8.8` would be local or remote given that interface's subnet mask. Then verify your answer with `ip route get 8.8.8.8`.

## 13. Lesson summary

An IPv4 address is 32 bits written as four decimal octets. A subnet mask has the same structure; its leading 1s mark the network portion. CIDR notation combines address and prefix length in one string (`x.x.x.x/n`). The network address sets all host bits to 0; the broadcast sets them all to 1; the usable range is everything in between. A host determines whether a destination is local by ANDing both IPs with the mask and comparing results; if different, the packet goes to the default gateway. Private address ranges (RFC 1918) are not routed on the public internet and are the building blocks of all private cloud and office networks.

## 14. Further learning

- RFC 4632: Classless Inter-Domain Routing (CIDR) — the original specification.
- RFC 1918: Address Allocation for Private Internets — why private ranges exist.
- `ipcalc` and `sipcalc` command-line tools for quick subnet calculations.
- Python `ipaddress` module documentation for programmatic address manipulation.
- C04-L05: VLSM — allocating subnets of different sizes from one block.
- C04-L06: IPv6 — a 128-bit answer to IPv4 exhaustion.
