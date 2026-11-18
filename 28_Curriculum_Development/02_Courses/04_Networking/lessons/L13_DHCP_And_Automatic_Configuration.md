---
id: C04-L13
title: "DHCP and automatic configuration"
course: C04
module: C04-M4
type: mixed
level: intermediate
duration: 90
lab_id: C04-LAB13
status: draft
last_reviewed: 2026-11-18
validated_on: null
---

# DHCP and automatic configuration

## 1. Lesson introduction

A new Brewbase shop opens. The network engineer plugs in 5 tills, 2 kitchen screens, a printer and a router. Within seconds, every device has an IP address, a default gateway, a DNS server address and the correct subnet mask. Nobody typed anything. That is DHCP.

DHCP (Dynamic Host Configuration Protocol) automates IP address assignment and delivers network configuration to clients. Without it, every device must be configured manually — practical for 5 devices, impossible for 500. Cloud instances, containers, Kubernetes nodes, smartphones, laptops — all use DHCP (or its IPv6 cousin SLAAC) to obtain their network configuration.

Understanding DHCP matters when: clients get the wrong IP, two clients get the same IP, a new VLAN has no addressing, or a cloud instance cannot reach the internet because DHCP failed at startup.

## 2. Prerequisites

- C04-L03: ARP and broadcasts — DHCP uses broadcasts.
- C04-L04: IP subnets — DHCP hands out addresses within a subnet.
- C04-L12: DNS — DHCP also delivers the DNS server address.

## 3. Learning objectives

After this lesson you will be able to:

1. **Describe** the DHCP DORA exchange (Discover, Offer, Request, Acknowledge).
2. **Explain** DHCP leases, renewals and releases.
3. **Distinguish** dynamic addresses, reservations and static addresses.
4. **Configure** a basic DHCP server using `dnsmasq`.
5. **Troubleshoot** DHCP failures using `dhclient -v` and `tcpdump`.

## 4. Conceptual explanation

### 4.1 Key terms

| Term | Definition |
|---|---|
| **DHCP** | Dynamic Host Configuration Protocol (RFC 2131) — automates IP address assignment |
| **DORA** | Discover, Offer, Request, Acknowledge — the four-message exchange to get a lease |
| **Lease** | A time-limited assignment of an IP address to a client |
| **Lease time** | How long the IP is reserved for the client |
| **Renewal** | At T1 (50% of lease) the client asks the server to extend the lease |
| **Rebind** | At T2 (87.5% of lease) the client broadcasts to any DHCP server if the original does not respond |
| **DHCP relay** | A device that forwards DHCP broadcasts between subnets (broadcasts do not cross routers) |
| **Reservation** | A permanent assignment of a specific IP to a client, based on MAC address |
| **Pool** | The range of addresses a DHCP server can assign dynamically |
| **Options** | Configuration delivered with the lease: gateway (option 3), DNS (option 6), domain name (option 15) |

### 4.2 The DORA exchange

DHCP uses UDP: client port 68, server port 67. Because the client has no IP yet, it uses broadcasts.

```
1. DISCOVER: client sends UDP broadcast (src 0.0.0.0:68, dst 255.255.255.255:67)
   "I need an IP address. My MAC is aa:bb:cc:dd:ee:ff."

2. OFFER: server unicasts (or broadcasts) an offer
   "I offer you 10.1.0.25 with mask 255.255.255.0, lease 86400 s, gateway 10.1.0.1."

3. REQUEST: client broadcasts the chosen offer (there may be multiple servers)
   "I accept the offer from server 10.1.0.1 for IP 10.1.0.25."

4. ACKNOWLEDGE: server confirms the lease
   "IP 10.1.0.25 is yours for 86400 s. Gateway: 10.1.0.1. DNS: 10.1.0.1."
```

The client then configures its interface with the offered IP, mask, gateway and DNS, and sends a gratuitous ARP to detect conflicts.

**Why broadcast in step 3?** The client may have received offers from multiple DHCP servers. Broadcasting the REQUEST allows all servers to see which offer was chosen; non-chosen servers return their offered addresses to their pools.

### 4.3 Lease lifecycle

```
Time 0:   DORA — lease obtained for 86400 s
Time T1 (43200 s, 50%): unicast renewal to original server
  → Server: ACK (extends lease from now)
Time T2 (75600 s, 87.5%): broadcast rebind (original server unresponsive)
  → Any DHCP server on the network can respond
Time 86400 s: lease expires — client must stop using the IP
  → Client: new DORA cycle
```

**Release**: `dhclient -r` sends a DHCPRELEASE, returning the IP to the pool. After a release, the IP is available for other clients immediately.

### 4.4 Static vs dynamic vs reservation

