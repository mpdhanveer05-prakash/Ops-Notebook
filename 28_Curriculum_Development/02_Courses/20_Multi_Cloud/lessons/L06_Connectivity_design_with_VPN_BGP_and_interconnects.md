---
id: C20-L06
title: "Connectivity design with VPN, BGP and interconnects"
course: C20
module: C20-M3
lesson_number: 6
status: draft
validated_on: null
level: specialist
type: hands-on
estimated_minutes: 180
---

## 1. Lesson introduction

Before any workload can migrate or any hybrid architecture can function, two networks that were never designed to meet must be connected. This lesson addresses the fundamentals of hybrid and cross-cloud connectivity: address planning to avoid overlap, IPsec tunnels to encrypt the path, BGP to exchange routes dynamically, and the interconnect options when VPN is not enough. The lab uses containerlab with FRRouting router images to simulate two sites connected by IPsec and BGP on a laptop — no cloud account required.

## 2. Prerequisites

- C04-L17: BGP fundamentals and AS numbers
- C20-L01: Multi-cloud definitions (to understand what "cross-cloud" means)
- C13-L11: Terraform basics (for the optional cloud lab L08)

## 3. Learning objectives

By the end of this lesson you will be able to:

1. Design a non-overlapping address plan for on-premises and two cloud environments with room for growth
2. Build a site-to-site IPsec tunnel with BGP route exchange between two simulated sites
3. Compare VPN, dedicated and partner interconnects on bandwidth, latency, cost and resilience
4. Design transit topologies (hub and spoke with transit gateways, virtual WAN, network connectivity hubs) for many networks

## 4. Conceptual explanation

### IP address management and overlap avoidance

The most common root cause of hybrid networking failures is **overlapping address space**: the on-premises network uses `10.0.0.0/8`, AWS uses `10.0.0.0/16`, and GCP uses `10.0.0.0/20`. When a packet arrives at a router, it cannot determine which network it belongs to.

**Address planning for a hybrid estate (Brewbase):**

| Environment | CIDR block | Subnets |
|---|---|---|
| On-premises | 10.10.0.0/16 | 10.10.1.0/24 (servers), 10.10.2.0/24 (users) |
| AWS us-east-1 | 10.20.0.0/16 | 10.20.1.0/24 (pub), 10.20.2.0/24 (priv) |
| GCP us-central1 | 10.30.0.0/16 | 10.30.1.0/24 (default subnet) |
| AWS us-west-2 | 10.40.0.0/16 | Reserved for future use |

Rule: allocate a /16 per environment, within a non-overlapping superblock. Never use `10.0.0.0/8` as a whole environment — it conflicts with every other RFC1918 user of the same range.

### IPsec phases

| Phase | Purpose | Key exchange |
|---|---|---|
| **IKEv2 SA (Phase 1)** | Authenticate peers; negotiate encryption parameters | Pre-shared key or certificates |
| **IPsec SA (Phase 2)** | Encrypt and authenticate traffic in the tunnel | Negotiated in Phase 1 |

**Common parameters:**
- Phase 1: `aes256, sha256, dh-group14` (or stronger)
- Phase 2: `aes256, sha256, pfs-group14`
- DPD (Dead Peer Detection): enabled, to restart tunnels after peer failure

### BGP for route exchange

A static route in a VPN configuration hardcodes remote network prefixes. As environments grow, this becomes unmaintainable. BGP solves this by dynamically advertising routes.

**BGP terms:**
- **AS (Autonomous System):** A routing domain with a unique number; on-premises typically uses a private AS (64512–65534)
- **eBGP:** BGP between different ASes — used for site-to-site
- **BGP speaker:** A router that runs BGP (FRRouting, Quagga, cloud virtual router)
- **BGP advertisement:** The routes a peer announces to its neighbour

**Typical eBGP session for a hybrid tunnel:**
```
On-premises router (AS 65001):
  Advertise: 10.10.0.0/16
  Receive from cloud: 10.20.0.0/16

Cloud virtual router (AS 64512):
  Advertise: 10.20.0.0/16
  Receive from on-premises: 10.10.0.0/16
```

### HA VPN design

A single tunnel is a single point of failure. HA design requires:
1. **Two tunnels** from one on-premises device (or two devices) to the cloud VPN gateway
2. **Two BGP sessions** (one per tunnel)
3. **Equal-cost multipath (ECMP)** to use both tunnels simultaneously or fail over automatically

Cloud providers' HA VPN gateways provide two external IP addresses and expect two tunnels from the on-premises side.

### Interconnect options

