---
id: C04-L25
title: "Connecting networks - peering, hub-and-spoke, private endpoints and hybrid links"
course: C04
module: C04-M8
type: mixed
level: intermediate
duration: 150
lab_id: C04-LAB25
status: draft
last_reviewed: 2026-11-18
validated_on: null
---

# Connecting networks: peering, hub-and-spoke, private endpoints and hybrid links

## 1. Lesson introduction

Brewbase started in one VPC. It is now three VPCs: one for orders, one for inventory and one for shared services. The engineering team also needs developers in the head office to reach internal APIs without going through the public internet. The orders-api needs to call the inventory-api by name. The inventory-api connects to a managed database service that should not be reachable from the internet.

This is the problem of **connecting networks**, and it has multiple solutions: VPC peering, transit gateways, hub-and-spoke routing, private endpoints and site-to-site VPNs. Each solution has trade-offs in routing complexity, cost, security and scalability. Getting the design wrong means rebuilding, because overlapping address ranges cannot be fixed live.

This lesson covers each connection type, when to use it, and the DNS changes that must accompany each one. The lab places a troubleshooting scenario at the centre: Spoke A cannot reach Spoke B, and you will diagnose why.

## 2. Prerequisites

- **C04-L24 How a cloud network is built from the pieces you know:** VPC, subnet, route table, security group, NAT.
- **C04-L12 DNS from resolver to authoritative server:** split-horizon DNS, conditional forwarding.
- **C04-L17 VPNs and encrypted overlays:** IPsec, IKEv2, site-to-site VPN concepts.
- **C04-L07 Routing and the path a packet takes:** longest-prefix match, route tables.
- **C04-L05 Designing an address plan with VLSM:** non-overlapping address planning.

## 3. Learning objectives

After this lesson you will be able to:

1. **Explain** VPC peering: what it is, its non-transitive property, and when it is insufficient.
2. **Describe** hub-and-spoke architecture: how traffic between spokes transits the hub and how route tables enforce the topology.
3. **Configure** private endpoints to expose a managed service inside a VPC without public internet exposure.
4. **Compare** site-to-site VPN and dedicated interconnect for hybrid cloud connectivity.
5. **Set up** conditional DNS forwarding so private names resolve across VPC boundaries and hybrid connections.
6. **Diagnose** a broken spoke-to-spoke routing path using flow logs and route table inspection.

## 4. Conceptual explanation

### 4.1 VPC peering — direct, non-transitive

**VPC peering** is a direct, private connection between two VPCs. Traffic between the two VPCs stays on the provider's backbone and never traverses the public internet.

After peering is established, you add route table entries: in VPC A, `10.1.0.0/16 via peering-connection-id`; in VPC B, `10.0.0.0/16 via peering-connection-id`.

**The non-transitive rule:** VPC peering is not transitive. If VPC-A peers with VPC-B, and VPC-B peers with VPC-C, VPC-A cannot reach VPC-C through VPC-B. You must peer VPC-A and VPC-C directly, or use a transit routing solution.

This is exactly the same as routing in general: a router does not forward traffic from one of its interfaces to another unless it has an explicit route. VPC-B does not automatically route VPC-A traffic to VPC-C.

**When peering is sufficient:** two VPCs, low complexity, one team managing both. If you have three or more VPCs that all need to talk to each other, peering becomes an N×(N-1)/2 problem.

**Prerequisites:** non-overlapping CIDR blocks. This is why address planning is covered before this lesson.

### 4.2 Hub-and-spoke

As the number of VPCs grows, **hub-and-spoke** topology reduces complexity. One central "hub" VPC peers with each spoke VPC. Spokes do not peer with each other — all inter-spoke traffic goes through the hub.

**Routing enforcement:** the hub's route table has an entry for each spoke's CIDR. The hub's security controls (NACLs, firewall appliances) inspect and permit or deny inter-spoke traffic. This gives a central point of control.

**Trade-off:** the hub is a single point of failure and a bottleneck. All inter-spoke traffic traverses the hub's bandwidth and processing. This is acceptable for most workloads; for very high-bandwidth east-west traffic, a transit gateway is better.

**Cloud transit gateways** (AWS Transit Gateway, Azure Virtual WAN hub) are managed hub-and-spoke services that handle the routing automatically. Under the hood they implement the same routing: each spoke's CIDR is in the transit gateway's route table. The advantage over a DIY hub VPC is that the managed service handles the route propagation and scales to hundreds of VPCs.

### 4.3 Private endpoints

