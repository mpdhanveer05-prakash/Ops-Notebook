---
id: C20-L09
title: "Troubleshooting: hybrid connectivity failures"
course: C20
module: C20-M3
lesson_number: 9
status: draft
validated_on: null
level: advanced
type: troubleshooting
estimated_minutes: 120
---

## 1. Lesson introduction

Hybrid connectivity failures are hard to diagnose because the fault can live at any of four layers: the IP routing table, the BGP session, the IPsec tunnel, or the DNS resolver. A symptom like "inventory-api times out from the cloud site" could be any of them. This lesson walks through a containerlab environment broken in four ways — a BGP route filter, an overlapping subnet from a new site, an MTU black hole, and a DNS forwarding loop — and teaches a layered diagnostic method that finds each fault in under 10 minutes per issue.

## 2. Prerequisites

- C20-L07: Hybrid DNS and service discovery (the DNS fault)
- C20-L06: Connectivity design with VPN, BGP and interconnects (the networking faults)

## 3. Learning objectives

By the end of this lesson you will be able to:

1. Diagnose tunnels that are up but pass no traffic, using routing tables, BGP state and packet captures
2. Identify overlapping address space, asymmetric routing, MTU black holes and DNS forwarding loops
3. Fix each fault and produce a hybrid network troubleshooting checklist

## 4. Conceptual explanation

### The layered diagnostic method

Always diagnose from the bottom up: tunnel → routing → DNS → application.

```
Layer 4: Application  → "inventory-api times out" (symptom)
Layer 3: DNS          → "does the name resolve to the right IP?"
Layer 2: Routing      → "is there a route to that IP from both sides?"
Layer 1: Tunnel       → "is the IPsec tunnel up and passing traffic?"
```

If Layer 1 is broken, Layers 2–4 will also fail. Fix the lowest broken layer first.

### Fault 1: BGP route filter blocking advertisements

Symptom: Tunnel is `ESTABLISHED`. BGP session shows `UP`. But the cloud site has no route to the on-premises subnet.

Diagnosis:
```bash
# On cloud router (FRRouting):
vtysh -c "show bgp ipv4 unicast"
# Outgoing routes may be filtered

vtysh -c "show bgp neighbor 10.10.0.1 advertised-routes"
# If empty: a route-map or prefix-list is blocking advertisement

vtysh -c "show route-map"
vtysh -c "show ip prefix-list"
```

Fix: Review the outbound route-map on the BGP neighbour configuration. Remove or correct the prefix-list entry that is blocking the on-premises range.

### Fault 2: Overlapping address space from an acquired site

Symptom: After a new site is connected (e.g., 10.10.5.0/24 from an acquired company), traffic to that subnet goes to the wrong destination. Or a new site's subnet overlaps with an existing cloud subnet (both use 10.20.1.0/24).

Diagnosis:
```bash
# Check all site CIDRs in the routing tables
ip route show | grep 10.20.1
# Two routes to the same prefix — most specific wins, but if equally specific,
# ECMP may spread traffic between the wrong destinations

# Check BGP RIB for duplicate prefixes
vtysh -c "show bgp ipv4 unicast" | grep "10.20.1.0"
```

Fix: Renumber one of the overlapping sites. This requires coordination with the acquired company's network team. Interim: use more specific routes to force the correct path until renumbering is complete.

### Fault 3: MTU black hole

Symptom: Small packets (pings, DNS) work. Large payloads (HTTP responses, file transfers, TLS handshakes) hang or fail silently.

Diagnosis:
```bash
# Test with varying packet sizes (PMTUD bypass)
ping -M do -s 1472 10.10.1.20  # 1472 + 28 header = 1500
ping -M do -s 1400 10.10.1.20  # This may work while 1472 does not
# If 1400 works and 1472 does not: MTU problem in the tunnel

# Check interface MTU
ip link show dev eth0
ip link show dev vti0  # IPsec tunnel interface

# Confirm MSS clamping is configured
iptables -t mangle -L FORWARD -n -v | grep TCPMSS
```

Fix: Set MSS clamping on the tunnel interface:
```bash
# FRRouting / Linux:
iptables -t mangle -A FORWARD -p tcp --tcp-flags SYN,RST SYN \
  -o vti0 -j TCPMSS --set-mss 1360

# Or in the router config:
ip tcp adjust-mss 1360
```

### Fault 4: DNS forwarding loop

