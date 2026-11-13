---
id: C16-L10
course: C16
module: C16-M3
title: Connecting networks, private service access, DNS and load balancing
level: intermediate
type: mixed
estimated_minutes: 120
prerequisites: [C16-L09]
environment: local
cost: "Free (paper design, Mermaid and Python; no cloud account needed)"
tools: ["Text editor, Bash and Python 3.10+ (the lab checker uses the standard library only)", "A Mermaid preview (VS Code extension or an online live editor), optional"]
diagrams: [C16-D09]
labs: [C16-LAB10]
deprecations: []
status: draft
last_reviewed: 2026-11-13
validated_on: null
---

# Connecting networks, private service access, DNS and load balancing

## 1. Lesson introduction

Brewbase's production network is private, segmented and filtered. Then the real requests arrive. The team wants a staging network that can reach a shared logging service, the office wants to reach a private admin page, orders receipts must be stored in the provider's object storage without going over the public internet, customers must find the shop by a name and be spread over healthy web servers, and the finance team's old system in a partner's data centre must be reachable by `orders-api`.

Every one of these is a question about **connecting things**: network to network, private subnet to managed service, name to address, and customer to one of several servers. The pieces are named differently by each provider but come in a small number of kinds, and a handful of rules (peering is not transitive, overlapping ranges cannot be joined, a private endpoint puts a managed service on a private address, a load balancer needs health checks) prevent most of the mistakes. By the end you will be able to draw the whole Brewbase production network and defend every path in it.

**The problem this lesson solves:** a network that can only talk to itself is useless, and a network that connects to everything without design is a security and cost problem. You need to choose, for each connection, the right kind and be able to say why.

## 2. Prerequisites

- [C16-L09](L09_Cloud_Firewalls_Stateful_And_Stateless.md): firewalls and tiers. [C16-L08](L08_Virtual_Networks_Subnets_And_Routing_From_First_Principles.md): CIDR plans and route tables. The lab starts from your production CIDR plan.
- C04-L18 (DNS), C04-L21 (TLS) and C04-L25 (load balancing and CDN) as refreshers.

**Self-check:**

1. What does an `A` record map? (A name to an IPv4 address; `AAAA` maps to IPv6.)
2. What does "terminating TLS" at a load balancer mean? (The load balancer holds the certificate, decrypts the HTTPS request and forwards it, possibly re-encrypting.)
3. Why can two networks that both use `10.0.0.0/16` not be joined? (A router cannot tell which `10.0.5.7` is meant.)

## 3. Learning objectives

By the end of this lesson you will be able to:

1. Compare peering, hub-and-spoke transit, VPN and dedicated interconnect for connecting networks.
2. Explain why peering is not transitive and how a hub design solves it.
3. Explain how private endpoints let a private subnet reach a managed service without internet egress.
4. Choose a layer-4 or layer-7 managed load balancer and a DNS design (public and private zones) for Brewbase.

## 4. Conceptual explanation

### 4.1 Network peering, non-transitivity and overlap

**Peering** is a direct, private connection between two virtual networks. Traffic stays on the provider's backbone, with no gateway device and usually no bandwidth bottleneck, and each side adds routes (destination = the other network's CIDR, target = the peering link) and allows the traffic in its firewalls. It is the cheapest and simplest way to connect two networks.

Two rules govern it:

1. **Overlapping ranges cannot be peered.** The providers refuse the connection or the routes cannot be created, because the routing table could not decide which side an address belongs to. This is why the CIDR plan in L08 matters.
2. **Peering is not transitive.** If A is peered with B, and B is peered with C, then A **cannot** reach C through B. Peering connects exactly two networks; B does not forward packets between its peers. To let A and C talk you peer them directly, or you build a hub.

The number of peerings in a full mesh grows quickly: with N networks you need N x (N - 1) / 2 links (three networks, 3 links; ten networks, 45), and every link needs routes on both sides. That is why larger organisations stop peering everything with everything.

### 4.2 Hub-and-spoke and transit routing