| Type | How set | Use case |
|---|---|---|
| **Dynamic** | DHCP pool, assigned on request | Workstations, laptops, phones |
| **Reservation** | DHCP server, keyed by MAC | Servers, printers, infrastructure — same IP every time, configured centrally |
| **Static** | Manually on the device | Emergency management, devices that must work without DHCP |

Reservations are preferable to static addresses on managed devices: the IP is in the DHCP server's database (visible in one place) and the device itself is configured for DHCP (simpler).

### 4.5 DHCP relay

DHCP uses broadcasts, which routers do not forward. A shop with VLAN 10 (tills) and VLAN 20 (kitchen screens) needs DHCP on both. Options:
- Run one DHCP server per VLAN (more servers to manage).
- Run one central DHCP server and configure a **DHCP relay agent** (IP helper) on each VLAN's gateway interface. The relay agent converts broadcasts to unicast UDP and forwards them to the central server, adding the client's subnet in the giaddr (gateway IP address) field so the server knows which pool to use.

## 5. Architecture and working principles

```mermaid
%% C04-D14
sequenceDiagram
    participant C as Client<br/>(Till, no IP)
    participant SW as Switch/Network
    participant S as DHCP Server<br/>(shop router)

    C->>SW: DISCOVER (broadcast 255.255.255.255:67)<br/>src: 0.0.0.0, chaddr: aa:bb:cc:dd:ee:ff
    SW->>S: Flood to all ports (broadcast)

    S->>C: OFFER (unicast or broadcast)<br/>yiaddr: 10.1.0.25, lease: 86400 s<br/>options: gw=10.1.0.1, dns=10.1.0.1

    C->>SW: REQUEST (broadcast)<br/>"I accept 10.1.0.25 from server 10.1.0.1"

    S->>C: ACK (unicast)<br/>Lease confirmed: 10.1.0.25 / 86400 s

    Note over C: Configure interface: 10.1.0.25/24<br/>route add default via 10.1.0.1<br/>resolv.conf: nameserver 10.1.0.1

    Note over C,S: T1=43200 s: Renewal
    C->>S: REQUEST (unicast to server)
    S->>C: ACK (lease extended)
```

## 6. Real-world engineering examples

**Brewbase scenario — DHCP reservation for POS terminals**: Each Brewbase till is a managed POS terminal. The DHCP server has a reservation mapping each till's MAC address to a specific IP (`10.1.7.21` to `10.1.7.25`). The firewall rules are written against these specific IPs. When a till is replaced (new MAC), the network engineer updates the reservation in one place. The till itself is still set to DHCP — no manual IP configuration on the device.

**DevOps scenario — cloud instance IP from DHCP**: AWS, Azure and GCP assign instance IPs via DHCP. When you launch an EC2 instance, the cloud metadata service acts as a DHCP server and assigns the IP configured in the VPC subnet. The instance's cloud-init script runs the DHCP client at boot. If the DHCP client fails to start (e.g. misconfigured AMI), the instance cannot connect to the internet or reach other services — it boots but is network-isolated.

## 7. Technical demonstration

```bash
# Release current lease and request a new one (triggers DORA)
sudo dhclient -v -r eth0   # release
sudo dhclient -v eth0      # acquire

# Watch DHCP traffic
sudo tcpdump -i eth0 port 67 or port 68 -n

# Check current lease
cat /var/lib/dhcp/dhclient.leases
# or
ip addr show eth0  # shows the assigned IP

# Configure a simple DHCP server with dnsmasq
# /etc/dnsmasq.d/dhcp.conf:
# dhcp-range=10.1.0.100,10.1.0.200,255.255.255.0,86400
# dhcp-option=3,10.1.0.1          # gateway
# dhcp-option=6,10.1.0.1          # DNS server
# dhcp-host=aa:bb:cc:dd:ee:ff,till-01,10.1.0.21  # reservation
```

## 8. Hands-on lab

**Lab C04-LAB13**: Configure a dnsmasq DHCP server in one network namespace and a DHCP client in another. Watch the DORA exchange with tcpdump. Add a reservation for the client's MAC. Verify that the client always gets the same reserved IP. See `labs/LAB13_DHCP_Server_Client_And_Reservation/README.md`.

## 9. Common mistakes and troubleshooting

| Symptom | Likely cause | Fix |
|---|---|---|
| Client gets `169.254.x.x` | DHCP server not reachable | Check DHCP server running; check broadcast path; check VLAN on client port |
| IP conflict | Two DHCP servers on the same subnet (DHCP rogue) | Use DHCP snooping on managed switches; check for misconfigured devices |
| Client always gets different IP | No reservation; pool exhausted then freed IPs reassigned | Add a reservation by MAC; increase pool size |
| DHCP works but DNS does not | Option 6 (DNS) not set in DHCP response | Add `dhcp-option=6,<dns-ip>` to DHCP server config |
| New VLAN devices have no IP | No DHCP pool for the new subnet; no relay if separate server | Add pool for the new subnet; configure DHCP relay on the gateway |
| Long boot time waiting for IP | DHCP server slow to respond | Check DHCP server load; verify switch port mode is correct |

