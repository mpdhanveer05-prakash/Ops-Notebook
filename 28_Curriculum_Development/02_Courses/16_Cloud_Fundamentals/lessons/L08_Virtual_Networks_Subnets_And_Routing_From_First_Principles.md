---
id: C16-L08
course: C16
module: C16-M3
title: Virtual networks, subnets and routing from first principles
level: intermediate
type: hands-on
estimated_minutes: 150
prerequisites: [C16-L05, C04-L24]
environment: local-vm
cost: "Free (an Ubuntu 24.04 VM with network namespaces; no cloud account needed)"
tools: ["Ubuntu 24.04 VM with sudo (iproute2, nftables, curl, Python 3)", "Python 3.10+ for the CIDR checker (any OS)", "Bash"]
diagrams: [C16-D06, C16-D07]
labs: [C16-LAB08]
deprecations: []
status: draft
last_reviewed: 2026-11-13
validated_on: null
---

# Virtual networks, subnets and routing from first principles

## 1. Lesson introduction

Brewbase's first cloud VM from the last lessons answers a browser. Now the owner wants a database and an API that must not be reachable from the internet, a web tier that must, and the API to call an outside payment service. In the back office this was a switch, a router, a firewall and a rack of cables. In the cloud there are none of these, yet the same questions return: which machines can talk to which, how does traffic leave, and what stops the world reaching the database?

The cloud answers with a **virtual network**: software that behaves like a private data-centre network that belongs only to you. Many learners treat it as a set of console wizards ("create VPC, next, next") and then cannot explain why a "private" subnet cannot download updates, or why a "public" subnet is not reachable. This lesson takes the network apart to its three real ingredients: **address ranges**, **route tables** and **gateways**. You will plan the address space for three environments, predict where a packet goes by reading a route table, and then **build a miniature version** with Linux network namespaces so that nothing about it stays magic.

**The problem this lesson solves:** a network that was drawn without a plan breaks later: overlapping ranges that cannot be connected, subnets too small to grow, a database accidentally on a route to the internet, and an outbound-only server that nobody can explain. Understanding routes and gateways first makes every later network topic (firewalls, peering, load balancers) a small step.

## 2. Prerequisites

- [C16-L05](L05_Cloud_Virtual_Machines_And_Cloud_Init_Bootstrapping.md): VMs, and the Ubuntu 24.04 VM you will use for the lab.
- C04-L24 (Linux network tools and namespaces) and C04-L05 (subnetting and CIDR). A refresher follows in section 4.9.
- Comfort with `ip addr`, `ip route` and `curl`.

**Self-check:**

1. How many addresses are in a /24 and how many are usable on a classic LAN? (256; 254 after the network and broadcast addresses.)
2. What does `ip route` print for a default route? (`default via GATEWAY dev INTERFACE`.)
3. What does NAT change in a packet? (The source address and port when going out; the destination when the reply returns.)

## 3. Learning objectives

By the end of this lesson you will be able to:

1. Design a non-overlapping CIDR plan for three environments across three zones with room to grow.
2. Explain how a route table, an internet gateway and a NAT device make a subnet public or private.
3. Build a two-subnet virtual network with a router and NAT using Linux network namespaces.
4. Predict the path a packet takes from a private subnet to the internet and back.

## 4. Conceptual explanation

### 4.1 A virtual network is an isolated, software-defined address space

A **virtual network** (called a VPC on AWS and Google Cloud, a VNet on Azure) is a private address space inside one region of one provider account. Everything in it is software: the provider's hypervisors and network fabric deliver packets between your VMs as if there were switches and routers, and nobody outside your account can see or reach the space unless you build a path. Inside it you carve **subnets**, which are address ranges for groups of resources. Two networks may use the same private addresses without conflict *as long as they never need to connect*, which is the seed of the overlap problem in section 4.2.

What the provider gives you, you should be able to name:

| Piece | What it does | Real-world analogue |
|---|---|---|
| Address range (CIDR block) | The set of private IPv4 addresses you may use | Your office's IP plan |
| Subnet | A slice of the range, placed in a zone or region | A VLAN or floor |
| Route table | Rules that say where packets for each destination go | The router's table |
| Internet gateway | A door that connects the network to the public internet | The router's uplink |
| NAT gateway | A device that lets private machines start outbound connections with a shared public address | The office router doing NAT |
| Firewall rules | Allow or deny by port, protocol and source (next lesson) | The firewall |