A **hub-and-spoke** design connects every network (a **spoke**) to one central network or device (the **hub**) instead of to each other. The hub is a **transit** point: it forwards traffic between spokes and to the office. Providers sell this as a managed service (an AWS transit gateway, Azure Virtual WAN or a hub virtual network with a routing appliance or firewall, Google Cloud Network Connectivity Center; names and features change, so check the current documentation) and you can also build it from a hub network with a router VM.

What a hub gives you:

- **Fewer links:** N spokes need N attachments instead of N x (N - 1) / 2 peerings.
- **One place for shared services:** DNS resolvers, logging, a firewall, a VPN to the office.
- **One place to inspect and control:** all inter-spoke traffic crosses the hub, where a firewall can allow only what you intend.
- **A routing decision, not an accident:** because transit is a feature you switch on and route deliberately, spoke-to-spoke traffic exists only where you permit it. In Brewbase, production and staging both attach to the hub, but their route tables carry **no route** to each other, so a bug in staging cannot reach production.

The costs are the hub's hourly and per-GB charges, an extra hop, and a central component whose failure affects everyone, so it needs redundancy.

### 4.3 Site-to-site VPN and dedicated interconnect

To connect a cloud network to the office or another data centre you have two families of options (cross-cloud connections are in C20):

| | Site-to-site VPN | Dedicated interconnect |
|---|---|---|
| What it is | Encrypted IPsec tunnels over the public internet between a provider gateway and your router or firewall | A private physical or leased circuit from your site (or a facility) to the provider |
| Product names (check current) | AWS Site-to-Site VPN, Azure VPN Gateway, Google Cloud VPN | AWS Direct Connect, Azure ExpressRoute, Google Cloud Interconnect |
| Set-up time | Hours | Weeks (ordering circuits) |
| Bandwidth and latency | Limited per tunnel; varies with the internet | Higher, steadier bandwidth and latency; priced by port speed |
| Encryption | Always | Not always by default; add an overlay VPN or link encryption if required |
| Cost | Low | High, fixed |
| Typical use | Small offices, backup path, early connection | Large steady traffic, strict latency, regulated data |

A VPN has two tunnels for resilience (a provider typically gives two endpoints), and most designs run a VPN as a backup even when they have an interconnect. Both need routing: either **static routes** you maintain, or **dynamic routing** (BGP) that exchanges the networks automatically. As always, the CIDRs must not overlap: the office's `192.168.0.0/16` was excluded from every Brewbase cloud block for exactly this reason.

### 4.4 Service endpoints and private endpoints (the private link pattern)

Managed services such as object storage, databases and queues normally have **public endpoints**: names that resolve to public addresses. A VM in a private subnet reaching them through a NAT gateway works, but the traffic leaves your network, you pay NAT per-GB charges, and the firewall must allow outbound access to the internet.

Providers offer two ways to avoid that:

- **Service endpoints and gateway-style endpoints.** Your subnet gets a more specific route to the service, so its traffic goes straight to the provider's backbone instead of through NAT. Examples: AWS gateway endpoints for some services such as S3 (a route to a managed prefix list, no hourly charge) and Azure service endpoints (the subnet's identity is presented to the service, though the service address is still public). The service is still reached by its public address; the path is the difference.
- **Private endpoints** (the **private link pattern**: AWS PrivateLink interface endpoints, Azure Private Endpoint, Google Cloud Private Service Connect). A network interface with a **private IP address from your subnet** is created for the service. Your instances connect to that private address, DNS is arranged so the service's name resolves to it, and the service can then be locked so that it accepts only that private path. The service is "inside" your network address plan, reachable from peered and VPN-connected networks, and **no internet egress, NAT or public address is needed**. The costs are an hourly charge per endpoint and a per-GB charge, so budget them (C16-L24).

For Brewbase: `orders-api` stores receipts in object storage. With a private endpoint the receipt upload goes from `10.30.16.10` to the endpoint's private address (for example `10.30.40.5`) and never touches the NAT gateway or the internet. The storage bucket's policy can then deny every request that does not arrive through the endpoint.