Symptom: DNS queries for on-premises names from the cloud take 30 seconds and return SERVFAIL. On-premises names are not resolving from cloud VMs, even though the route to the on-premises DNS server exists.

Diagnosis:
```bash
# Test resolution directly
dig @10.20.0.53 inventory-api.onprem.brewbase.internal +time=5

# Check if the resolver is forwarding back to itself
dig @10.10.0.53 inventory-api.onprem.brewbase.internal +time=5 +norecurse
# SERVFAIL with long delay = loop

# Check resolver logs
docker logs clab-brewbase-cloud-dns 2>&1 | grep -i "loop\|forward\|SERVFAIL"
```

Fix: Use specific zone forwarding (not catch-all). The cloud resolver's forwarder for `onprem.brewbase.internal` must point to `10.10.0.53`, not to itself or to a DNS server that will forward it back.

### Asymmetric routing and stateful firewalls

A less common but hard-to-diagnose fault: traffic from site A to site B goes through path X, but the return traffic from site B to site A goes through path Y. A stateful firewall on path X sees the outbound SYN but never sees the SYN-ACK — it drops the connection as invalid.

Diagnosis: Use `traceroute` from both sides and compare. A `tcpdump` on both endpoints will show asymmetric paths.

Fix: Either make the routing symmetric (adjust BGP metrics so both paths prefer the same path), or configure the firewall to be stateless for this traffic.

## 5. Architecture and working principles

```mermaid
flowchart TD
    SYMPTOM["Symptom:\ninventory-api times out\nfrom cloud site"]
    
    T1{Tunnel\nestablished?}
    T1_NO[Fault 1 or 3:\nCheck IPsec SAs,\ncheck BGP route filter]
    T1_YES[Tunnel OK]

    R1{Route to\n10.10.1.20\nfrom cloud?}
    R1_NO[Fault 2:\nCheck BGP RIB,\ncheck for CIDR overlap]
    R1_YES[Route OK]

    D1{Name\nresolves to\ncorrect IP?}
    D1_NO[Fault 4:\nCheck forwarding rules,\ncheck for loop]
    D1_YES[DNS OK]

    M1{Large packet\ntest: ping -M do\n-s 1400 passes?\n-s 1472 fails?}
    M1_YES[Fault 3:\nMTU black hole —\nset MSS clamp]
    M1_NO[All layers OK:\ncheck application logs]

    SYMPTOM --> T1
    T1 -- No --> T1_NO
    T1 -- Yes --> T1_YES
    T1_YES --> R1
    R1 -- No --> R1_NO
    R1 -- Yes --> R1_YES
    R1_YES --> D1
    D1 -- No --> D1_NO
    D1 -- Yes --> D1_YES
    D1_YES --> M1
    M1 -- Yes/Yes --> M1_YES
    M1 -- No/No --> M1_NO

    style SYMPTOM fill:#ea4335,color:#fff
    style T1_NO fill:#fbbc04,color:#000
    style R1_NO fill:#fbbc04,color:#000
    style D1_NO fill:#fbbc04,color:#000
    style M1_YES fill:#fbbc04,color:#000
    style M1_NO fill:#34a853,color:#fff
```

## 6. Real-world engineering examples

**The BGP filter that blocked everything:** A bank connected its AWS VPC to its on-premises data centre with Direct Connect and BGP. The network team applied a prefix-list filter on the BGP session to prevent accidental route leaks. The filter was correct — but the prefix-list was case-sensitive and the engineer had entered `10.10.0.0/16 le 24` when the actual route was a /16 exactly (not "less than or equal to 24"). Every on-premises subnet was filtered. The BGP session showed `UP`, tunnels were `ESTABLISHED`, but nothing on-premises was reachable from AWS. The fix took 3 minutes once the prefix-list was identified; the diagnosis took 2 hours because the team started at the application layer.

**The acquisition that broke networking:** A retail company acquired a competitor and connected the acquired company's data centre to its own network using a site-to-site VPN. Both companies used `10.10.0.0/8` internally. After connection, traffic to `10.10.5.20` (acquired company's inventory system) was silently routed to the retail company's own subnet `10.10.5.0/24`. No errors — just wrong answers. The fix required the acquired company to renumber their entire network over 6 months. Lesson: always audit CIDR ranges before connecting any new network.

