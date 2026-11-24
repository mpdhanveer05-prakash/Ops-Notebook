---
id: C20-L07
title: "Hybrid DNS and service discovery"
course: C20
module: C20-M3
lesson_number: 7
status: draft
validated_on: null
level: advanced
type: hands-on
estimated_minutes: 150
---

## 1. Lesson introduction

A hybrid network where workloads can reach each other by IP is half-built. The other half is name resolution: on-premises services that resolve cloud hostnames, cloud services that resolve on-premises hostnames, and no forwarding loops. This lesson extends the containerlab topology from L06 with DNS servers on both sides, configures conditional forwarding in both directions, and diagnoses the resolution failures that make hybrid DNS one of the most common sources of hard-to-debug connectivity issues.

## 2. Prerequisites

- C04-L12: DNS record types, recursive resolution, TTLs
- C20-L06: Hybrid connectivity with VPN and BGP (the network that DNS will run over)

## 3. Learning objectives

By the end of this lesson you will be able to:

1. Design name resolution across on-premises and cloud with private zones, split horizon and conditional forwarding
2. Configure forwarders in both directions between simulated environments
3. Explain provider resolver endpoints and private DNS features and map them to the local design
4. Diagnose resolution failures with `dig` and resolver logs

## 4. Conceptual explanation

### Authoritative vs. recursive roles

| Role | Function | Example |
|---|---|---|
| **Authoritative** | Holds the zone data; answers queries for names it owns | On-premises BIND server for `internal.brewbase.local` |
| **Recursive (resolver)** | Accepts queries from clients; resolves by querying authoritative servers on their behalf | The resolver at 10.10.0.53 that clients point to |

A single server often plays both roles. In a hybrid design:
- On-premises: an authoritative + recursive server for `.internal.brewbase.local`
- Cloud: a managed resolver (AWS Route 53 Resolver, Azure DNS Private Resolver, GCP Cloud DNS) for the cloud VPC

### Private zones and split-horizon DNS

**Private zone:** A DNS zone visible only within a specific network. The same zone name can have different records publicly vs. privately.

**Split-horizon DNS:** A design where:
- Public queries for `orders-api.brewbase.com` → public IP (load balancer)
- Private queries for `orders-api.brewbase.com` from the VPC → private IP (internal service)

This avoids hairpin routing (private traffic going out to the internet and back in) and keeps private IP addresses out of public DNS.

### Conditional forwarding

**Conditional forwarding** routes DNS queries for a specific zone to a designated server:

```
On-premises resolver rule:
  Queries for *.cloud.brewbase.internal → forward to 10.20.0.2 (cloud resolver)
  
Cloud resolver rule:
  Queries for *.onprem.brewbase.internal → forward to 10.10.0.53 (on-premises DNS)
  All other queries → forward to 8.8.8.8 (internet)
```

**Bidirectional forwarding setup:**
1. On-premises creates a conditional forwarder for the cloud zone, pointing to the cloud resolver endpoint
2. Cloud creates a forwarding rule for the on-premises zone, pointing to the on-premises resolver (reachable over the VPN from L06)

### Provider resolver endpoints

| Provider | Feature | How it works |
|---|---|---|
| **AWS Route 53 Resolver** | Inbound and outbound endpoints | Inbound endpoint: DNS queries from on-premises come into the VPC via the VPN; outbound endpoint: VPC queries for on-premises zone are forwarded over the VPN |
| **Azure DNS Private Resolver** | Inbound and outbound endpoints | Same pattern; deployed as a managed service in a delegated subnet |
| **GCP Cloud DNS** | DNS peering + forwarding zones | Forwarding zones forward queries to on-premises; DNS peering shares zones between VPCs |

### Naming conventions across environments

Consistent naming prevents ambiguity and makes automation reliable:

```
On-premises:   <service>.<team>.onprem.brewbase.internal
Cloud (AWS):   <service>.<team>.aws.brewbase.internal
Cloud (GCP):   <service>.<team>.gcp.brewbase.internal
Shared:        <service>.brewbase.internal (resolved by split-horizon)
```

### Forwarding loops and timeouts

The most common hybrid DNS failure is a forwarding loop:
1. On-premises resolver has a conditional forwarder: `*.cloud.internal` → cloud resolver
2. Cloud resolver has a conditional forwarder: `*.internal` → on-premises resolver (too broad!)
3. Query for `db.onprem.internal` goes: on-premises → cloud (matches `*.internal`) → on-premises → cloud → ...

**Prevention:** Use the most specific zone possible in forwarding rules. Never use a catch-all forwarder (`.` or `*.internal`) that could match your own zones.