### 4.5 Cloud DNS: public zones, private zones, split horizon and resolver forwarding

Every cloud runs a DNS service. The pieces:

- A **public zone** holds the records the world sees (`shop.brewbase.example` to the load balancer). The registrar's name servers must point at it (C04-L18).
- A **private zone** holds names that resolve **only from inside the networks it is attached to**. Brewbase puts `db.prod.internal` here, so the application connects to a stable name instead of an address that may change when a database is replaced, and the name does not exist on the internet.
- **Split horizon** means the same name returns different answers inside and outside: the public zone returns the load balancer's public address; a private zone with the same name returns an internal address. It lets internal clients take a shorter path, and hides internal topology from outsiders.
- **Resolver forwarding** connects the cloud's resolver with another DNS system. An **outbound** forwarding rule sends queries for `corp.example` to the office's DNS servers; an **inbound** endpoint gives the office a private IP address where it can send queries for cloud private zones. Without it, the office cannot resolve `db.prod.internal` and the cloud cannot resolve office names.

Each network has a built-in resolver at a provider-specific address that answers private zone names first and public names otherwise. Private endpoints depend on DNS: the managed service's normal name must resolve to the endpoint's private address inside your network. Most providers do this by attaching a special private zone for you, and the classic failure is that the zone is not attached to the network (the name then resolves to the public address and traffic goes the long way or is blocked).

### 4.6 Managed load balancers: layer 4 versus layer 7

A **load balancer** gives clients one stable address and spreads their connections over a set of healthy backends. Providers offer two families:

| | Layer 4 (network) load balancer | Layer 7 (application) load balancer |
|---|---|---|
| Works on | TCP, UDP and TLS connections: addresses and ports | HTTP and HTTPS requests: host names, paths, headers, cookies |
| Typical strengths | Very high throughput and low latency, static addresses, preserves the client address, any protocol (database, game, MQTT) | Routing by host and path (`/api` to one service, `/` to another), TLS termination and certificates, redirects, WAF integration, request-level health checks |
| Typical limits | No understanding of URLs; TLS passes through unless you terminate at the balancer | More processing per request; HTTP and gRPC mostly |
| Brewbase use | A front for a non-HTTP service, or for fixed IP requirements | The public front door for `web` and `orders-api` |

Three features cut across both:

- **Health checks.** The balancer probes each backend (a TCP connect, or an HTTP request to `/healthz`) and sends traffic only to healthy ones. Choose the interval, timeout and thresholds deliberately: too aggressive causes flapping; too lax keeps sending customers to a dead server. A readiness check (`/readyz`) is the better target than liveness when a service can be alive but not ready.
- **TLS termination.** At a layer 7 balancer the certificate is installed once (provider-managed certificates are common); the balancer decrypts, can inspect and route, and forwards to the backends over HTTP or re-encrypted HTTPS. Forward the original client address in a header such as `X-Forwarded-For`, because the backend otherwise sees only the balancer's address.
- **Scope: zonal, regional or global.** A load balancer may live in one zone, spread across the zones of a region (the usual choice; it survives one zone failure), or be **global**, answering from edge locations and routing to the nearest healthy region. Scope names and capabilities differ by provider and product, so check the documentation; the principle is that a balancer in one zone is a single point of failure for a design that spans two.

### 4.7 CDN in front of static content (refresher)

A **content delivery network (CDN)** caches static files at edge locations near customers (C04-L25, L03 in this course), reducing latency and load on the origin. For Brewbase, the menu images and the built front-end files can be served from object storage through a CDN, so `web` serves almost nothing at the lunch peak. The cache's origin should be reachable only from the CDN (a restriction on the bucket or the load balancer), and dynamic API calls pass through uncached. Remember to plan cache invalidation when a new build is released.

## 5. Architecture and working principles

### 5.1 Hub-and-spoke with peering and private endpoints

Diagram C16-D09 shows how the connection pieces fit together.