**The TLS that wouldn't handshake:** A platform team built hybrid connectivity between Azure and on-premises. Pings worked. HTTP (port 80) worked. HTTPS (port 443) consistently timed out during the TLS handshake. The MTU on the Azure VPN gateway was 1350 bytes; the on-premises firewall was set to 1500 bytes and had ICMP blocked (preventing PMTUD). The TLS ClientHello at 1400 bytes was fragmented and the fragments were reassembled wrong by the firewall. Setting MSS clamping on the on-premises router at 1250 bytes resolved it.

## 7. Technical demonstration

```bash
# This lab starts from a broken containerlab environment
# Run the setup script first: it applies all four faults
bash labs/LAB09_hybrid_broken/setup_broken_state.sh

# --- FAULT 1: BGP route filter ---
# Symptom: no route to 10.10.1.0/24 from cloud
docker exec clab-brewbase-hybrid-cloud-router \
  vtysh -c "show bgp ipv4 unicast"
# If 10.10.1.0/24 is missing from the RIB, check outbound filters:
docker exec clab-brewbase-hybrid-onprem-router \
  vtysh -c "show bgp neighbor 10.20.0.1 advertised-routes"
# Fix: remove the prefix-list entry blocking the route
docker exec clab-brewbase-hybrid-onprem-router vtysh << 'CMD'
configure terminal
no ip prefix-list CLOUD-OUT seq 10 deny 10.10.1.0/24
router bgp 65001
 neighbor 10.20.0.1 route-map CLOUD-OUT out
end
clear ip bgp 10.20.0.1 soft out
CMD

# --- FAULT 2: Overlapping subnet ---
# Check routing table on cloud router
docker exec clab-brewbase-hybrid-cloud-router \
  ip route show | grep 10.10

# Fix: identify and remove the conflicting route
# (In this lab, a "new site" injected a /24 overlapping with on-premises)
docker exec clab-brewbase-hybrid-cloud-router vtysh << 'CMD'
configure terminal
no ip route 10.10.5.0/24 10.99.0.1
end
CMD

# --- FAULT 3: MTU black hole ---
# Test
docker exec clab-brewbase-hybrid-cloud-host \
  ping -M do -s 1472 10.10.1.20
# Should fail; now try 1200
docker exec clab-brewbase-hybrid-cloud-host \
  ping -M do -s 1200 10.10.1.20
# Should succeed; confirms MTU black hole

# Fix: add MSS clamping on the tunnel interface
docker exec clab-brewbase-hybrid-cloud-router \
  iptables -t mangle -A FORWARD -p tcp --tcp-flags SYN,RST SYN \
    -o vti1 -j TCPMSS --set-mss 1360

# --- FAULT 4: DNS forwarding loop ---
docker exec clab-brewbase-hybrid-cloud-host \
  dig @10.20.0.53 inventory-api.onprem.brewbase.internal +time=5
# Should show SERVFAIL with delay

# Check cloud DNS logs
docker logs clab-brewbase-hybrid-cloud-dns 2>&1 | tail -20

# Fix: correct the forwarding zone in the cloud CoreDNS Corefile
# Change .:53 { forward . 10.10.0.53 } → specific zone only
# Edit the Corefile, reload CoreDNS
docker exec clab-brewbase-hybrid-cloud-dns \
  kill -HUP 1  # reload CoreDNS config

# --- FINAL VALIDATION ---
echo "=== Validation ==="
docker exec clab-brewbase-hybrid-cloud-host \
  curl -s http://inventory-api.onprem.brewbase.internal:8080/health
echo "Should return: OK"
```

## 8. Hands-on lab

See [labs/LAB09_hybrid_broken/README.md](../labs/LAB09_hybrid_broken/README.md).

**Setup:** The lab starts from the working containerlab topology (L06 + L07) with four faults injected by a setup script. Starting from "inventory-api times out from the cloud site", diagnose all four faults using only the diagnostic tools above, fix each in order of impact, verify full connectivity, and write an incident note and checklist.

**Success criteria:**
- `curl http://inventory-api.onprem.brewbase.internal:8080/health` succeeds from cloud host
- `ping -M do -s 1472` succeeds across the tunnel (MTU fixed)
- DNS resolves all names from both sites
- Incident note names each fault, its root cause, its fix, and a prevention action
- Written hybrid network troubleshooting checklist with the four fault categories

## 9. Common mistakes and troubleshooting

| Mistake | Symptom | Fix |
|---|---|---|
| Starting at the application layer | Hours of debugging logs while the fault is a BGP filter | Always start at Layer 1: is the tunnel up? Do routes exist? |
| Fixing one fault and not re-running all tests | Partial recovery; second fault masked by first | After each fix, re-run the full test suite, not just the test you just fixed |
| Restarting services without diagnosing first | Service restarts; fault remains | Diagnose before you change anything; a restart without diagnosis loses the state needed to find the fault |