## 5. Architecture and working principles

```mermaid
%% Hybrid DNS with conditional forwarding
graph TD
    subgraph "On-premises"
        OP_CLIENT[Client\n10.10.1.10]
        OP_DNS[BIND/CoreDNS\n10.10.0.53\nauthoritative for\n*.onprem.brewbase.internal]
    end

    subgraph "VPN Tunnel (from L06)"
        TUNNEL[IPsec BGP tunnel]
    end

    subgraph "Cloud"
        CLD_RESOLVER[Route 53 Resolver\nor Cloud DNS\n10.20.0.2\nauthoritative for\n*.aws.brewbase.internal]
        CLD_SERVICE[orders-api\n10.20.1.20]
    end

    OP_CLIENT -->|"resolve orders-api.aws.brewbase.internal"| OP_DNS
    OP_DNS -->|"conditional forward:\n*.aws.brewbase.internal → 10.20.0.2"| TUNNEL
    TUNNEL --> CLD_RESOLVER
    CLD_RESOLVER -->|"10.20.1.20"| OP_DNS
    OP_DNS -->|"10.20.1.20"| OP_CLIENT
    OP_CLIENT -->|"connect 10.20.1.20:8080"| TUNNEL
    TUNNEL --> CLD_SERVICE

    style OP_DNS fill:#4285f4,color:#fff
    style CLD_RESOLVER fill:#34a853,color:#fff
```

## 6. Real-world engineering examples

**The forgotten conditional forwarder direction:** A retail company set up DNS forwarding from on-premises to their AWS VPC. Cloud services could not reach on-premises services by name. Investigation with `dig @10.20.0.2 db.onprem.brewbase.internal` showed the cloud resolver had no forwarding rule for `onprem.brewbase.internal` — it only had the inbound direction configured. The fix was a Route 53 Resolver outbound endpoint with a forwarding rule pointing to the on-premises BIND server via the VPN. The on-premises IP was reachable via the VPN from L06.

**The split-horizon hairpin:** An e-commerce company deployed their orders-api behind an AWS ALB with both a public DNS record and a private record in Route 53. The on-premises integration team hardcoded the public ALB DNS name in the integration config. Traffic from on-premises was going: on-premises → internet → AWS ALB → orders-api. This was both inefficient and created an unexpected public egress charge. The fix: add a conditional forwarder on-premises for `internal.brewbase.com` pointing to the Route 53 private zone. All traffic now goes over the VPN.

**The 30-second timeout mystery:** A platform team built hybrid DNS between GCP and an on-premises CoreDNS. All resolution worked except for public internet names (e.g., `api.stripe.com`) from cloud VMs, which timed out for exactly 30 seconds before returning a result. Investigation: the cloud DNS forwarding zone was configured to forward `api.stripe.com` → on-premises CoreDNS, which had no forwarding rule for it, so it tried to resolve authoritatively (failed), fell back to 8.8.8.8 (succeeded), and returned the result. The 30-second delay was the CoreDNS SERVFAIL retry timeout. The fix: use a specific forwarding zone for `onprem.brewbase.internal` only; let the cloud resolver handle all other names itself.

## 7. Technical demonstration