A **private endpoint** (AWS: Interface VPC Endpoint; Azure: Private Endpoint) makes a managed cloud service (S3, RDS, Azure Storage, etc.) accessible from inside the VPC via a private IP address in one of the VPC's subnets.

Without a private endpoint, the VPC's instances must reach the managed service through the internet gateway — the traffic traverses the public internet, may incur data transfer costs, and the service has a public IP. With a private endpoint, the traffic stays entirely within the cloud provider's backbone.

**DNS is essential:** when you create a private endpoint for a service (e.g., S3), the cloud provider creates a private DNS entry in the VPC's private DNS zone so that `s3.amazonaws.com` resolves to the endpoint's private IP from inside the VPC. The same DNS name resolves to the public IP from outside the VPC — split-horizon DNS at scale.

### 4.4 Site-to-site VPN

A **site-to-site VPN** connects an on-premises office to a cloud VPC over the internet, encrypted with IPsec/IKEv2 (the same protocol covered in C04-L17).

Configuration involves:
- The cloud provider's VPN gateway endpoint (a public IP).
- The on-premises VPN device configured to peer with that endpoint.
- Routes on both sides: the cloud route table sends `192.168.0.0/16` (office range) via the VPN gateway; the on-premises router sends `10.0.0.0/16` (VPC range) via the VPN tunnel.

Limitations: depends on the public internet for the tunnel; latency and jitter vary; maximum bandwidth limited by the internet link.

### 4.5 Dedicated interconnect

**Dedicated interconnect** (AWS Direct Connect, Azure ExpressRoute, GCP Cloud Interconnect) is a private physical circuit between the on-premises network and the cloud provider, bypassing the public internet entirely.

Advantages: predictable latency, higher bandwidth, no internet dependency, lower data transfer costs at scale. Disadvantages: weeks to provision, monthly cost of the circuit.

Use VPN for smaller workloads, development and disaster-recovery failover. Use dedicated interconnect for latency-sensitive applications, compliance requirements and high bandwidth.

### 4.6 Hybrid DNS — conditional forwarding