## 10. Best practices

1. **Keep a topology diagram current** — the most important diagnostic tool is knowing what the expected state looks like; without a diagram, you are diagnosing a system you don't understand.
2. **Always test with both small and large packets** — `ping` with default size does not detect MTU black holes; always test with `ping -M do -s 1472`.
3. **Separate DNS testing from connectivity testing** — `dig @resolver name` before `curl name`; a DNS fault and a routing fault can look identical at the application layer.
4. **Document every route filter** — undocumented prefix-lists and route-maps are the most common cause of "the tunnel is up but traffic doesn't pass" incidents.
5. **Audit CIDRs before connecting any new network** — CIDR overlap is catastrophic and takes months to fix; a 30-minute audit before connection prevents it entirely.

## 11. Knowledge check

1. A BGP session shows `Established` and IPsec tunnels are `UP`, but no traffic flows between sites. The first diagnostic step is:
   a) Restart the VPN gateways on both sides
   b) Check the BGP routing table for missing routes and inspect outbound route-map filters
   c) Check the DNS resolvers for forwarding loops
   d) Increase the MTU on both tunnel interfaces

2. Large HTTP responses fail across a VPN tunnel but pings succeed. This is most likely:
   a) A BGP route filter blocking large packets
   b) An MTU black hole where TCP segments larger than the tunnel MTU are silently dropped
   c) A DNS resolution failure for the HTTP server name
   d) The VPN tunnel dropping packets during ECMP load balancing

3. After connecting an acquired company's network, traffic to their inventory system returns wrong data from your own subnet. This is caused by:
   a) A BGP route with higher MED winning over the correct route
   b) Overlapping CIDR ranges between the two networks, causing the most-specific or first-installed route to match unexpectedly
   c) The acquired company's DNS server returning incorrect IP addresses
   d) MTU fragmentation causing packets to be delivered to the wrong host

4. The correct order for hybrid connectivity diagnosis is:
   a) Application → DNS → Routing → Tunnel
   b) Tunnel → Routing → DNS → Application
   c) DNS → Routing → Tunnel → Application
   d) Routing → Tunnel → DNS → Application

**Answers:** 1-b, 2-b, 3-b, 4-b

## 12. Practical assignment

1. Write a hybrid network troubleshooting checklist with 10 items covering each layer: tunnel state, BGP sessions, route tables, CIDR overlaps, DNS resolution, MTU, firewall rules, asymmetric routing, certificate/PSK expiry, and monitoring coverage.
2. For each of the four faults in this lesson, write a prevention action that would have caught the fault before it went to production: (a) automated route advertisement test, (b) CIDR conflict check script, (c) MTU test in the deployment pipeline, (d) DNS test suite from both sites.
3. Research how AWS CloudWatch Network Insights and GCP Network Intelligence Center can be used to diagnose routing and connectivity issues. What are their limits compared to the manual diagnostic method in this lesson?

## 13. Lesson summary

Hybrid connectivity failures are diagnosed bottom-up: tunnel → routing → DNS → application. A tunnel that is `ESTABLISHED` with BGP `UP` can still pass no traffic if a route-map or prefix-list blocks route advertisement. Overlapping CIDRs from an acquired or added network cause silent routing to the wrong destination — always audit CIDRs before connecting new networks. MTU black holes appear as large-packet failures while pings succeed; set MSS clamping at 1360 bytes on IPsec tunnel interfaces. DNS forwarding loops cause SERVFAIL with a 30-second delay; always use specific zone forwarding, never catch-all. Write the troubleshooting checklist before the incident, not during it.

## 14. Further learning

- [FRRouting show commands reference](https://docs.frrouting.org/en/latest/bgp.html#show-bgp-commands) — BGP diagnostics
- [Wireshark IPsec dissector](https://wiki.wireshark.org/IPsec) — packet-level tunnel debugging
- [Linux PMTUD and MSS clamping](https://www.kernel.org/doc/html/latest/networking/ip-sysctl.html) — TCP MSS and MTU settings
- [AWS Network Insights](https://docs.aws.amazon.com/vpc/latest/reachability/what-is-reachability-analyzer.html) — reachability analysis tool
- [GCP Network Intelligence Center](https://cloud.google.com/network-intelligence-center/docs) — connectivity tests and flow analysis