```bash
# Extending the containerlab topology from L06 with DNS servers

# Update the topology file to add DNS nodes
cat >> labs/LAB06_hybrid_vpn/topology.yml << 'EOF'

    # On-premises CoreDNS
    onprem-dns:
      kind: linux
      image: coredns/coredns:1.11.1
      binds:
        - labs/LAB07_hybrid_dns/configs/onprem-Corefile:/Corefile
        - labs/LAB07_hybrid_dns/configs/onprem.zone:/zones/onprem.zone

    # Cloud CoreDNS (simulates Route 53 Private Hosted Zone)
    cloud-dns:
      kind: linux
      image: coredns/coredns:1.11.1
      binds:
        - labs/LAB07_hybrid_dns/configs/cloud-Corefile:/Corefile
        - labs/LAB07_hybrid_dns/configs/cloud.zone:/zones/cloud.zone
EOF

# On-premises Corefile: authoritative for onprem.brewbase.internal
cat > labs/LAB07_hybrid_dns/configs/onprem-Corefile << 'EOF'
onprem.brewbase.internal:53 {
    file /zones/onprem.zone
    log
    errors
}

# Conditional forward: cloud zone → cloud DNS
aws.brewbase.internal:53 {
    forward . 10.20.0.53
    log
    errors
}

# All other queries → public internet
.:53 {
    forward . 8.8.8.8
    log
    errors
}
EOF

# On-premises zone file
cat > labs/LAB07_hybrid_dns/configs/onprem.zone << 'EOF'
$ORIGIN onprem.brewbase.internal.
$TTL 60
@       IN  SOA  onprem-dns.onprem.brewbase.internal. admin.brewbase.internal. (
                 2026112401 3600 900 604800 60 )
        IN  NS   onprem-dns.onprem.brewbase.internal.
onprem-dns  IN  A  10.10.0.53
inventory-api  IN  A  10.10.1.20
stock-db  IN  A  10.10.1.30
EOF

# Cloud Corefile: authoritative for aws.brewbase.internal
cat > labs/LAB07_hybrid_dns/configs/cloud-Corefile << 'EOF'
aws.brewbase.internal:53 {
    file /zones/cloud.zone
    log
    errors
}

# Conditional forward: on-premises zone → on-premises DNS
onprem.brewbase.internal:53 {
    forward . 10.10.0.53
    log
    errors
}

.:53 {
    forward . 8.8.8.8
    log
    errors
}
EOF

# Cloud zone file
cat > labs/LAB07_hybrid_dns/configs/cloud.zone << 'EOF'
$ORIGIN aws.brewbase.internal.
$TTL 60
@       IN  SOA  cloud-dns.aws.brewbase.internal. admin.brewbase.internal. (
                 2026112401 3600 900 604800 60 )
        IN  NS   cloud-dns.aws.brewbase.internal.
cloud-dns  IN  A  10.20.0.53
orders-api  IN  A  10.20.1.20
analytics-db  IN  A  10.20.1.30
EOF

# Restart the lab with DNS nodes
sudo containerlab deploy -t labs/LAB06_hybrid_vpn/topology.yml --reconfigure

# --- Verify resolution from on-premises ---
# On-premises → on-premises name
docker exec clab-brewbase-hybrid-onprem-host \
  dig @10.10.0.53 inventory-api.onprem.brewbase.internal

# On-premises → cloud name (via conditional forward)
docker exec clab-brewbase-hybrid-onprem-host \
  dig @10.10.0.53 orders-api.aws.brewbase.internal

# Cloud → on-premises name (via conditional forward)
docker exec clab-brewbase-hybrid-cloud-host \
  dig @10.20.0.53 inventory-api.onprem.brewbase.internal

# --- Diagnose a forwarding loop (simulate misconfiguration) ---
# Change the cloud Corefile to have too-broad forwarder (don't do this in production!)
# Then observe the SERVFAIL or loop with:
docker exec clab-brewbase-hybrid-onprem-host \
  dig @10.10.0.53 orders-api.aws.brewbase.internal +time=5

# --- Check resolver logs for errors ---
docker logs clab-brewbase-hybrid-onprem-dns 2>&1 | tail -20
docker logs clab-brewbase-hybrid-cloud-dns 2>&1 | tail -20

# --- Cleanup ---
# sudo containerlab destroy -t labs/LAB06_hybrid_vpn/topology.yml --cleanup
```

## 8. Hands-on lab

See [labs/LAB07_hybrid_dns/README.md](../labs/LAB07_hybrid_dns/README.md).

**Goal:** Extend the L06 containerlab topology with CoreDNS servers on both sides; configure conditional forwarding in both directions; verify that all names resolve from both sides; introduce a forwarding loop and diagnose it; write a test script that validates resolution from both sides.

**Success criteria:**
- `dig @10.10.0.53 orders-api.aws.brewbase.internal` returns `10.20.1.20` from onprem-host
- `dig @10.20.0.53 inventory-api.onprem.brewbase.internal` returns `10.10.1.20` from cloud-host
- Forwarding loop diagnosed and fixed with specific zone forwarding rules
- Test script passes from both sides with zero failures

## 9. Common mistakes and troubleshooting

| Mistake | Symptom | Fix |
|---|---|---|
| Forwarding loop | SERVFAIL; `dig` hangs for the full timeout | Use the most specific zone in forwarding rules; never use `*` or `.` as the forwarded zone name on a resolver that also receives queries for that zone |
| Conditional forwarder only in one direction | On-premises can resolve cloud names but cloud cannot resolve on-premises names | Configure forwarding rules on both sides |
| Forwarding to wrong IP | `dig` returns SERVFAIL immediately | Verify the resolver IP is reachable over the VPN (`ping`); verify port 53 is open |
| Public name resolution broken | Internet names time out from cloud VMs | Catch-all forwarder to public DNS must be on the same resolver; check fallback order |
| Long TTL on forwarded records | Stale IP served after a cutover | Set TTL to 60s for internal hybrid records; never cache the IP of a service being migrated |

