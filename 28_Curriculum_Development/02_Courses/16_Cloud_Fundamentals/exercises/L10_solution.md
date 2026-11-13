# C16-L10 Connecting networks, private service access, DNS and load balancing: reference solution

The diagram extension below was appended to the lab's sample answer and run through `review_diagram.py` on the author's machine (Windows Git Bash, CPython 3.13) on 2026-11-13; it printed eight PASS lines and exited 0 (output at the end of Part 1). The route tables and DNS design are design answers that no script checks. No cloud resource was created.

## Part 1: diagram additions

Append these lines to the lab's sample diagram (`brewbase-network.sample.mmd`, keep everything above `STORE`):

```text
    subgraph HUB["Hub network 10.60.0.0/20 (shared services, transit router)"]
        TGW["Hub transit router"]
        HDNS["Private DNS zone: inbound resolver endpoint 10.60.0.10"]
    end
    OFFICE(["Office network (on-premises)"])
    PARTNER(["Partner network 172.20.0.0/16"])
    PEPS["Private endpoint service: partner API"]
    OFFICE -->|"site-to-site VPN, two tunnels"| TGW
    TGW -->|"attachment"| APIA
    PARTNER -->|"private endpoint, one API only"| PEPS
    PEPS --> APIA
```

Checker output, *recorded*:

```text
PASS database is not public and has no direct internet connection
PASS 9 CIDRs, no overlaps, none inside the on-premises ranges
PASS egress path defined: private subnets -> NAT -> internet gateway
PASS DNS defined: public and private zones
PASS object store is reached only through a private endpoint
PASS public load balancer is fed from the internet
PASS 2 zones drawn
PASS explanation has 6 path sections of 25+ words
```

The hub uses `10.60.0.0/20`: it overlaps none of the Brewbase blocks, the office (`192.168.0.0/16`), the pretend office range (`10.0.0.0/16`) or the partner (`172.20.0.0/16`). The office label carries no CIDR because the checker rejects labels inside the on-premises ranges. The word "VPN" and the hub and endpoint nodes are present as required.

## Part 2: route tables

| Table | Destination | Target |
|---|---|---|
| Hub | `10.30.0.0/16` | production attachment |
| Hub | `10.20.0.0/16` | staging attachment |
| Hub | `192.168.0.0/16` | VPN connection |
| Production | `10.30.0.0/16` | local |
| Production | `192.168.0.0/16` | hub attachment |
| Production | `172.20.0.0/16` | **no route** (the partner reaches only the endpoint service) |
| Production | `10.20.0.0/16` | **no route** (staging is unreachable) |
| Staging | `10.20.0.0/16` | local |
| Staging | `192.168.0.0/16` | hub attachment |
| Staging | `10.30.0.0/16` | **no route** |

Each spoke has its own hub route table, so the hub does not forward between production and staging even though it could. The partner never sees the production range: they connect to a private endpoint in their own network, and the endpoint service in production forwards only to `orders-api`.

## Part 3: DNS design

- **Private zone** `prod.internal`, attached to production and to the hub, holds `admin.prod.internal`, `api.prod.internal` and `db.prod.internal`.
- **Inbound resolver endpoint** in the hub at `10.60.0.10`: the office DNS servers forward queries for `prod.internal` to it over the VPN, so only the office (through the VPN) and attached networks resolve these names.
- **Outbound forwarding rule** for the office domain (for example `corp.example`) to the office DNS servers, so that cloud instances can resolve office names.
- The public zone contains only the customer-facing name; `admin.prod.internal` does not exist on the internet.

## Part 4: review (three weaknesses the checker cannot see)

1. **One VPN gateway or tunnel.** The office loses access if it fails. Fix: two tunnels on two gateways (or an interconnect with a VPN backup), tested by failover.
2. **One NAT gateway for both zones** (the sample draws one). A zone failure removes egress for the other zone and cross-zone traffic costs extra. Fix: one NAT gateway per zone, each used by its own zone's route table.
3. **The hub as a single point of failure.** Everything routed through it stops with it. Fix: redundant attachments and gateways in two zones, and a documented break-glass path.
4. (Bonus) The partner endpoint service has no rate limit or logging; add both, and an allow-list of partner accounts.

## Marking

| Criterion | Evidence |
|---|---|
| Checker passes; words VPN, hub, endpoint present | Part 1 |
| Office route present; no partner or staging route from production | Part 2 |
| DNS design names zone, inbound resolver, forwarding rule | Part 3 |
| Three weaknesses with fixes | Part 4 |
| No overlap with 192.168.0.0/16, 172.20.0.0/16 or Brewbase blocks | Part 1 note |

Common weak answers: peering the partner into production; leaving the hub in `10.0.0.0/16`; forgetting that routes (not peering status) create reachability; putting `admin` in the public zone.