```mermaid
%% C16-D09 Hub-and-spoke with peering and private endpoints
%% Used in: C16-L10. Alt text: A hub network holds shared services and a transit router; the production and staging spoke networks each connect to the hub but not to each other, because peering is not transitive. The office connects to the hub over a VPN. Inside the production spoke, a private endpoint gives the app subnet a private address for the managed object store, so that traffic never uses the internet.
flowchart LR
    OFFICE["Office 192.168.0.0/16"]
    subgraph HUB["Hub network 10.60.0.0/20 (shared services, transit routing)"]
        TGW["Transit router or hub gateway"]
        SHARED["Shared services: DNS resolver, logging"]
    end
    subgraph PROD["Spoke: production 10.30.0.0/16"]
        PAPP["App subnet 10.30.16.0/22"]
        PEP["Private endpoint 10.30.40.5"]
    end
    subgraph STAGE["Spoke: staging 10.20.0.0/16"]
        SAPP["App subnet 10.20.16.0/22"]
    end
    STORE[("Managed object store (provider service)")]
    OFFICE <-->|"site-to-site VPN"| TGW
    TGW <-->|"peering or attachment"| PROD
    TGW <-->|"peering or attachment"| STAGE
    TGW --- SHARED
    PROD -. "no direct path: not transitive, blocked by design" .- STAGE
    PAPP --> PEP
    PEP ==>|"provider private network"| STORE
```

*Figure 9. Hub-and-spoke with peering and private endpoints (C16-D09). Spokes talk to the hub, not to each other; the private endpoint keeps storage traffic off the internet.*

How to read it:

1. The **office** (`192.168.0.0/16`) connects to the hub by a site-to-site VPN; one tunnel pair serves every spoke.
2. The **hub** (`10.60.0.0/20`) holds the transit router and shared services such as DNS resolvers and logging.
3. **Production** (`10.30.0.0/16`) and **staging** (`10.20.0.0/16`) each attach to the hub by peering or a transit attachment.
4. The dotted line between production and staging marks the path that must **not** exist: peering is not transitive, and the hub's route tables are written so that spoke-to-spoke traffic is not forwarded.
5. Inside production, the app subnet reaches a **private endpoint** at `10.30.40.5`, a private address in the production range.
6. The endpoint connects to the provider's managed object store over the provider's private network; the app never uses NAT or the internet.
7. Nothing in the picture overlaps: each block is distinct, which is what makes the connections possible.

*Alt text: production and staging spokes attach to a hub that holds shared services and a VPN to the office; they have no direct path to each other, and a private endpoint in production gives the app subnet a private route to the managed object store.*

### 5.2 Choosing the connection for each need

| Need | Choice | Why |
|---|---|---|
| Two networks that talk a lot, nothing else | Peering | Simplest, cheapest, no extra device |
| Many networks plus shared services plus the office | Hub-and-spoke with transit | N attachments, central control and inspection |
| Small office, hours to set up | Site-to-site VPN | Quick, encrypted, cheap |
| Large steady traffic, strict latency | Dedicated interconnect (with a VPN backup) | Predictable, private circuit |
| Private subnet to a managed provider service | Private endpoint (or gateway endpoint where offered) | No NAT, no internet, can lock the service to that path |
| Customers to the web tier | Public layer 7 load balancer with TLS termination and health checks | Host and path routing, certificates, WAF |
| Non-HTTP front end or fixed addresses | Layer 4 load balancer | Throughput, protocols, static address |
| Names | Public zone for customers, private zone for internal names, forwarding for hybrid | Stable names, split horizon, hidden topology |

### 5.3 Every path of Brewbase production

LAB10 asks you to draw and defend these paths. The table is the checklist that a review uses.