## 10. Best practices

1. Use reservations (not static IPs on devices) for servers, printers, and infrastructure.
2. Keep pool sizes larger than you need: address exhaustion causes random connectivity failures.
3. Set appropriate lease times: short leases (1–4 h) for dynamic WiFi; long leases (24 h) for wired devices.
4. Enable DHCP snooping on managed switches to prevent rogue DHCP servers.
5. Document all reservations in your IPAM tool alongside the device MAC and hostname.
6. Test DHCP failover: what happens when the DHCP server is rebooted? Clients with valid leases continue; new clients fail to obtain IPs.
7. In cloud environments, never override DHCP-assigned addresses — the cloud control plane expects the DHCP-assigned IP.

## 11. Knowledge check

1. What does DORA stand for in DHCP?
   - a) Detect, Obtain, Reserve, Assign
   - **b) Discover, Offer, Request, Acknowledge** ★
   - c) Distribute, Offer, Route, Accept
   - d) Detect, Open, Respond, Allocate

2. Why does the client broadcast the DHCP REQUEST (step 3)?
   - a) The client does not know the server's MAC yet
   - b) To reach all hosts on the subnet
   - **c) To inform other DHCP servers (that may also have sent offers) which offer was accepted** ★
   - d) Because the server's IP is not yet known

3. At what percentage of the lease time does T1 (unicast renewal) occur?
   - a) 25%
   - **b) 50%** ★
   - c) 75%
   - d) 87.5%

4. What is a DHCP reservation?
   - a) A temporary address hold during DORA
   - **b) A permanent assignment of a specific IP to a client, keyed by MAC address** ★
   - c) An IP address set manually on the device
   - d) A pool of addresses reserved for a VLAN

5. Why can't DHCP broadcasts cross a router without a relay agent?
   - **a) Routers by default drop broadcasts; they do not forward them between subnets** ★
   - b) DHCP uses TCP, which requires an established connection
   - c) Broadcasts have no IP header
   - d) Routers change the DHCP message format

6. Which DHCP option number delivers the default gateway?
   - a) Option 1
   - b) Option 6
   - **c) Option 3** ★
   - d) Option 15

7. What does `dhclient -r eth0` do?
   - a) Renews the DHCP lease on eth0
   - **b) Releases the DHCP lease and removes the IP from eth0** ★
   - c) Resets the DHCP server
   - d) Shows the current lease

8. A cloud instance boots but cannot ping its gateway. What is the first thing to check?
   - a) The firewall rules
   - **b) Whether DHCP completed successfully and the instance has an IP address** ★
   - c) The route table
   - d) The DNS resolver

## 12. Practical assignment

1. On the course VM, run `sudo tcpdump -i eth0 port 67 or port 68 -n -e &` then `sudo dhclient -v -r eth0 && sudo dhclient -v eth0`. Record the DORA exchange: list all four message types, the source/destination IP and MAC, and the offered IP and options.
2. Write a complete `dnsmasq` configuration for a DHCP server serving the VLAN 10 subnet `10.10.10.0/24`: pool `10.10.10.100`–`10.10.10.200`, gateway `10.10.10.1`, DNS `10.10.10.1`, and a reservation for MAC `aa:bb:cc:11:22:33` → `10.10.10.21` with hostname `till-01`.
3. Explain what happens to a device that is online when the DHCP lease expires and no server is available to renew it.

## 13. Lesson summary

DHCP automatically assigns IP addresses and delivers network configuration (gateway, DNS, subnet mask) through a four-message exchange (DORA). Leases expire and are renewed at T1 (50%) and T2 (87.5%). Reservations bind specific IPs to MACs for predictable assignment. Broadcasts do not cross routers; DHCP relays forward the messages as unicast to a central server. DHCP is used in every environment — physical shops, office networks, cloud instances and Kubernetes nodes. Failures manifest as `169.254.x.x` addresses or boot-time timeouts.

## 14. Further learning

- RFC 2131: Dynamic Host Configuration Protocol — the original specification.
- RFC 3315: DHCPv6 for IPv6.
- `dhclient(8)` and `dnsmasq(8)` man pages.
- C04-L06: IPv6 SLAAC — the IPv6 alternative to DHCP for address assignment.
- Infoblox/ISC DHCP server documentation for enterprise deployments.