When an on-premises developer or service needs to resolve `orders-api.brewbase.internal` (a name that only exists in the cloud VPC's private DNS zone), the on-premises resolver does not have authority for that zone.

**Conditional forwarding** solves this:
- The on-premises resolver is configured: "for queries ending in `.brewbase.internal`, forward to the cloud DNS resolver IP."
- The cloud VPC's private DNS resolver (e.g., `10.0.0.2`) answers from the private DNS zone.

The same applies in reverse if cloud services need to resolve on-premises names.

**DNS resolver placement:** the cloud DNS resolver must be in a subnet that the on-premises router can reach. In a hub-and-spoke model, the resolver lives in the hub VPC's shared-services subnet, and all spokes forward their `.brewbase.internal` queries to it.

### 4.7 Key terms

| Term | Meaning |
|------|---------|
| **VPC peering** | Direct private connection between two VPCs; non-transitive |
| **Non-transitive** | A peering does not extend beyond the two peered VPCs |
| **Hub-and-spoke** | One central VPC peers with all others; spokes connect only to hub |
| **Transit gateway** | Managed hub-and-spoke service; scales to hundreds of VPCs |
| **Private endpoint** | A cloud service accessible via private IP inside the VPC |
| **Site-to-site VPN** | IPsec/IKEv2 tunnel between on-premises and cloud; uses internet |
| **Dedicated interconnect** | Private physical circuit from on-premises to cloud |
| **Conditional forwarding** | Resolver rule: "for zone X, forward queries to IP Y" |

## 5. Architecture and working principles

```mermaid
%% C04-D27 Hub-and-spoke with hybrid VPN and DNS forwarding
flowchart TB
    subgraph ON_PREM["On-premises office\n192.168.0.0/16"]
        OFW([VPN gateway\n192.168.1.1])
        DNS_OP([DNS resolver\n192.168.1.53\nforwards *.brewbase.internal → 10.0.0.2])
        DEVBOX([Developer workstation\n192.168.1.100])
    end

    subgraph HUB["Hub VPC\n10.0.0.0/16"]
        VGW([VPN endpoint\n10.0.0.1])
        DNS_HUB([Private DNS resolver\n10.0.0.2\n*.brewbase.internal])
        TGW([Transit route table\nenforces spoke isolation])
        SH([Shared services\n10.0.1.0/24])
    end

    subgraph SPOKE_A["Spoke A VPC\n10.1.0.0/16\n(orders workload)"]
        APP_A([orders-api\n10.1.0.10])
        DB_A([orders-db\n10.1.1.10])
    end

    subgraph SPOKE_B["Spoke B VPC\n10.2.0.0/16\n(inventory workload)"]
        APP_B([inventory-api\n10.2.0.10])
        DB_B([inventory-db\n10.2.1.10])
    end

    OFW <-->|"IPsec/IKEv2 tunnel\nencrypted"| VGW
    DNS_OP -.->|"conditional forward"| DNS_HUB
    DEVBOX -.->|"query *.brewbase.internal"| DNS_OP

    HUB <-->|"VPC peering\nnon-transitive"| SPOKE_A
    HUB <-->|"VPC peering\nnon-transitive"| SPOKE_B
    SPOKE_A -. "X no direct peering" .-> SPOKE_B
    TGW -->|"route: 10.1.0.0/16 via spoke-a peering"| SPOKE_A
    TGW -->|"route: 10.2.0.0/16 via spoke-b peering"| SPOKE_B

    APP_A -.->|"resolve inventory-api.brewbase.internal"| DNS_HUB
    DNS_HUB -.->|"returns 10.2.0.10"| APP_A
    APP_A -->|"traffic: hub → spoke-b route"| TGW
    TGW --> APP_B
```

*Figure C04-D27: Hub-and-spoke with hybrid VPN and DNS forwarding. The hub VPC connects to Spoke A and Spoke B via VPC peering. Spokes do not peer directly — traffic between them transits the hub. The on-premises office connects via site-to-site VPN. The on-premises DNS resolver conditionally forwards `.brewbase.internal` queries to the hub's private resolver. Orders-api (Spoke A) discovers inventory-api (Spoke B) via DNS and routes traffic via the hub.*

**Flow: orders-api calls inventory-api**
1. `orders-api` (10.1.0.10) resolves `inventory-api.brewbase.internal`. Its DNS query goes to the hub resolver (10.0.0.2) via the Spoke A → Hub peering.
2. The hub resolver returns `10.2.0.10` from the private zone.
3. `orders-api` sends a packet to `10.2.0.10`. Spoke A's route table has `10.2.0.0/16 via hub-peering`.
4. The hub receives the packet. Its route table has `10.2.0.0/16 via spoke-b-peering`. The packet is forwarded to Spoke B.
5. `inventory-api` (10.2.0.10) receives and responds. The return path is symmetric.

## 6. Real-world engineering examples

**Scenario 1 — Brewbase hub-and-spoke:**
Brewbase runs three VPCs: `hub` (10.0.0.0/16), `orders` (10.1.0.0/16), `inventory` (10.2.0.0/16). The hub contains the shared Postgres replica, the DNS resolver, and the VPN endpoint. Orders and inventory both peer with the hub. Orders calls inventory via DNS; the DNS resolver in the hub returns the inventory-api's private IP; routing transits the hub.

**Scenario 2 — Private endpoint for S3:**
The inventory-api stores product images in an S3 bucket. Without a private endpoint, every `s3.amazonaws.com` call leaves the VPC via the internet gateway and returns. After adding an Interface VPC Endpoint for S3, the call resolves to `10.2.0.254` (the endpoint's ENI) and never leaves the cloud backbone. The security group on the endpoint allows port 443 only from the inventory-api security group.

**Scenario 3 — Developer at the office connecting to staging:**
A developer's workstation (192.168.1.100) needs to reach `orders-api-staging.brewbase.internal`. The on-premises resolver has a forwarding rule: `brewbase.internal → 10.0.0.2`. The hub's private DNS resolver returns the staging API's private IP. The developer's packet routes via the site-to-site VPN tunnel (192.168.0.0/16 ↔ 10.0.0.0/8). The hub's route table has the staging VPC's CIDR via its peering, forwarding the traffic to the right spoke.

## 7. Technical demonstration

### 7.1 Inspect a hub route table (AWS CLI example)

```bash
# List route tables for the hub VPC
aws ec2 describe-route-tables \
  --filters "Name=vpc-id,Values=vpc-hub-id" \
  --query 'RouteTables[*].Routes' \
  --output table
```

A correctly configured hub route table shows:
```
Destination      Target
10.0.0.0/16      local
10.1.0.0/16      pcx-spoke-a-id    ← route to Spoke A via peering
10.2.0.0/16      pcx-spoke-b-id    ← route to Spoke B via peering
192.168.0.0/16   vgw-vpn-id        ← route to on-premises via VPN
0.0.0.0/0        igw-id            ← internet via IGW (for shared services)
```

### 7.2 Check conditional DNS forwarding (AWS Route 53 Resolver)

```bash
# List forwarding rules
aws route53resolver list-resolver-rules \
  --query 'ResolverRules[*].{Domain:DomainName,Target:TargetIps}'
```

Expected output includes a rule forwarding `brewbase.internal.` to the hub's resolver IP.

### 7.3 Test cross-spoke resolution from a Spoke A instance

```bash
# From the orders-api EC2 instance:
dig inventory-api.brewbase.internal

# Expected: an A record for 10.2.0.10
# If it fails: check the VPC resolver rule association in Spoke A
```

### 7.4 Test cross-spoke connectivity

```bash
# From orders-api (Spoke A):
curl -I http://10.2.0.10:3000/health

# If it fails, check each layer:
# 1. DNS: did 'dig' above return the right IP?
# 2. Route table: does Spoke A's route table have 10.2.0.0/16 via hub peering?
# 3. Hub route table: does hub have 10.2.0.0/16 via spoke-b peering?
# 4. Security group: does inventory-api's SG allow port 3000 from orders-api's SG?
# 5. Flow logs: does spoke-b show ACCEPT or REJECT for the connection?
```

## 8. Hands-on lab

**Lab C04-LAB25 — Spoke A cannot reach Spoke B**

See `labs/LAB25_Spoke_A_Cannot_Reach_Spoke_B/README.md` for the full lab guide.

**Summary of tasks:**
1. The lab starts with a broken configuration: Spoke A cannot reach Spoke B. Using flow logs, route table inspection and DNS checks, identify what is broken.
2. Apply the correct fixes to route tables and DNS forwarding rules.
3. Verify that cross-spoke connectivity and DNS resolution work after the fix.

## 9. Common mistakes and troubleshooting

| Symptom | Cause | Fix |
|---------|-------|-----|
| Spoke A cannot ping Spoke B | Hub route table missing route to Spoke B, or Spoke A route table missing route to hub for Spoke B's CIDR | Check both route tables: Spoke A must route B's CIDR via hub peering; hub must route B's CIDR via spoke-b peering |
| DNS returns public IP for internal service | The VPC resolver rule is not associated with the spoke VPC | Associate the forwarding rule with the spoke's VPC in Route 53 Resolver |
| VPN tunnel is up but on-premises cannot reach private IPs | On-premises VPN device is missing a route for the VPC CIDR | Add `ip route 10.0.0.0/8 via vpn-tunnel-interface` on the on-premises router |
| Private endpoint for S3 fails with timeout | Security group on the endpoint does not allow port 443 from the instance | Add inbound rule: port 443 from instance security group |
| Spoke A connects to Spoke B but Spoke B cannot respond | Return traffic route is missing: Spoke B does not have a route to Spoke A's CIDR via hub | Add route `10.1.0.0/16 via hub-peering` in Spoke B's route table |

## 10. Best practices

1. **Plan all VPC CIDRs before creating peerings.** Non-overlapping ranges are a prerequisite for every connection type. Create a CIDR registry document.
2. **Use hub-and-spoke or a transit gateway for more than two VPCs.** Full-mesh peering becomes unmanageable.
3. **Place shared DNS resolvers in the hub.** One resolver per environment, reachable by all spokes and hybrid connections.
4. **Use private endpoints for managed services.** Avoid exposing production data stores to the public internet.
5. **Test VPN failover before relying on it.** Site-to-site VPN tunnels can go down during provider maintenance.
6. **Automate route table updates.** Manual route table changes are a source of errors; use Infrastructure as Code.
7. **Enable flow logs on all VPCs.** Troubleshooting cross-VPC connectivity is much faster with flow logs showing ACCEPT/REJECT decisions.
8. **Document peering relationships.** Peering connections are not visible in the VPC topology view; maintain a diagram or IaC state file.

## 11. Knowledge check

1. VPC-A peers with VPC-B, and VPC-B peers with VPC-C. Can VPC-A reach VPC-C through VPC-B?
   - a) Yes — VPC-B automatically routes traffic between its peers
   - b) Yes — if you add route table entries pointing to the other VPC
   - c) *No — VPC peering is non-transitive; you need a direct peering between VPC-A and VPC-C, or a transit gateway*
   - d) Yes — as long as the security groups allow it