| Path | Route | Firewall rule | DNS name | What fails if removed |
|---|---|---|---|---|
| Customer to web | Public DNS to the load balancer to `web` | LB: tcp 443 from internet; `web`: tcp 8080 from the LB | `shop.brewbase.example` | Shop unreachable |
| web to orders-api | Local route | `orders-api`: tcp 3000 from `web` | `api.prod.internal` (private zone) | Orders cannot be placed |
| orders-api to PostgreSQL | Local route to the data subnet | `postgres`: tcp 5432 from `orders-api` | `db.prod.internal` | No orders stored |
| orders-api to object store | Private endpoint | Endpoint: tcp 443 from the app subnet; bucket accepts only the endpoint | Storage name resolves to the endpoint's private address | Receipts not stored (or leak via NAT) |
| orders-api to the internet | Default route to NAT to the internet gateway | App egress: tcp 443 to named destinations | Public names via the resolver | No payments, no updates |
| Operator to a host | Identity-aware session or agent; no inbound 22 | Identity and role | none | No administration |

The sample solution in the lab shows these paths in one diagram; yours may differ. What matters is that every path has a route, a rule, a name and a stated failure.

### 5.4 Review checklist

Before accepting a network design, check: no public database and no direct internet route to the data subnet; CIDRs distinct from every network you may connect, including the office; an explicit egress path for every private subnet; a DNS design with public and private zones and a plan for forwarding; managed-service traffic via private endpoints where available; the public front door is a load balancer, not instances with public addresses; at least two zones for each tier; and, beyond what a script can see, single points of failure such as one NAT gateway shared by two zones.

## 6. Real-world engineering examples

These are illustrative scenarios, not reports about named organisations.

- **The route nobody added.** Production and the new analytics network are peered, but queries time out. The peering is "active", but neither route table has an entry for the other's CIDR, and the firewall has no rule. Peering gives the capability, not the traffic.
- **The spoke that reached everything.** A hub is built with transit routing that forwards between all attachments. A developer's staging spoke can now reach the production database subnet. The fix: route tables per attachment, so each spoke sees the hub and the shared services but not the other spokes.
- **The endpoint that resolved to the internet.** A private endpoint for object storage is created, but the application still goes through NAT. The storage name still resolves to the public address because the private DNS zone for the endpoint was never attached to the production network. After attaching it, the name resolves to `10.30.40.5` and the NAT charge disappears.
- **The sticky health check.** A load balancer's health check requests `/` on `web`, which returns 200 even when `web` cannot reach `orders-api`. Customers see errors from a "healthy" server. The check is changed to a readiness endpoint that tests its dependencies.
- **The one-zone balancer.** A load balancer is placed in a single zone's public subnet in front of two zones of web servers. When that zone fails, so does the shop, although the second zone is fine.

## 7. Technical demonstration

All commands run on any machine with Python 3. Outputs marked *recorded* were produced on the author's machine (Windows Git Bash, CPython 3.13). The scripts are teaching models: they have no relation to a provider's actual behaviour beyond the rules they state.

### 7.1 Peering is not transitive, overlap blocks peering (recorded)

```python
import ipaddress as ip
nets = {"hub": "10.60.0.0/20", "prod": "10.30.0.0/16", "staging": "10.20.0.0/16", "legacy": "10.30.0.0/16"}
peerings = [("hub", "prod"), ("hub", "staging")]
def can_peer(a, b):  return not ip.ip_network(nets[a]).overlaps(ip.ip_network(nets[b]))
def direct(a, b):    return (a, b) in peerings or (b, a) in peerings
def via_hub(a, b):   return direct(a, "hub") and direct(b, "hub")      # only if the hub forwards (transit)
print("prod  <-> hub     :", direct("prod", "hub"))
print("prod  <-> staging :", direct("prod", "staging"), " (peering is not transitive)")
print("prod  <-> staging via hub transit:", via_hub("prod", "staging"))
print("can peer prod with legacy?", can_peer("prod", "legacy"), " (10.30.0.0/16 overlaps itself)")
```

```text
prod  <-> hub     : True
prod  <-> staging : False  (peering is not transitive)
prod  <-> staging via hub transit: True
can peer prod with legacy? False  (10.30.0.0/16 overlaps itself)
```

The third line is true only if the hub is configured to forward between attachments **and** the route tables carry the routes; the model shows the capability, which your route tables then restrict (see the "spoke that reached everything" example).