| Option | Bandwidth | Latency | Cost | When to use |
|---|---|---|---|---|
| **IPsec VPN** | Up to 10 Gbps per tunnel | Internet latency + 10–50ms overhead | Low | Branch connectivity, low-volume hybrid, proof of concept |
| **Dedicated interconnect** | 10 or 100 Gbps | < 10ms (direct fibre) | High (port + cross-connect) | High-throughput data transfer, latency-sensitive workloads |
| **Partner interconnect** | 50 Mbps – 10 Gbps | Variable | Medium | When a co-location facility is not available; use a provider that peers with the cloud |
| **Cross-cloud interconnect** | Dedicated fibre between two providers | < 10ms between providers | High | Active-active cross-cloud with guaranteed bandwidth |

**MTU and MSS clamping:** IPsec encapsulation adds overhead (typically 70–90 bytes). If the tunnel path MTU is 1500 bytes and the IPsec overhead is 86 bytes, the effective payload MTU is 1414 bytes. TCP sessions with an MSS of 1460 will have packets fragmented or blackholed. Set `tcp adjust-mss 1360` on the router interface facing the tunnel to prevent this.

### Transit topologies

As the number of networks grows (multiple VPCs, on-premises sites, branch offices), a full mesh of VPN tunnels becomes unmanageable. Transit topologies solve this:

| Topology | Provider offering | Description |
|---|---|---|
| **Hub and spoke** | AWS Transit Gateway, Azure Virtual WAN, GCP Network Connectivity Center | A central hub connects all spokes; spokes communicate via the hub |
| **Full mesh** | Manual tunnel matrix | Every network has a direct tunnel to every other; unmanageable beyond 4–5 networks |
| **Partial mesh** | Manual | High-traffic pairs connected directly; others via hub |

## 5. Architecture and working principles

```mermaid
%% Hybrid connectivity with redundant tunnels and BGP
graph TD
    subgraph "On-premises (AS 65001)"
        OP_R1[Router 1\n10.10.0.1]
        OP_R2[Router 2\n10.10.0.2]
        OP_NET[10.10.0.0/16\nservers + users]
    end

    subgraph "Cloud (AS 64512)"
        CLD_GW1[VPN Gateway\nTunnel 1 endpoint]
        CLD_GW2[VPN Gateway\nTunnel 2 endpoint]
        CLD_NET[10.20.0.0/16\ncloud VPC]
    end

    OP_R1 <-->|"Tunnel 1 (IPsec + BGP)"| CLD_GW1
    OP_R2 <-->|"Tunnel 2 (IPsec + BGP)"| CLD_GW2

    OP_R1 & OP_R2 --- OP_NET
    CLD_GW1 & CLD_GW2 --- CLD_NET

    style OP_NET fill:#fbbc04
    style CLD_NET fill:#4285f4,color:#fff
```

## 6. Real-world engineering examples

**The overlapping CIDR acquisition:** A food delivery company acquired a competitor. The acquiring company had 10.0.0.0/8 on-premises and 10.0.0.0/16 on AWS. The acquired company used 10.0.0.0/8 on-premises and 10.0.0.0/16 on GCP. When the network teams connected the two environments with VPNs, every packet was ambiguous — the router could not tell which `10.0.0.1` was which. The resolution took 6 weeks: re-addressing the acquired company's AWS VPC (600+ instances, 15 Terraform modules), updating 40+ security group rules, and changing DNS records for every private endpoint. The lesson: IP address planning must precede any acquisition integration.

**The MTU black hole:** A logistics company built a cross-cloud IPsec tunnel between AWS and GCP. The VPN worked for small requests (< 1200 bytes). Large file uploads and database connection establishment worked but were 3–5× slower than expected. The diagnosis: TCP sessions negotiated MSS 1460, but the IPsec tunnel's effective MTU was 1422 bytes. Packets larger than 1422 bytes were silently dropped; TCP retransmit was handling recovery. The fix: `tcp adjust-mss 1360` on both tunnel endpoints. Performance returned to expected levels.

**The BGP route leak:** An on-premises network accidentally advertised its full default route (0.0.0.0/0) over a BGP session to a cloud VPN. The cloud router, which had its own default route pointing to the internet, now had two default routes: one via the internet gateway and one via the on-premises BGP peer. BGP chose the on-premises peer (lower MED). All cloud-to-internet traffic routed through the on-premises network — saturating the on-premises internet link. The fix: a BGP route filter (prefix-list) on the on-premises router to never advertise 0.0.0.0/0 over the VPN session.

## 7. Technical demonstration