### 4.2 CIDR planning: environments, zones, growth and overlap

You choose the address plan once, at the beginning, and you pay for mistakes later, because **an address range usually cannot be changed on a live network without rebuilding** (some providers let you add ranges; shrinking or moving is hard). Plan with three rules.

**Rule 1: private ranges only.** Use the private IPv4 blocks of RFC 1918: `10.0.0.0/8`, `172.16.0.0/12` and `192.168.0.0/16`. The `10.0.0.0/8` block is the largest and the usual choice.

**Rule 2: never overlap anything you may connect to.** Two networks with overlapping ranges cannot be peered or joined by VPN, because a router cannot tell which `10.0.5.7` you mean. The ranges you may need to connect to are: your other environments, other teams' networks, the office (`192.168.0.0/16` in Brewbase's case), a partner, and other clouds (C16-L10, C20). Keep a single plan document for the whole organisation.

**Rule 3: leave room.** A /16 has 65,536 addresses; allocate from the low end, use less than half, and keep the rest free. Cloud networks grow in surprising directions: containers and managed services take addresses from your subnets too.

The Brewbase plan used throughout this course (and checked by a script in the lab) gives each environment its own /16 inside `10.0.0.0/8`, and each zone three subnets:

| Environment | Block | Public subnets (/24 per zone) | App subnets (/22 per zone) | Data subnets (/24 per zone) |
|---|---|---|---|---|
| dev | `10.10.0.0/16` | `10.10.0.0/24`, `.1.0/24`, `.2.0/24` | `10.10.16.0/22`, `.20.0/22`, `.24.0/22` | `10.10.32.0/24`, `.33.0/24`, `.34.0/24` |
| staging | `10.20.0.0/16` | same offsets | same offsets | same offsets |
| prod | `10.30.0.0/16` | `10.30.0.0/24`, `.1.0/24`, `.2.0/24` | `10.30.16.0/22`, `.20.0/22`, `.24.0/22` | `10.30.32.0/24`, `.33.0/24`, `.34.0/24` |

The offsets are identical in every environment, so a human can read `10.30.16.10` as "production, the first zone's app tier" without a lookup. The plan deliberately avoids `10.0.0.0/16` and `192.168.0.0/16` (the pretend office networks). Compute how much of production is used: nine subnets use 3 x 256 + 3 x 1,024 + 3 x 256 = 4,608 addresses out of 65,536, about 7 percent. That is generous growth room; a smaller block (a /20 for a small shop) saves space in the larger organisation plan, so choose a size on purpose.

### 4.3 Reserved addresses per subnet

Not every address in a subnet is usable, because the provider uses a few. Typical rules (check the current documentation for your provider, because they differ and can change): AWS and Azure reserve **five** addresses in each subnet (on AWS: the network address, the router, the DNS service, one held for future use, and the broadcast address; the exact roles differ by provider); Google Cloud reserves **four** in a subnet's primary range. So a /24 has 256 - 5 = **251** usable addresses on AWS, a /22 has 1,024 - 5 = **1,019**, and a /28 has 16 - 5 = **11**. The smallest subnet AWS allows is /28 for that reason: very small subnets are mostly overhead. The lab's checker enforces "no smaller than /28".

### 4.4 Route tables and longest-prefix match

A **route table** is an ordered idea but an unordered list: a set of rows, each with a **destination** (a CIDR) and a **target** (where to send the packet). For each packet, the router picks the row whose destination **contains the packet's destination address** and has the **longest prefix** (the most specific match). That rule is the **longest-prefix match**, and it is the whole algorithm.

Every route table starts with a **local route**: destination = the network's whole CIDR (for example `10.30.0.0/16`), target = `local`. It means "inside the network, deliver directly." You cannot delete it. Everything else you add on purpose.

A tiny example for production:

| Destination | Target | Meaning |
|---|---|---|
| `10.30.0.0/16` | local | Any address inside the network is delivered inside |
| `0.0.0.0/0` | internet gateway | Everything else goes out to the internet |

A packet to `10.30.16.10` matches both rows (`0.0.0.0/0` matches everything), but `/16` is longer than `/0`, so it stays local. A packet to `203.0.113.50` matches only the default route, so it goes to the internet gateway. If no row matches, the packet is dropped; that is how a subnet with no default route is isolated.

### 4.5 Public and private subnets are defined by routes, not by names

Cloud consoles show "public subnet" and "private subnet", and tutorials give them such names, but the cloud does not read names. A subnet is **public** when:

1. its route table has a default route (`0.0.0.0/0`) to an **internet gateway**, **and**
2. the resource has a **public IP address** (the internet gateway translates between the instance's private address and its public address), **and**
3. the firewall rules (next lesson) allow the traffic.

A subnet is **private** when it has no route to an internet gateway. A private subnet may still reach the internet **outbound only** through a NAT device, if its route table sends `0.0.0.0/0` to one. Brewbase uses three layers:

| Subnet | Default route | Result |
|---|---|---|
| Public (web, load balancer) | `0.0.0.0/0` to the internet gateway | Reachable from the internet where firewall rules allow it |
| Private app (`orders-api`) | `0.0.0.0/0` to a NAT gateway | Can download updates and call the payment service; cannot be reached from the internet |
| Private data (PostgreSQL) | none | Cannot reach the internet at all; reachable only from inside the network |

Notice what makes the difference: one row in a route table. That is why "my private subnet can reach the internet" is a route question, and why a subnet named `private-1` whose route table points to the internet gateway is public in every way that matters.

### 4.6 Internet gateway, NAT gateway and NAT instance

An **internet gateway** is a provider-managed, highly available door between your network and the internet. It does one-to-one translation between an instance's private address and the public address assigned to it, in both directions, so a public instance can accept connections started from outside. It has no hourly charge on the main providers (you pay for the public address and for data transfer; check the pricing page).

A **NAT gateway** solves the opposite need: private instances that must *start* connections to the internet (software updates, a payment API) but must never *accept* connections from it. It sits in a public subnet, has its own public address, and rewrites the source address of outbound packets to that address. It remembers each translation (its **state table**), so the reply can be rewritten back and delivered to the right private instance. A packet from outside with no matching entry has nowhere to go and is dropped, so the private host stays unreachable. Provider-managed NAT gateways usually cost an **hourly fee while they exist plus a charge per GB processed**, so they are a frequent source of surprise bills (C16-L25). Names differ by provider: NAT gateway on AWS and Azure, Cloud NAT on Google Cloud, and check each for zone and scaling behaviour.

A **NAT instance** is the do-it-yourself version: a VM that you configure to forward and masquerade packets (exactly what the router namespace does in the lab), with the source/destination check disabled where the provider has one. It is cheaper for very small workloads and teaches the mechanism, but you patch it, size it, and it is a single point of failure unless you build redundancy. Prefer the managed NAT gateway for production, and know that it is the same idea.

| | Internet gateway | NAT gateway | NAT instance |
|---|---|---|---|
| Direction | Both (inbound allowed if rules and a public address permit) | Outbound-started only | Outbound-started only |
| Who runs it | Provider | Provider | You |
| Typical charge | Public address and data transfer | Hourly plus per GB processed | VM cost plus data transfer |
| Resilience | Provider-managed, highly available | Usually zonal: one per zone for zone resilience (check provider) | Single VM unless you build more |

### 4.7 Public IPv4 scarcity and its cost; IPv6, dual stack and egress-only

The public IPv4 address space is exhausted, so addresses have a price. Since 2024 AWS charges per hour for every public IPv4 address, whether or not it is attached to a running instance; other providers also charge for reserved addresses or for addresses on idle resources (check current pricing). Design consequences: put **few** public addresses on the network (a load balancer, a NAT gateway), keep instances private, and delete unused reserved addresses.

**IPv6** removes the scarcity: every instance can have a globally unique address from a large block that the provider assigns. Two points matter for design:

- **Dual stack** means the network and the instances have both IPv4 and IPv6. Clients on either family can reach a dual-stack load balancer. Dual stack is the usual approach for public services today; an IPv6-only network is an option for internal services where all dependencies support it.
- **Everything in IPv6 is directly routable**, so there is no NAT. "Private" therefore comes from routes and firewalls, not from address hiding. To give private instances outbound-only IPv6 access, providers offer an **egress-only** path (for example the egress-only internet gateway on AWS; the other providers use firewall rules and routes for the same effect, so check their current documentation). The same rule holds as in IPv4: one route and one firewall policy decide the direction.

### 4.8 Zonal and regional subnets

Providers differ in how subnets relate to availability zones (check current documentation, because designs evolve). On **AWS**, a VPC spans a region and each **subnet lives in exactly one zone**, so a three-zone design has at least three subnets per tier (as in the plan above). On **Google Cloud**, a VPC network is global and a **subnet is regional**, spanning all zones of its region, so one app subnet can hold instances in every zone. **Azure** VNets are regional, subnets are not tied to a zone, and you choose the zone when you create each zonal resource such as a VM. The practical effect for planning: with zonal subnets the zone is visible in the address (one block per zone per tier, which makes failure-domain routing and per-zone NAT easy to reason about); with regional subnets you plan fewer, larger blocks. The course uses zonal subnets in its examples because the lab and plan exercises show them most clearly.

### 4.9 Subnetting refresher (owned by C04)

The mechanics are in C04-L05; here are the facts this lesson relies on.

- A /N prefix leaves 32 - N host bits, so a subnet has 2^(32-N) addresses: /16 has 65,536, /22 has 1,024, /24 has 256, /28 has 16.
- Subnet boundaries are multiples of the subnet size. A /22 can start at `10.30.16.0`, `10.30.20.0`, `10.30.24.0` (every fourth third-octet value) but **not** at `10.30.18.0`, which has host bits set. The lab checker rejects that.
- Two networks overlap if one contains an address of the other. Python's `ipaddress` module will tell you: `ipaddress.ip_network("10.30.16.0/22").overlaps(ipaddress.ip_network("10.30.20.0/22"))` is `False`.

## 5. Architecture and working principles

### 5.1 The three-tier network

Diagram C16-D06 puts the pieces together for production.

```mermaid
%% C16-D06 Three-tier virtual network with public and private subnets
%% Used in: C16-L08. Alt text: A virtual network 10.30.0.0/16 holds a public subnet with web, a private subnet with orders-api and a private data subnet with PostgreSQL; an internet gateway connects only the public route table to the internet, a NAT gateway in the public subnet gives the private subnets outbound-only access, and the data subnet has no route to the internet at all.
flowchart TB
    NET(["Internet"])
    IGW["Internet gateway"]
    subgraph VPC["Virtual network 10.30.0.0/16 (local route: 10.30.0.0/16 stays inside)"]
        subgraph PUB["Public subnet 10.30.0.0/24 - route table: 0.0.0.0/0 to internet gateway"]
            WEB["web (public IP)"]
            NAT["NAT gateway (public IP)"]
        end
        subgraph APP["Private app subnet 10.30.16.0/22 - route table: 0.0.0.0/0 to NAT"]
            API["orders-api (no public IP)"]
        end
        subgraph DATA["Private data subnet 10.30.32.0/24 - route table: local route only"]
            DB[("PostgreSQL (no route to the internet)")]
        end
    end
    NET <--> IGW
    IGW <--> WEB
    WEB --> API
    API --> DB
    API -->|"outbound only"| NAT
    NAT --> IGW
```

*Figure 6. Three-tier virtual network with public and private subnets (C16-D06). The route tables, not the names, decide what is public.*

How to read it:

1. Customers on the internet reach the **internet gateway**, which is the only door in.
2. The **public** route table sends `0.0.0.0/0` to the internet gateway; `web` and the NAT gateway live here.
3. `web` talks to `orders-api` inside the network by the local route.
4. The **private app** route table sends `0.0.0.0/0` to the NAT gateway, so `orders-api` can reach the outside, but nothing outside can start a connection to it.
5. `orders-api` reaches **PostgreSQL** in the data subnet by the local route.
6. The **data** subnet has only the local route: there is no path to or from the internet.

*Alt text: a 10.30.0.0/16 network with a public subnet (web), a private app subnet (orders-api) and a private data subnet (PostgreSQL); an internet gateway serves only the public subnet, a NAT gateway gives the app subnet outbound-only access, and the data subnet has no internet route.*

### 5.2 A packet through NAT

Diagram C16-D07 follows one outbound request from `orders-api` to an external payment service and its reply.

```mermaid
%% C16-D07 Packet path from private subnet through NAT
%% Used in: C16-L08. Alt text: A request from orders-api at 10.30.16.10 to an external service at 203.0.113.50 follows the private route table to the NAT gateway, which rewrites the source address to its own public address and records the mapping, sends it through the internet gateway to the service, and translates the reply back to the private address using the stored mapping.
sequenceDiagram
    autonumber
    participant A as orders-api 10.30.16.10 (private subnet)
    participant R as Private route table
    participant N as NAT gateway (private 10.30.0.5, public 198.51.100.7)
    participant G as Internet gateway
    participant S as External service 203.0.113.50
    A->>R: Packet src 10.30.16.10:41022 dst 203.0.113.50:443
    R->>N: Longest match is 0.0.0.0/0, next hop NAT gateway
    N->>N: Rewrite src to 198.51.100.7:50001, store mapping 10.30.16.10:41022 <-> 198.51.100.7:50001
    N->>G: Packet src 198.51.100.7:50001 dst 203.0.113.50:443
    G->>S: Forwarded to the internet
    S-->>G: Reply src 203.0.113.50:443 dst 198.51.100.7:50001
    G-->>N: Delivered to the NAT public address
    N->>N: Look up mapping, rewrite dst to 10.30.16.10:41022
    N-->>A: Reply src 203.0.113.50:443 dst 10.30.16.10:41022
    Note over S,N: An unsolicited packet to 198.51.100.7:50001 with no mapping is dropped, so the private host is not reachable from outside
```

*Figure 7. Packet path from a private subnet through NAT (C16-D07). The mapping table is what lets the reply find its way back and what blocks unsolicited traffic.*

How to read it:

1. `orders-api` (10.30.16.10, source port 41022) sends a packet to 203.0.113.50 port 443.
2. The private route table's longest match is `0.0.0.0/0`, whose target is the NAT gateway.
3. The NAT gateway rewrites the source to its public address and a port (198.51.100.7:50001) and stores the pair in its table.
4. It forwards the packet to the internet gateway, which sends it on.
5. The service replies to 198.51.100.7:50001.
6. The reply reaches the NAT gateway, which looks up the mapping, rewrites the destination back to 10.30.16.10:41022 and delivers it.
7. A packet that arrives at 198.51.100.7:50001 with no stored mapping is dropped: this is why outbound-only works.

The addresses 198.51.100.0/24 and 203.0.113.0/24 are documentation ranges (RFC 5737), used here so no real address is implied.

*Alt text: a request from orders-api goes to the NAT gateway by the default route, the gateway rewrites the source to its public address and remembers the mapping, the internet gateway forwards it, and the reply is translated back using that mapping.*

### 5.3 What the lab builds

In the lab the **router namespace** plays the provider's router, internet gateway and NAT gateway at once, and the **host** plays the internet. A namespace is a separate copy of the network stack (its own interfaces, routes and firewall) on one Linux kernel, joined to others by **veth pairs**, which are virtual cables with two ends. That is why the exercise builds the cloud's ideas from Linux parts: `web` has a default route to the router; `app` has a default route to the router, whose uplink applies masquerade for the app subnet only; and the host receives a route to the web subnet only, so it cannot reach `app`.

```text
host "internet" 198.51.100.1/30 --[h-up|r-up]-- c16-rtr 198.51.100.2/30
                                                 |-- r-web 10.10.1.1/24 -- c16-web 10.10.1.10  (public)
                                                 `-- r-app 10.10.2.1/24 -- c16-app 10.10.2.10  (private)
```

## 6. Real-world engineering examples

These are illustrative scenarios, not reports about named organisations.

- **The unpeerable network.** Two teams each pick `10.0.0.0/16` for their network because it is the example in the tutorial. A year later the company wants one team's services to call the other's database privately, and cannot, because the ranges overlap. The fix is to renumber one environment, which means rebuilding everything in it.
- **The "private" subnet that was public.** A subnet is named `private-db` but its route table has a default route to the internet gateway, because someone copied the public table. The database also gets a public address. The name never mattered; the route did, and a scan finds the open port in hours.
- **The private server that could not patch.** A new private subnet has no default route. Instances boot but `apt` times out. Adding a route to a NAT gateway fixes it; the review checklist for any new subnet now asks "what is the egress path?"
- **The NAT bill.** A nightly job in a private subnet downloads large files through a managed NAT gateway. The gateway's per-GB processing charge exceeds the VM price. Moving the downloads to a private path to the storage service removes the charge (C16-L10 shows how).

## 7. Technical demonstration

Commands marked **any** run anywhere with Python 3. Commands marked **VM** need an Ubuntu 24.04 VM with `sudo` (network namespaces exist only on Linux). Outputs marked *recorded* were produced on the author's machine (Windows Git Bash, CPython 3.13). Outputs marked *illustrative* are what you should expect on Ubuntu 24.04; the namespace commands were **not executed** by the authors because no Linux machine was available, so treat them as unverified until you run them.

### 7.1 Check a CIDR plan (any)

The lab ships `cidrcheck.py` and a sample plan with 3 environments, 3 zones and 3 tiers.

```bash
python3 cidrcheck.py cidr-plan.sample.csv
```

Output *recorded*:

```text
PASS plan is valid: 3 environments, 27 subnets, no overlaps, growth space kept
```

Now break it: give zone b of `dev` the same app block as zone a (`10.10.16.0/22`).

```text
FAIL dev: 10.10.16.0/22 overlaps 10.10.16.0/22
```

A subnet that is not aligned to its size is also caught (`10.10.18.0/22` has host bits set):

```text
FAIL bad CIDR in row {'env': 'dev', 'zone': 'b', 'role': 'app', 'cidr': '10.10.18.0/22'}: 10.10.18.0/22 has host bits set
```

### 7.2 Predict where a packet goes (any)

This 12-line script implements the longest-prefix match for the three Brewbase route tables.

```python
import ipaddress as ip
PUBLIC  = [("10.30.0.0/16", "local"), ("0.0.0.0/0", "igw")]
PRIVATE = [("10.30.0.0/16", "local"), ("0.0.0.0/0", "nat")]
DATA    = [("10.30.0.0/16", "local")]
def route(table, dst):
    d = ip.ip_address(dst)
    hits = [(ip.ip_network(p), t) for p, t in table if d in ip.ip_network(p)]
    return max(hits, key=lambda h: h[0].prefixlen)[1] if hits else "no route (dropped)"
for name, t in (("public", PUBLIC), ("private", PRIVATE), ("data", DATA)):
    print(f"{name:8} -> 10.30.16.10: {route(t, '10.30.16.10'):6}  -> 203.0.113.50: {route(t, '203.0.113.50')}")
```

Output *recorded*:

```text
public   -> 10.30.16.10: local   -> 203.0.113.50: igw
private  -> 10.30.16.10: local   -> 203.0.113.50: nat
data     -> 10.30.16.10: local   -> 203.0.113.50: no route (dropped)
```

Read the output as the whole design: inside the network everything is local; outward traffic goes to different places depending on the table; the data tier has no outward route.

### 7.3 Build the miniature VPC (VM, illustrative)

The lab scripts do the work in `netlab.sh`; here is the core, so you can see it is only Linux.

```bash
sudo ip netns add c16-web; sudo ip netns add c16-app; sudo ip netns add c16-rtr
sudo ip link add r-app type veth peer name a-eth          # a virtual cable
sudo ip link set r-app netns c16-rtr; sudo ip link set a-eth netns c16-app
sudo ip netns exec c16-rtr ip addr add 10.10.2.1/24 dev r-app
sudo ip netns exec c16-app ip addr add 10.10.2.10/24 dev a-eth
sudo ip netns exec c16-app ip route add default via 10.10.2.1
sudo ip netns exec c16-rtr sysctl -w net.ipv4.ip_forward=1
sudo ip netns exec c16-rtr nft add rule ip c16nat post oifname '"r-up"' ip saddr 10.10.2.0/24 masquerade
```

What each does: `ip netns add` creates an empty network stack; `ip link add ... type veth peer` creates two connected virtual interfaces; moving each end into a namespace plugs the cable in; the address gives each end an identity; `default via` is the route table row `0.0.0.0/0 -> router`; `ip_forward=1` lets the router namespace pass packets between its interfaces (routers forward, hosts do not); and `masquerade` is the NAT rule (rewrite the source to the outgoing interface's address). The `c16nat` table and its `post` chain must exist first; the README shows the full sequence.

### 7.4 Prove the three claims (VM, illustrative)

```bash
curl -s http://10.10.1.10:8080/                                          # host -> web: works
sudo ip netns exec c16-app curl -s http://198.51.100.1:8000/hello.txt   # app -> "internet": works
cat /tmp/c16-netlab/inet.log                                             # the client address the "internet" saw
curl -s --max-time 2 http://10.10.2.10:3000/healthz; echo "exit=$?"      # host -> app: fails
```

Expected: the Brewbase page; `hello from the internet`; a log line starting `198.51.100.2 - -` (the router's NAT address, not `10.10.2.10`); and `exit=28` (timeout) or `exit=7` (no route). The third line is the proof of NAT in action: the outside saw the translated address.

## 8. Hands-on lab

**Lab C16-LAB08: Build a miniature VPC with network namespaces** (about 150 minutes, `full` automation on Ubuntu 24.04 with `sudo`). Cost: free; no cloud account.

You will:

1. Run `setup.sh` (installs `iproute2`, `nftables`, `curl` and `python3` if missing and copies the tools to `~/c16-lab08`).
2. Predict the addresses and routes, then create the three namespaces and wire them with veth pairs (Steps 2 and 3).
3. Add default routes, enable forwarding and give the host a route to the public subnet only (Step 4).
4. Add the masquerade rule and the one firewall rule that stops the "internet" starting connections into the private subnet (Step 5).
5. Start three tiny web servers and prove: the host reaches web; app reaches the internet only through NAT (the server log shows the router address); the host cannot reach app (Step 6).
6. Write a CIDR plan for dev, staging and prod and pass the checker (Step 7).
7. Run `bash check.sh` (ten network checks plus the plan check) and `bash cleanup.sh`.

You may type every command by hand (recommended) or run `sudo bash ~/c16-lab08/netlab.sh up` to get the finished network and then read the script. Full steps, expected output, troubleshooting and cleanup are in `labs/LAB08_Build_A_Miniature_VPC_With_Network_Namespaces/README.md`.

**Optional browser practice:** the course site offers a subnet drill (`DRILL-SUBNET`) for planning CIDR ranges across zones; it is not required for the lab.

**Authoring note:** the namespace scripts were syntax-checked and the CIDR checker was run, but the namespace parts have not been executed by the authors. If a command behaves differently on your VM, treat it as a finding and report it.

## 9. Common mistakes and troubleshooting

| Mistake or symptom | Why it happens | What to do |
|---|---|---|
| Using the same `10.0.0.0/16` in every network | It is the default in tutorials | Keep one plan for all networks; give each environment its own block |
| Choosing a subnet too small | Reserved addresses and growth are forgotten | Subtract five (or four); leave room; never below /28 |
| Believing the subnet name decides public or private | Console labels look authoritative | Read the route table and the instance's public address |
| A private instance cannot `apt update` or call an API | No default route to a NAT device | Check the route table; add a NAT gateway or a private path |
| A "private" instance is reachable from the internet | Its table routes to the internet gateway and it has a public address | Remove the route or the address; verify with a scan from outside |
| Putting the NAT gateway in a private subnet | It needs an internet gateway route itself | The NAT gateway goes in a public subnet |
| One NAT gateway for three zones | A zone failure takes out egress for the others, and traffic crosses zones | One per zone for production; weigh the hourly cost |
| Forgetting `ip_forward` in the router | A host does not forward by default | `sysctl net.ipv4.ip_forward` must be `1` in the router |
| Overlapping ranges noticed only when peering | No central plan | Check the plan with a script before creating anything |
| Using an old tutorial's "default VPC" settings | Defaults are for convenience, not for production | Create your own network with your own plan |

**Lab troubleshooting**

| Symptom | Cause | Fix |
|---|---|---|
| `RTNETLINK answers: File exists` | You re-ran a step | `sudo bash netlab.sh down`, then restart |
| Host cannot reach web | No host route, or a host firewall (`ufw`) drops traffic on `h-up` | `ip route get 10.10.1.10`; `sudo ufw status` |
| App cannot reach the internet service | Forwarding off or masquerade missing | `sudo ip netns exec c16-rtr sysctl net.ipv4.ip_forward`; `... nft list ruleset` |
| `Cannot open network namespace` | It does not exist (yet or any more) | `ip netns list` |

## 10. Best practices

- **Plan addresses before creating anything**, on paper and with a checker, for every environment and every network you may connect.
- **Use RFC 1918 ranges and avoid the obvious defaults** (`10.0.0.0/16`, `192.168.0.0/16`, `172.17.0.0/16` used by Docker).
- **Keep identical offsets across environments** so addresses are readable.
- **Size subnets for growth** and remember the reserved addresses and the addresses managed services consume.
- **Decide public or private by routes** and verify by testing from outside.
- **Give the data tier no internet route at all**; give application tiers outbound-only access through NAT.
- **Define the egress path for every new subnet** before launching anything into it.
- **Use a NAT gateway per zone in production**, and know its per-GB charge.
- **Minimise public addresses**; delete unused ones.
- **Make IPv6 a deliberate choice** (dual stack for public services, egress-only for private ones).

## 11. Knowledge check

Answers are in `exercises/L08_answers.md`.

1. **(Multiple choice)** What makes a subnet "public"? (a) its name (b) a route to an internet gateway plus a public address (c) being the first subnet created (d) having a /24 mask
2. **(Multiple choice)** A route table has `10.30.0.0/16 local` and `0.0.0.0/0 nat`. Where does a packet to `10.30.16.10` go? (a) NAT (b) local (c) dropped (d) the internet gateway
3. **(Calculation)** How many usable addresses does a /24 subnet have on a provider that reserves five? A /22? A /28?
4. **(Calculation)** Is `10.30.18.0/22` a valid subnet? If not, give the nearest valid /22 blocks below and above.
5. **(Conceptual)** Explain why a NAT gateway lets private instances start connections but blocks connections started from outside. Use the words "mapping" and "reply".
6. **(Scenario)** `orders-api` in a private subnet cannot download a package. List three checks in order, from the route table outward.
7. **(Scenario)** Two Brewbase networks both use `10.0.0.0/16` and the company wants to peer them. What is the problem, and what are two ways out?
8. **(Practical)** Write the namespace commands that create a namespace `c16-db`, give it `10.10.3.10/24` with a default route via `10.10.3.1`, and explain what else the router needs for it to work.

## 12. Practical assignment

**Assignment: the address plan and routing design for a second Brewbase region.**

Brewbase opens a second region for disaster recovery (C16-L21) and wants a **production-dr** environment that must be peerable with every other environment and the office (`192.168.0.0/16`), and with a possible acquired company that uses `10.40.0.0/16`.

1. Extend the lesson's CIDR plan (CSV with columns `env,zone,role,cidr`) with `prod-dr`: its own /16 that overlaps nothing, three zones, and public, app and data subnets per zone with the same offsets as production.
2. Run `cidrcheck.py` on the extended plan (also pass `--onprem 192.168.0.0/16 10.0.0.0/16 10.40.0.0/16`).
3. Write the three route tables for the `prod-dr` tiers in a table (destination, target) and say, for the packet destinations `10.50.16.10`, `203.0.113.50` and `192.168.4.4`, which row wins and why.
4. Explain in five sentences how a private app instance in `prod-dr` downloads a package, naming each device the packet passes.

**Acceptance criteria (testable):**

- `cidrcheck.py` prints a PASS line for your plan (4 environments) with the extra on-premises ranges.
- The `prod-dr` block does not overlap any existing block, the office, the acquired company or `10.0.0.0/16`.
- The route tables show a local route in every table, a default route to the internet gateway only in the public table, a default route to NAT in the app table and no default in the data table.
- The longest-prefix answers are correct and the reason names the prefix lengths.
- The explanation names the instance, the route table, the NAT gateway, the internet gateway and the reply path.

Hints are in `exercises/L08_hints.md`; the reference solution is in `exercises/L08_solution.md`.

## 13. Lesson summary

- A virtual network is an isolated, software-defined address space made of a CIDR block, subnets, route tables and gateways.
- Plan CIDR once: RFC 1918 ranges, one block per environment, identical offsets, no overlap with anything you may connect, and room to grow.
- Subtract the provider's reserved addresses (five on AWS and Azure, four on Google Cloud, check current documentation) when sizing subnets.
- Routing is a longest-prefix match over a table that starts with an unremovable local route; no match means the packet is dropped.
- Public and private are defined by routes (and public addresses), not by names.
- An internet gateway lets both directions; a NAT gateway or NAT instance lets private hosts start outbound connections only, by rewriting addresses and remembering the mapping.
- Public IPv4 addresses cost money; IPv6 removes the scarcity and relies on routes and firewalls for privacy.
- Zonal subnets (AWS) and regional subnets (Google Cloud, and Azure's regional subnets) change how many blocks you plan.
- You can build the whole idea with Linux namespaces, veth pairs, routes and one masquerade rule.

## 14. Further learning

Optional. This lesson is complete without these.

- [Tech Fundamentals (Adrian Cantrill)](https://learn.cantrill.io/p/tech-fundamentals) (Adrian Cantrill, learn.cantrill.io): free material on IP addressing, subnetting and NAT.
- [AWS Well-Architected Framework](https://docs.aws.amazon.com/wellarchitected/latest/framework/welcome.html) (Amazon Web Services): the reliability and security pillars discuss network segmentation and egress.
- [Cloudflare Learning Center](https://www.cloudflare.com/learning/) (Cloudflare): plain-language articles on IP addresses, NAT and the internet's routing basics.