## 10. Best practices

1. **Use the most specific zone possible in forwarding rules** — `orders.onprem.brewbase.internal` not `*.internal`; prevents loops and misrouting.
2. **Configure forwarding in both directions** — hybrid DNS with one-way forwarding is a half-built system; cloud-to-on-premises and on-premises-to-cloud must both work.
3. **Use low TTLs (60s) for hybrid DNS records** — hybrid environments change more often than production; a 3600s TTL means IP changes take an hour to propagate.
4. **Test DNS before testing connectivity** — `dig @resolver hostname` to verify resolution before `ping hostname`; failing to separate DNS failures from routing failures adds hours to diagnosis.
5. **Document every forwarding rule with its purpose** — hybrid DNS configurations are built incrementally and rarely fully documented; a comment explaining "forward to on-premises DB server" prevents accidental deletion.

## 11. Knowledge check

1. Split-horizon DNS means:
   a) The DNS zone is split across two authoritative servers for redundancy
   b) The same zone name has different records for public and private queries; private queries return internal IPs
   c) DNS traffic is split 50/50 between two resolvers
   d) DNS responses are split into two packets for reliability

2. A conditional forwarder on an on-premises resolver for `aws.brewbase.internal` pointing to `10.20.0.53` will:
   a) Forward all DNS queries from the on-premises network to `10.20.0.53`
   b) Forward only queries for names ending in `aws.brewbase.internal` to `10.20.0.53`
   c) Forward queries for `aws.brewbase.internal` only when `10.20.0.53` is unreachable
   d) Allow `10.20.0.53` to query the on-premises resolver

3. A DNS forwarding loop occurs when:
   a) A resolver forwards a query to itself
   b) Two resolvers forward the same zone to each other, creating an infinite query chain
   c) The TTL on a record is set to zero
   d) A resolver has more than 5 forwarding rules

4. The correct tool for diagnosing a DNS resolution failure is:
   a) `ping hostname` — to verify both DNS and connectivity
   b) `dig @resolver hostname` — to test resolution from a specific resolver independently of connectivity
   c) `nslookup hostname` — always use nslookup for compatibility
   d) `traceroute hostname` — to trace the query path through the network

**Answers:** 1-b, 2-b, 3-b, 4-b

## 12. Practical assignment

1. Write a DNS test script (`test-hybrid-dns.sh`) that: from the on-premises host, resolves 5 names (3 on-premises, 2 cloud); from the cloud host, resolves 5 names (2 on-premises, 3 cloud); checks each result against the expected IP; exits with 0 on all pass and 1 with a failure report on any miss.
2. Simulate the scenario where `orders-api` migrates from IP 10.20.1.20 to 10.20.1.21. Update the cloud DNS zone, re-run the test script, and measure how quickly the new IP propagates to the on-premises client (observe with `watch dig @10.10.0.53 orders-api.aws.brewbase.internal`).
3. Research the Route 53 Resolver inbound and outbound endpoint pricing. For a hybrid environment with 1 million DNS queries per month over the VPN, calculate the monthly cost of Route 53 Resolver endpoints vs. self-managed CoreDNS on EC2.

## 13. Lesson summary

Hybrid DNS requires authoritative zones on both sides, conditional forwarding in both directions, and low TTLs for hybrid-internal records. Split-horizon DNS prevents internal IPs from appearing in public DNS and prevents hairpin routing. Conditional forwarders must use specific zone names — catch-all forwarders cause loops. Provider resolver endpoints (Route 53 Resolver, Azure DNS Private Resolver, GCP forwarding zones) are the managed alternatives to self-hosted CoreDNS or BIND in cloud environments. `dig @resolver hostname` is the primary diagnostic tool — always test DNS independently of connectivity. Document every forwarding rule.

## 14. Further learning

- [CoreDNS documentation](https://coredns.io/manual/toc/) — Corefile syntax, plugins, and forwarding
- [AWS Route 53 Resolver](https://docs.aws.amazon.com/Route53/latest/DeveloperGuide/resolver.html) — inbound/outbound endpoints
- [Azure DNS Private Resolver](https://learn.microsoft.com/en-us/azure/dns/dns-private-resolver-overview) — setup and architecture
- [GCP Cloud DNS forwarding zones](https://cloud.google.com/dns/docs/zones/forwarding-zones) — forwarding configuration
- [Mess with DNS](https://messwithdns.net/) — interactive DNS learning tool