### 7.2 Split-horizon DNS (recorded)

```python
ZONES = {
    "public":  {"shop.brewbase.example": "198.51.100.20 (load balancer)"},
    "private": {"db.prod.internal": "10.30.32.10", "shop.brewbase.example": "10.30.0.20 (internal LB address)"},
}
def resolve(name, inside):
    return ZONES["private" if inside else "public"].get(name) or "NXDOMAIN"
for inside in (False, True):
    for n in ("shop.brewbase.example", "db.prod.internal"):
        print(f"{'inside VPC ' if inside else 'on internet'} {n:22} -> {resolve(n, inside)}")
```

```text
on internet shop.brewbase.example  -> 198.51.100.20 (load balancer)
on internet db.prod.internal       -> NXDOMAIN
inside VPC  shop.brewbase.example  -> 10.30.0.20 (internal LB address)
inside VPC  db.prod.internal       -> 10.30.32.10
```

Outside the network the database name does not exist; inside, the same shop name gets an internal answer. 198.51.100.0/24 is a documentation range. (A real private zone answers only for the names in that zone and falls back to public DNS for the rest; the toy model shows the visible effect.)

### 7.3 A load balancer with health checks (recorded)

```python
backends = {"web-a": True, "web-b": True}
def pick(i):
    healthy = [b for b, ok in backends.items() if ok]
    return healthy[i % len(healthy)] if healthy else "503 no healthy backend"
print([pick(i) for i in range(4)])
backends["web-a"] = False       # health check fails for web-a
print([pick(i) for i in range(4)])
backends["web-b"] = False
print([pick(i) for i in range(2)])
```

```text
['web-a', 'web-b', 'web-a', 'web-b']
['web-b', 'web-b', 'web-b', 'web-b']
['503 no healthy backend', '503 no healthy backend']
```

Healthy backends share the load; when `web-a` fails its health check, traffic goes only to `web-b`; when none is healthy the balancer has nothing to send (a real one returns an error such as 503). The toy uses simple round robin; real balancers also weigh connections and drain existing ones.

### 7.4 The lab checker on a good and a broken design (recorded)

The lab's `review_diagram.py` reads a Mermaid flowchart and an explanation. On the sample answer it prints eight PASS lines (listed in the lab README). Adding one line, `IGW --> DBA`, to connect the internet gateway directly to the database node produces:

```text
FAIL public database: DBA is connected directly to the internet side (IGW -> DBA)
```

and the exit status is 1. Changing the first app subnet to `10.30.0.0/23`, which contains the first public subnet, produces `FAIL cidr: 10.30.0.0/24 (PUBA) overlaps 10.30.0.0/23 (APPA)`. The checker enforces drawing conventions and cannot judge whether the design is good; that is the job of the explanation you write and of a human reviewer.

## 8. Hands-on lab

**Lab C16-LAB10: Draw and defend the Brewbase network** (about 120 minutes, `full` automation: only Bash and Python 3 are needed, and `check.sh` runs the review checklist). Cost: free; no cloud account.

You will:

1. Run `setup.sh`: it creates `~/c16-lab10` with a nearly empty diagram, an explanation template and the checker.
2. List the components and decide, for each, the subnet, zone and tier.
3. Draw the production network as a Mermaid flowchart: `10.30.0.0/16`, two zones, three tiers, a private database, an object store reached by a private endpoint, a public load balancer, NAT and internet gateway, and public and private DNS zones, with CIDRs in the subnet labels.
4. Write `explanation.md` with at least five `## Path ...` sections (25 or more words each) answering: which route, which rule, which name, what fails if removed.
5. Run `bash check.sh` until all eight lines are PASS, then look for a weakness the checker cannot see (a single NAT, a one-zone load balancer, a missing egress filter).
6. Write three defence sentences: why there is no public IP on private instances, why object-store traffic does not use NAT, which single failure takes the shop down.
7. Run `bash cleanup.sh` after copying your diagram out.