```bash
# This lab uses containerlab with FRRouting images
# Prerequisites: containerlab installed (https://containerlab.dev/)

# --- Lab topology file ---
cat > labs/LAB06_hybrid_vpn/topology.yml << 'EOF'
name: brewbase-hybrid

topology:
  nodes:
    # On-premises router (AS 65001)
    onprem-router:
      kind: linux
      image: frrouting/frr:9.1.0
      binds:
        - labs/LAB06_hybrid_vpn/configs/onprem-frr.conf:/etc/frr/frr.conf

    # Cloud router (AS 64512)
    cloud-router:
      kind: linux
      image: frrouting/frr:9.1.0
      binds:
        - labs/LAB06_hybrid_vpn/configs/cloud-frr.conf:/etc/frr/frr.conf

    # On-premises workload
    onprem-host:
      kind: linux
      image: alpine:3.19
      cmd: ["sh", "-c", "ip addr add 10.10.1.10/24 dev eth0; ip route add default via 10.10.1.1; sleep infinity"]

    # Cloud workload
    cloud-host:
      kind: linux
      image: alpine:3.19
      cmd: ["sh", "-c", "ip addr add 10.20.1.10/24 dev eth0; ip route add default via 10.20.1.1; sleep infinity"]

  links:
    - endpoints: ["onprem-router:eth1", "cloud-router:eth1"]
    - endpoints: ["onprem-router:eth2", "onprem-host:eth0"]
    - endpoints: ["cloud-router:eth2", "cloud-host:eth0"]
EOF

# FRRouting config for on-premises router
cat > labs/LAB06_hybrid_vpn/configs/onprem-frr.conf << 'EOF'
frr version 9.1
frr defaults traditional
hostname onprem-router

interface eth1
 ip address 192.168.100.1/30
!
interface eth2
 ip address 10.10.1.1/24
!
router bgp 65001
 neighbor 192.168.100.2 remote-as 64512
 neighbor 192.168.100.2 description cloud-router
 !
 address-family ipv4 unicast
  network 10.10.0.0/16
  neighbor 192.168.100.2 activate
  neighbor 192.168.100.2 prefix-list ALLOW-LOCAL out
  neighbor 192.168.100.2 prefix-list ALLOW-CLOUD in
 exit-address-family
!
ip prefix-list ALLOW-LOCAL seq 10 permit 10.10.0.0/16
ip prefix-list ALLOW-CLOUD seq 10 permit 10.20.0.0/16
!
ip route 10.10.0.0/16 null0
EOF

# Start the lab
sudo containerlab deploy -t labs/LAB06_hybrid_vpn/topology.yml

# --- Verify BGP session ---
docker exec clab-brewbase-hybrid-onprem-router vtysh -c "show bgp summary"
docker exec clab-brewbase-hybrid-cloud-router vtysh -c "show bgp summary"

# --- Verify routes ---
docker exec clab-brewbase-hybrid-onprem-router vtysh -c "show ip route"
# Should show: 10.20.0.0/16 via BGP from cloud-router

# --- Test connectivity ---
docker exec clab-brewbase-hybrid-onprem-host ping -c 3 10.20.1.10

# --- Verify MTU ---
docker exec clab-brewbase-hybrid-onprem-host \
  ping -c 3 -M do -s 1400 10.20.1.10

# --- Simulate tunnel failure (bring down the inter-router link) ---
docker exec clab-brewbase-hybrid-onprem-router ip link set eth1 down
sleep 5
docker exec clab-brewbase-hybrid-onprem-router vtysh -c "show bgp summary"
# Should show: BGP session down; routes withdrawn

# Restore
docker exec clab-brewbase-hybrid-onprem-router ip link set eth1 up

# --- Cleanup ---
# sudo containerlab destroy -t labs/LAB06_hybrid_vpn/topology.yml --cleanup
```

## 8. Hands-on lab

See [labs/LAB06_hybrid_vpn/README.md](../labs/LAB06_hybrid_vpn/README.md).

**Goal:** Deploy the two-site containerlab topology; configure BGP with prefix filters; verify routes are learned in both directions; add a second router pair for HA (two parallel BGP sessions); simulate the failure of one tunnel and measure failover time; test MTU across the simulated tunnel.

**Success criteria:**
- `show bgp summary` on both routers shows Established state
- Ping from onprem-host to cloud-host succeeds
- With one link down, BGP reconverges via the second tunnel (measured with `time ping`)
- Route filter blocks 0.0.0.0/0 from being advertised (test with a manual announcement)

## 9. Common mistakes and troubleshooting