2. In a hub-and-spoke model, Spoke A needs to send traffic to Spoke B. What path does it take?
   - a) Directly via a peering between Spoke A and Spoke B
   - b) Via the internet gateway in the hub
   - c) *Spoke A → Hub → Spoke B; Spoke A's route table sends Spoke B's CIDR via the Hub peering, and the Hub's route table sends it via the Spoke B peering*
   - d) Spoke A resolves Spoke B's public IP and connects via the internet

3. What is the purpose of a private endpoint?
   - a) To allow private individuals access to a public cloud service
   - b) To create a VPN tunnel to an on-premises endpoint
   - c) *To expose a managed cloud service (like S3 or RDS) via a private IP inside the VPC, so traffic does not traverse the public internet*
   - d) To create a private subnet within the VPC

4. What must you configure on the on-premises DNS resolver to allow office developers to resolve `.brewbase.internal` names?
   - a) Add a `.brewbase.internal` zone to the on-premises resolver with all records
   - b) Nothing — the on-premises resolver will forward unknown queries to the internet and find the records
   - c) *Conditional forwarding: a rule that sends queries ending in `.brewbase.internal` to the cloud private DNS resolver's IP*
   - d) Replace the on-premises resolver with the cloud resolver

5. What is the main advantage of a dedicated interconnect over a site-to-site VPN?
   - a) Dedicated interconnects are free
   - b) Dedicated interconnects use stronger encryption
   - c) *Dedicated interconnects bypass the public internet, providing predictable latency, higher bandwidth and better performance for latency-sensitive workloads*
   - d) Dedicated interconnects support more VPCs than site-to-site VPN