Full steps, expected output, troubleshooting and cleanup are in `labs/LAB10_Draw_And_Defend_The_Brewbase_Network/README.md`.

## 9. Common mistakes and troubleshooting

| Mistake or symptom | Why it happens | What to do |
|---|---|---|
| Expecting A to reach C through B | Peering is not transitive | Peer A and C directly, or use a hub with transit routing |
| Peering "active" but no traffic | No routes or no firewall rules were added | Add the CIDR route on both sides and allow the traffic |
| Peering or VPN refused | Overlapping CIDR ranges | Renumber; keep one plan for all networks |
| A hub that forwards everything everywhere | Default transit routing | Separate route tables per attachment; allow only intended flows |
| Using one VPN tunnel for production | No redundancy | Use both tunnels, and a second path |
| Private endpoint exists but traffic still uses NAT | The service name still resolves to the public address | Attach the private DNS zone to the network; test with `nslookup` from an instance |
| Object store open to the internet "as well" | The private endpoint was added but the public path was never closed | Restrict the service so it accepts only the endpoint |
| Health check on `/` that always returns 200 | It tests the web server, not its dependencies | Use a readiness endpoint that checks the dependencies |
| Load balancer in one zone | Placed in one subnet | Place it in every zone it serves |
| Backend sees only the balancer's address | TLS terminated and the client IP not forwarded | Read `X-Forwarded-For` (or the PROXY protocol on a layer 4 balancer) |
| Internal names resolve on the internet | Private records put in a public zone | Keep internal names in a private zone |
| The office cannot resolve cloud private names | No resolver forwarding | Add an inbound resolver endpoint and a forwarding rule |

**Lab troubleshooting**

| Symptom | Cause | Fix |
|---|---|---|
| `FAIL invalid CIDR` | Host bits set (for example 10.30.1.5/24) | Use the network address (10.30.1.0/24) |
| `FAIL ... overlaps` | Two subnets share addresses, or a subnet lies outside a VPC-labelled subgraph | Recompute with the L08 plan or `ipaddress` |
| `FAIL no load balancer receiving an arrow from the internet` | The arrow starts from a node whose label has no `internet`, `customers` or `users` | Rename the customers node |
| Mermaid preview shows an error | A label has parentheses or a colon without quotes | Wrap every label in double quotes |
| Checker misses a node | Unknown node syntax | Use `ID["label"]`, `ID(["label"])` or `ID[("label")]` |

## 10. Best practices

- **One address plan for the organisation**, checked by a script before any network is created.
- **Prefer a hub for more than a few networks**, and write routes per attachment so that spokes cannot reach each other unless intended.
- **VPN for the start, interconnect for volume, VPN as backup**, always with redundant tunnels.
- **Use private endpoints for managed services** where offered, attach their private DNS zones, and lock the service to the endpoint path.
- **Keep internal names in private zones**; use split horizon on purpose, forward DNS for hybrid setups.
- **Public traffic enters through a load balancer** across at least two zones; instances have no public addresses.
- **Choose layer 7 for HTTP and layer 4 for the rest**; terminate TLS at the layer 7 balancer with a managed certificate.
- **Health checks test readiness**, with sensible intervals and thresholds.
- **Put static content behind a CDN** with the origin locked to the CDN.
- **Document each path** with route, rule, name and failure effect; review the design with a checklist.

## 11. Knowledge check

Answers are in `exercises/L10_answers.md`.