| Mistake | Symptom | Fix |
|---|---|---|
| Overlapping address space | Routes are ambiguous; traffic goes to wrong destination | Re-address before connecting; never use 10.0.0.0/8 as a single environment |
| Missing BGP prefix filter | 0.0.0.0/0 leaked into cloud, saturating on-premises internet | Always apply inbound and outbound prefix-lists on BGP sessions |
| MTU not set | Large payloads slow; TCP connections established but file transfers stall | Set `tcp adjust-mss 1360` on tunnel-facing interfaces |
| Single tunnel (no HA) | Tunnel restart causes minutes of downtime | Always provision two tunnels with two BGP sessions |
| BGP session not brought up | `show bgp summary` shows Idle | Check firewall rules for TCP port 179 between BGP peers |

## 10. Best practices

1. **Plan address space before connecting any network** — fixing overlapping CIDRs after workloads are deployed is 10× harder than planning upfront.
2. **Always use BGP, not static routes, for site-to-site connectivity** — BGP handles route withdrawal on failure automatically; static routes do not.
3. **Apply prefix-list filters on every BGP session** — both inbound (don't accept default routes from peers) and outbound (only advertise intended prefixes).
4. **Provision two tunnels and two BGP sessions for HA** — a single tunnel has a single-event failure rate of approximately once per year for most cloud providers.
5. **Test MTU with large pings before declaring the tunnel healthy** — a tunnel that passes 64-byte pings but drops 1400-byte packets has an MTU black hole.

## 11. Knowledge check

1. Overlapping address space between two networks causes:
   a) BGP sessions to drop immediately
   b) Routing ambiguity — routers cannot determine which network a packet belongs to
   c) IPsec tunnels to fail during Phase 1 negotiation
   d) Higher latency due to packet duplication

2. BGP route filters (prefix-lists) are used to:
   a) Encrypt the BGP session between peers
   b) Control which routes are advertised to or accepted from BGP peers, preventing route leaks
   c) Increase BGP session speed
   d) Set the MTU on the BGP session

3. MTU black holes in IPsec tunnels occur because:
   a) IPsec encryption doubles the packet size
   b) IPsec encapsulation reduces the effective payload MTU; TCP segments sized for 1500-byte Ethernet may exceed the tunnel MTU
   c) IPsec uses a smaller MTU than GRE
   d) BGP advertises the wrong MTU value to peers

4. An HA VPN design requires:
   a) One tunnel from on-premises to the cloud VPN gateway
   b) Two tunnels with two independent BGP sessions; both tunnels active simultaneously
   c) A dedicated interconnect as the backup path
   d) Static routing as a fallback when BGP goes down

**Answers:** 1-b, 2-b, 3-b, 4-b

## 12. Practical assignment

1. Extend the containerlab topology with a third site (a "second cloud" at 10.30.0.0/16). Configure BGP between all three sites and verify that each site can reach the other two. Add prefix filters so each site only advertises its own /16.
2. Simulate a BGP route leak: on the on-premises router, temporarily announce 0.0.0.0/0 over the BGP session. Observe what happens on the cloud router. Then fix it with a prefix filter and verify the leak is closed.
3. Research the current pricing for one hour of an AWS Site-to-Site VPN connection, an AWS Direct Connect 1 Gbps hosted connection, and AWS cross-cloud interconnect to Google Cloud (if available in your chosen region). Calculate the monthly cost for each option for a 1 Gbps sustained link.

## 13. Lesson summary

Hybrid and cross-cloud connectivity requires non-overlapping address space (plan /16 per environment within a non-conflicting superblock), IPsec tunnels for encryption, and BGP for dynamic route exchange. Always apply inbound and outbound BGP prefix filters to prevent route leaks. HA design requires two tunnels and two BGP sessions. MTU black holes are caused by IPsec encapsulation overhead; fix with `tcp adjust-mss 1360`. Dedicated interconnects provide lower latency and guaranteed bandwidth at higher cost; VPN is sufficient for lower-volume or development hybrid connectivity. Transit gateway topologies (hub and spoke) replace unmanageable full-mesh VPN configurations as the estate grows.

## 14. Further learning

- [containerlab documentation](https://containerlab.dev/manual/topo-def-file/) — topology files and FRRouting nodes
- [FRRouting documentation](https://docs.frrouting.org/) — BGP, OSPF, and IPsec configuration
- [AWS Site-to-Site VPN](https://docs.aws.amazon.com/vpn/latest/s2svpn/VPC_VPN.html) — HA VPN and BGP configuration
- [GCP Cloud VPN HA overview](https://cloud.google.com/network-connectivity/docs/vpn/concepts/ha-vpn-overview) — HA VPN architecture
- [Azure VPN Gateway](https://learn.microsoft.com/en-us/azure/vpn-gateway/vpn-gateway-about-vpngateways) — BGP and HA configuration
- [RFC 4271: BGP-4](https://tools.ietf.org/html/rfc4271) — the BGP specification