6. Brewbase has four VPCs. How many peering connections are needed for full mesh (every VPC directly connected to every other)?
   - a) 4
   - b) 5
   - c) *6 — N×(N-1)/2 = 4×3/2 = 6*
   - d) 8

7. Orders-api (Spoke A) cannot reach inventory-api (Spoke B) in a hub-and-spoke setup. The DNS resolution is working correctly. What is the most likely network cause?
   - a) The hub VPC's internet gateway is misconfigured
   - b) The orders-api's security group is too restrictive
   - c) *A route table entry is missing: either Spoke A is not routing Spoke B's CIDR via the hub peering, or the hub is not routing Spoke B's CIDR via the Spoke B peering*
   - d) The VPN tunnel is down

8. You need to access an S3 bucket from a private subnet instance without routing traffic through the internet. What do you create?
   - a) A NAT gateway pointing to S3
   - b) A site-to-site VPN to S3
   - c) A VPC peering connection to the S3 VPC
   - d) *A VPC endpoint (Interface Endpoint or Gateway Endpoint) for S3 in the VPC*

## 12. Practical assignment

**Task:** Design the routing and DNS configuration for the Brewbase multi-VPC environment.

Brewbase has three VPCs:
- Hub: `10.0.0.0/16` (shared services, DNS resolver, VPN endpoint)
- Orders: `10.1.0.0/16`
- Inventory: `10.2.0.0/16`

On-premises office: `192.168.0.0/16`

Write out:
1. All peering connections needed.
2. The route table entries for the hub VPC, the orders VPC and the inventory VPC.
3. The on-premises VPN device's route additions.
4. The DNS conditional forwarding rule for `.brewbase.internal`.
5. A flow trace: an orders-api instance resolves `inventory-api.brewbase.internal` and makes an HTTP request. Describe each hop (source IP, destination IP, interface, decision point).

**Acceptance criteria:**
- Peerings listed correctly (hub-orders, hub-inventory; no spoke-to-spoke peering).
- Route tables are complete and non-overlapping.
- DNS forwarding rule specifies the correct zone and resolver IP.
- Flow trace is complete from DNS query to response.

## 13. Lesson summary

Connecting multiple cloud networks and hybrid environments requires careful address planning and explicit routing at every boundary.

VPC peering is simple but non-transitive: two VPCs, one connection. For more than two VPCs, hub-and-spoke (or a managed transit gateway) provides central control and reduces the number of peering connections. Private endpoints keep managed service traffic off the public internet. Site-to-site VPN provides encrypted hybrid connectivity over the internet; dedicated interconnect provides private, predictable connectivity for demanding workloads.

DNS must be updated to match every network change: private zones for VPC resources, conditional forwarding for cross-VPC and hybrid name resolution. A missing DNS forwarding rule or a missing route table entry — not the connection itself — is the most common cause of broken cross-network connectivity.

## 14. Further learning

- **AWS Transit Gateway documentation:** `docs.aws.amazon.com/vpc/latest/tgw/`
- **AWS PrivateLink (VPC Endpoints):** `docs.aws.amazon.com/vpc/latest/privatelink/`
- **Azure Virtual WAN:** `docs.microsoft.com/azure/virtual-wan/`
- **RFC 4364 — BGP/MPLS IP VPNs:** the IETF standard that cloud hub-and-spoke implementations are modelled on.
- **C04-L17 VPNs and encrypted overlays** for site-to-site VPN protocol details.
- **C16-C19 Cloud networking courses** for provider-specific implementation.