1. **(Multiple choice)** Network A is peered with B and B with C. Which statement is true? (a) A can reach C through B (b) A cannot reach C unless A and C are connected another way (c) A can reach C if B has a firewall (d) Peering is transitive for private addresses
2. **(Multiple choice)** Which connection takes weeks to set up, has predictable latency and is not encrypted by default? (a) Peering (b) Site-to-site VPN (c) Dedicated interconnect (d) Internet gateway
3. **(Calculation)** How many peering links do 6 networks need for a full mesh, and how many attachments does a hub design need? What do you gain and lose with the hub?
4. **(Conceptual)** Explain what a private endpoint creates and how it differs from a service endpoint or gateway-style endpoint. Which one lets you lock the service to your network?
5. **(Scenario)** A private endpoint for object storage exists, yet NAT charges stay the same. Give the most likely cause and the check that proves it.
6. **(Conceptual)** A web application needs routing by path (`/api` and `/`), TLS certificates and a WAF. A second service needs a fixed IP and a custom TCP protocol. Which load balancer type for each, and why?
7. **(Scenario)** Your health check requests `/` and customers still see errors from "healthy" instances. Explain and give the fix.
8. **(Practical)** Write the DNS design for Brewbase in a table: zones (public and private), three records, which clients see each, and one hybrid forwarding rule.

## 12. Practical assignment

**Assignment: connect Brewbase to the office and a partner, and review the design.**

The office (`192.168.0.0/16`) must reach `admin.prod.internal` (an admin page served from the app tier); a partner's network (`172.20.0.0/16`, outside Brewbase's control) needs access to one API on `orders-api`.

1. Extend your LAB10 diagram (or write a new Mermaid flowchart) with a hub, a site-to-site VPN to the office, and a private-link style endpoint service for the partner (a private endpoint on the partner's side, so they never see your whole network). Do not peer the partner's network with production.
2. Write a route table for the hub and for production listing destination and target for the office, the partner and staging, with staging deliberately unreachable.
3. Add the DNS design: the zone that holds `admin.prod.internal`, the forwarding rule the office needs, and who can resolve what.
4. Run `review_diagram.py` on the diagram, then write a one-page review noting three weaknesses the checker cannot see.

**Acceptance criteria (testable):**

- The diagram passes `check.sh` (no overlaps, no public database, DNS, egress, load balancer) and contains the words `VPN`, `hub` and `endpoint`.
- The route tables show `192.168.0.0/16` pointing at the VPN or hub attachment, no route to the partner's whole network, and no route from production to staging.
- The DNS design names the private zone, an inbound resolver endpoint for the office, and a forwarding rule.
- The review names at least three weaknesses (examples: one VPN tunnel, one NAT gateway, hub as a single point of failure) and a fix for each.
- No range in the diagram overlaps `192.168.0.0/16`, `172.20.0.0/16` or any Brewbase block.

Hints are in `exercises/L10_hints.md`; the reference solution is in `exercises/L10_solution.md`.

## 13. Lesson summary

- Peering links two networks privately and directly, needs non-overlapping CIDRs and routes on both sides, and is **not transitive**.
- A hub-and-spoke design reduces links from N x (N - 1) / 2 to N, centralises shared services and inspection, and lets you control which spokes may talk.
- A site-to-site VPN is quick, encrypted and limited; a dedicated interconnect takes weeks, is steady and costly, and may need extra encryption; combine them with redundancy.
- A private endpoint gives a managed service a private address in your subnet, so traffic needs no NAT or internet and the service can be locked to that path; service and gateway endpoints change the path but not the public address.
- Public zones serve customers; private zones hold internal names; split horizon returns different answers inside and outside; forwarding connects cloud and office DNS.
- Layer 4 load balancers move connections fast for any protocol; layer 7 balancers understand HTTP, terminate TLS and route by host and path; both need health checks and a multi-zone scope.
- A CDN in front of static content offloads the origin.
- Document each path with route, rule, name and failure effect, and review the whole design with a checklist.

## 14. Further learning

Optional. This lesson is complete without these.

- [Cloudflare Learning Center](https://www.cloudflare.com/learning/) (Cloudflare): plain-language articles on DNS, CDNs, load balancing and VPNs.
- [AWS Well-Architected Framework](https://docs.aws.amazon.com/wellarchitected/latest/framework/welcome.html) (Amazon Web Services): reliability and security pillars cover network design and connectivity.
- [Google Cloud Architecture Center](https://docs.cloud.google.com/architecture) (Google Cloud): hybrid connectivity, hub-and-spoke and private service access reference architectures.
