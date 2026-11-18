---
id: C04-L07
course: C04
module: C04-M3
title: Routing and the path a packet takes
level: beginner
type: mixed
estimated_minutes: 150
prerequisites: [C04-L05]
environment: local-vm
cost: "Free"
tools: ["Ubuntu Server 24.04 VM ubu1 with netlab (C04-L02)", "iproute2 (ip)", "sysctl", "traceroute", "mtr-tiny", "tcpdump", "Optional: FRRouting"]
diagrams: [C04-D08]
labs: [C04-LAB07]
browser: {runtime: linux-net, mode: practice}
deprecations: []
status: draft
last_reviewed: 2026-11-12
validated_on: null
---

# Routing and the path a packet takes

## 1. Lesson introduction

Brewbase has three networks: the head office (HQ), the data centre (DC) where the ordering system runs, and a shop. Each one works perfectly on its own. A till in the shop can reach the shop printer, an HQ laptop can reach the HQ file server. But the till cannot reach the orders API in the data centre, and the error it shows is not helpful: `Network is unreachable`, or worse, nothing at all, just a request that never returns.

Connecting separate networks is the job of **routing**. Every packet that leaves its own subnet is passed from router to router, and at each step one device makes one decision: "which way next?" When routing is right, nobody thinks about it. When it is wrong, the symptoms are some of the most confusing in networking:

- "I can ping the server from the router, but not from my laptop."
- "Ping works from HQ to the shop, but not from the shop to HQ." (It almost never really works in only one direction; section 4.6 explains what is going on.)
- "traceroute shows three stars and then nothing."

**The problem this lesson solves:** you will learn exactly how a router picks a path for each packet, build a three-network routed topology from Linux namespaces, add the static routes it needs in *both* directions, and read `traceroute` output to see the path for yourself. You will also see how large networks and the internet itself replace hand-written routes with routing protocols, and why a mistake in one of those protocols can take a global service offline.

## 2. Prerequisites

- **C04-L05 Designing an address plan with VLSM.** You can tell whether an address is inside a prefix and work with prefixes from /16 to /30.
- **C04-L04** (deciding whether a destination is on the local subnet or must go to the gateway) and **C04-L03** (ARP and switching).
- **C04-L02**: netlab, `ip netns`, `ip -n`.

**Self-check:**
1. Host 10.7.1.10/24 wants to send to 10.7.1.99 and to 10.7.3.10. Which of these goes to the default gateway?
2. Is 10.7.3.200 inside 10.7.3.128/25?
3. What does ARP find, and is it used for a destination on another subnet?

If you hesitate, revisit C04-L04 section 4 and C04-L03 before continuing.

## 3. Learning objectives

After this lesson you will be able to:

1. **Explain** how a router chooses a route using longest-prefix match, metrics and the default route.
2. **Build** a three-subnet routed topology with a Linux router and static routes, including the return path.
3. **Explain** how TTL and ICMP time-exceeded make traceroute work, and **interpret** its output.
4. **Compare** static routing with dynamic routing protocols (OSPF inside an organisation, BGP between organisations).

## 4. Conceptual explanation

### 4.1 What a router does

A **router** is any device that receives IP packets on one interface and sends them out of another, towards their destination. Dedicated hardware routers exist, but so do Linux servers, firewalls, cloud "virtual routers" and the home box from your internet provider. In this course the routers are Linux network namespaces.

Routing happens **one hop at a time**. No router knows the whole path. Each router only answers one question for each packet: *"Given this destination address, which neighbour should get it next, and through which of my interfaces?"* The next router asks the same question again. A packet from the shop to the data centre might be handled by five routers, each making one independent decision.

Hosts route too. Your laptop has a small routing table that usually says only two things: "my own subnet is directly connected" and "everything else goes to the default gateway". The decision you practised in C04-L04, *same subnet or gateway?*, is a routing table lookup.

### 4.2 The routing table

Each router (and host) keeps a **routing table**: a list of **routes**, each saying "packets for this destination prefix should go to this next hop, out of this interface". On Linux you read it with `ip route` (IPv4) and `ip -6 route` (IPv6). Here is the table of router `r1` from this lesson's lab, once it is finished:

```text
10.7.1.0/24 dev eth1 proto kernel scope link src 10.7.1.1
10.7.2.0/24 dev eth2 proto kernel scope link src 10.7.2.1
10.7.3.0/24 via 10.7.12.2 dev eth0
10.7.12.0/30 dev eth0 proto kernel scope link src 10.7.12.1
```

Reading one line at a time:

| Field | Example | Meaning |
|---|---|---|
| Destination | `10.7.3.0/24` | The prefix this route covers. `default` means `0.0.0.0/0` |
| Gateway (next hop) | `via 10.7.12.2` | The neighbouring router to hand the packet to. It must be on a directly connected subnet. No `via` means the destination is on the link itself |
| Interface | `dev eth0` | Which of this router's interfaces to send it out of |
| Metric | `metric 100` (when shown) | A cost used to choose between routes to the *same* prefix; lower wins |
| Protocol | `proto kernel`, `proto static`, `proto dhcp`, `proto ra`, `proto ospf`, `proto bgp` | Who added the route. Routes you add by hand with `ip route add` are recorded as `boot`, which `ip route` does not print |
| Scope | `scope link` | `link` means "directly reachable on this link, no gateway needed" |
| Preferred source | `src 10.7.1.1` | Which of this machine's addresses to use as the source for packets it originates on this route |

**Connected routes appear by themselves.** When you give an interface the address `10.7.1.1/24`, the kernel adds `10.7.1.0/24 dev eth1 proto kernel scope link`: anything in that subnet can be reached directly on that link. Every other route has to come from somewhere: typed by an administrator (**static** routes), learned from DHCP or router advertisements, or learned from a **routing protocol** (section 4.8).

### 4.3 Longest-prefix match and the default route

A destination address usually matches several routes at once, because prefixes nest inside each other. The rule that decides is **longest-prefix match**: *the route with the longest prefix (the most specific one) wins*. Consider this table on an imaginary core router:

| Route | Next hop | Interface |
|---|---|---|
| `0.0.0.0/0` (default) | 203.0.113.1 | eth0 |
| `10.7.0.0/16` | 10.7.12.2 | eth1 |
| `10.7.3.0/24` | 10.7.13.2 | eth2 |
| `10.7.3.128/25` | 10.7.14.2 | eth3 |

| Destination | Routes that match | Winner |
|---|---|---|
| 10.7.3.200 | /0, /16, /24, /25 | `10.7.3.128/25` via 10.7.14.2 |
| 10.7.3.5 | /0, /16, /24 (not /25: .5 is in the lower half) | `10.7.3.0/24` via 10.7.13.2 |
| 10.7.9.9 | /0, /16 | `10.7.0.0/16` via 10.7.12.2 |
| 198.51.100.7 | /0 only | default via 203.0.113.1 |

(Each of these was checked with Python's `ipaddress` module.) Longest-prefix match is why you can write one broad route and then carve out exceptions with more specific ones, and why summarised routes from C04-L05 work: a single `10.7.0.0/16` can stand for many /24s until a more specific route says otherwise.

**The default route** `0.0.0.0/0` (IPv6: `::/0`) has prefix length zero, so it matches *every* address and is chosen only when nothing more specific matches. It means "if I know nothing better, send it there". Hosts usually have nothing but connected routes and a default route. Routers at the edge of an organisation usually have a default route towards the internet provider. Routers in the core of the internet have no default at all: they carry a full table of roughly a million IPv4 prefixes (the count keeps growing) and must know where every one of them lives.

**If no route matches**, and there is no default, the router drops the packet and (normally) sends back an ICMP *destination unreachable* message, which is what you see as `Network is unreachable` when it happens on your own host.

**Ties and metrics.** If two routes have the *same* prefix, for example two default routes through two different internet links, the one with the lower **metric** wins, and the other becomes a backup. Routers that learn the same prefix from different sources (static, OSPF, BGP) also rank the sources themselves; vendors call this ranking administrative distance. Longest prefix always comes first: a /24 with a terrible metric beats a /16 with a perfect one.

**Asking Linux directly.** You never need to do the lookup by eye: `ip route get <address>` asks the kernel which route it would use.

```text
$ ip -n r1 route get 10.7.3.10
10.7.3.10 via 10.7.12.2 dev eth0 src 10.7.12.1 uid 0
    cache
```

### 4.4 What happens to a packet at each hop

Follow one ping from the HQ laptop `h1` (10.7.1.10) to the shop till `h3` (10.7.3.10) through routers `r1` and `r2`. The IP addresses inside the packet **never change** on this journey (NAT, in C04-L09, is the exception). What changes at every hop is the Ethernet frame around it and the TTL.

1. **On h1.** Destination 10.7.3.10 is not in 10.7.1.0/24, so the default route applies: next hop 10.7.1.1 (`r1`). `h1` uses ARP to find `r1`'s MAC address, then sends a frame: source MAC `h1`, destination MAC `r1 eth1`, inside it an IP packet from 10.7.1.10 to 10.7.3.10 with **TTL 64**.
2. **On r1.** The frame is addressed to `r1`, so it accepts it and removes the Ethernet header. The IP destination is not one of `r1`'s own addresses, so `r1` must forward it. It **decrements the TTL** to 63 (and recalculates the header checksum, because the header changed), looks up 10.7.3.10, finds `10.7.3.0/24 via 10.7.12.2 dev eth0`, uses ARP on `eth0` to find `r2`'s MAC, and sends a **new frame**: source MAC `r1 eth0`, destination MAC `r2 eth0`.
3. **On r2.** Same again: TTL 63 becomes 62, the lookup matches the connected route `10.7.3.0/24 dev eth1`, so the next hop is the destination itself. `r2` ARPs for 10.7.3.10 and delivers the frame to `h3`.
4. **On h3.** The packet is for `h3`. It builds an echo reply from 10.7.3.10 to 10.7.1.10 and the whole process runs **in reverse**, with its own independent lookups at `h3`, `r2` and `r1`.

Step 4 is the one beginners forget, and it is the subject of section 4.6.

### 4.5 IP forwarding on Linux

A Linux machine with two network interfaces is **not** a router by default. If a packet arrives that is addressed to someone else, the kernel quietly drops it. Forwarding is controlled by kernel settings (sysctls):

| Setting | Meaning |
|---|---|
| `net.ipv4.ip_forward = 1` | Forward IPv4 packets between interfaces (same as `net.ipv4.conf.all.forwarding`) |
| `net.ipv6.conf.all.forwarding = 1` | Forward IPv6 packets (and, as a side effect, stop accepting router advertisements unless `accept_ra = 2`) |

**Why is it off by default?** The internet's host requirements (RFC 1122) say a host must not act as a gateway unless configured to. A server that silently forwarded traffic between, say, a public network and a private management network would be a hole in the security design. Turning forwarding on is a deliberate decision that says "this machine is a router".

Change it at runtime with `sysctl -w`, check it with `sysctl`, and make it permanent by putting the line in a file under `/etc/sysctl.d/` (for example `/etc/sysctl.d/90-router.conf`) and running `sysctl --system`. Inside a network namespace each setting belongs to that namespace, so `ip netns exec r1 sysctl -w net.ipv4.ip_forward=1` turns `r1` into a router without touching the VM itself.

One trap: a new namespace may start with IPv4 forwarding **already on** if it is on in the VM itself (for example after Docker is installed, because Docker turns it on). Never assume the value; set it explicitly and check it.

When forwarding is off, the kernel drops packets not addressed to it without sending any ICMP message back, so the sender sees only a timeout. That silence is a clue in itself.

### 4.6 Return routes: why "ping works one way" is almost never true

A ping is two packets: an echo request there, and an echo reply back. A TCP connection needs packets in both directions from its first handshake. So **every working conversation needs a route in each direction**, and the two directions are looked up independently by every router on the way.

Imagine `r1` knows how to reach the shop (`10.7.3.0/24 via 10.7.12.2`) but `r2` has no route back to HQ. The ping from `h1` reaches `h3` perfectly. `h3` replies to 10.7.1.10, hands the reply to its gateway `r2`, and `r2` finds no matching route. The reply is dropped. From `h1`'s point of view, the ping "does not work". A tcpdump on `h3`, however, shows the request arriving and the reply leaving. That is the signature of a missing **return route**:

| Where you capture | What you see | Conclusion |
|---|---|---|
| On the destination host | Requests arrive, replies leave | The forward path works; the problem is on the way back |
| On a router in the middle | Requests pass, no replies come back | The return path breaks after this router |
| On the source host | Requests leave, nothing returns | Could be either direction; capture further along |

When people say "it works one way", they usually mean "connections started from A work, but connections started from B don't". That is rarely routing; it is usually a stateful firewall or NAT (C04-L09, C04-L10), which allows replies to connections started on one side only. A pure routing problem breaks both directions of a conversation.

**Fix return paths deliberately.** Each router needs routes for *every* remote network it must reply to. In small networks a default route on the edge routers (here: `r2` sends everything it does not know to `r1`) is the simplest return path. In larger ones a routing protocol keeps both directions in step.

### 4.7 TTL, ICMP time exceeded and traceroute

Every IPv4 packet carries a **Time To Live (TTL)** field (in IPv6 it is called **hop limit**). The sender sets it, commonly to 64 on Linux and macOS and 128 on Windows. Every router that forwards the packet decrements it by one. If a router decrements it to zero, it drops the packet and sends an **ICMP time exceeded** message back to the source, from its own address. TTL exists so that a packet caught in a routing loop (r1 sends to r2, r2 sends back to r1 ...) dies after a bounded number of hops instead of circulating forever.

**traceroute** turns this safety feature into a measuring tool:

1. Send probes with TTL 1. The first router decrements to 0, drops them, and replies "time exceeded" from its address. Now you know hop 1.
2. Send probes with TTL 2. They pass the first router and die at the second, which reveals itself.
3. Keep increasing the TTL until a probe reaches the destination, which answers differently (for UDP probes: ICMP *port unreachable*, because nothing listens on the high port used; for ICMP probes: an echo reply).

The Linux `traceroute` sends three UDP probes per hop to high ports starting at 33434 by default; `-I` uses ICMP echo instead and `-T` uses TCP SYN (useful when a firewall only lets web traffic through). Windows has `tracert`, which uses ICMP.

```text
traceroute to 10.7.3.10 (10.7.3.10), 30 hops max, 60 byte packets
 1  10.7.1.1  0.071 ms  0.020 ms  0.017 ms
 2  10.7.12.2  0.045 ms  0.028 ms  0.026 ms
 3  10.7.3.10  0.061 ms  0.039 ms  0.035 ms
```

**How to read it:**

- Each line is a hop: the address of the router that sent time exceeded, then the round-trip time of each of the three probes.
- The address shown is the router's interface that *sent the ICMP message*, normally the one facing you. Hop 2 shows `r2`'s address on the transit link, 10.7.12.2, not its shop-side address.
- `* * *` means no reply arrived within the timeout for that hop. It may be a router configured not to send ICMP or rate-limiting it (common on the internet, and harmless if later hops answer), or the point where packets really are dropped (if every later hop is also `* * *`).
- traceroute shows the **forward** path only. The replies may come back a different way; the return path can be seen only by running traceroute from the other end.
- `!H`, `!N` or `!X` after a time mean host unreachable, network unreachable or administratively prohibited (a firewall said no).

**mtr** combines ping and traceroute: it sends probes continuously and shows loss and latency per hop. `mtr -n -r -c 10 <destination>` runs ten rounds and prints a report, which is the form you paste into a ticket. Loss that appears at one hop but not at later hops is usually that router rate-limiting its ICMP replies, not real loss; loss that starts at a hop and continues to the destination is real.

### 4.8 Static routing versus dynamic routing

The routes you add with `ip route add` are **static**: they never change unless a person changes them. That is perfect for small, stable networks: a shop with one uplink, a host with one gateway, a lab. But static routes have two problems as networks grow:

- **They do not react to failures.** If the link a static route points at goes down, the route stays, and traffic goes into a black hole until someone edits it.
- **They do not scale.** With 40 shops and two data centres, every router would need a correct route to every other network, kept in sync by hand.

**Dynamic routing protocols** let routers tell each other which networks they can reach, and recalculate paths automatically when something changes. Two families matter most to you.

**OSPF (Open Shortest Path First)**, used *inside* an organisation, is a **link-state** protocol:

- Each router discovers its neighbours by sending hello packets on its links.
- Each router floods a description of its own links (who it connects to, and the **cost** of each link, usually derived from bandwidth) to every other router in the area.
- Every router therefore holds the same map of the network, and runs a shortest-path calculation (Dijkstra's algorithm) to find the best route to every destination.
- When a link fails, the change floods in milliseconds to seconds and everyone recalculates.
- Large networks are split into **areas** (area 0 is the backbone) so that each router's map and recalculations stay manageable, with summaries passed between areas.

**BGP (Border Gateway Protocol)**, used *between* organisations, is the protocol of the internet itself. It is a **path-vector** protocol:

- The internet is made of tens of thousands of **autonomous systems (AS)**: networks run by one organisation (an ISP, a cloud provider, a large company), each identified by an AS number.
- BGP routers in neighbouring ASes form sessions over TCP port 179 and **announce** prefixes: "you can reach 198.51.100.0/24 through me, and the path is AS 64500, AS 64510".
- Each router picks a best path using **policy** first (business relationships: prefer the customer who pays you over the provider you pay) and path attributes such as AS-path length second. BGP is not looking for the fastest path; it is looking for the path that the operator's policy prefers.
- The AS path also prevents loops: a router rejects an announcement that already contains its own AS number.

Where DevOps engineers meet them: cloud VPN and dedicated-link services exchange routes with your on-premises routers over BGP; Kubernetes network plugins such as Calico can announce pod networks with BGP; bare-metal load balancers announce service addresses with BGP; and big data-centre networks often run BGP everywhere. C24 builds these designs; here you need the vocabulary and the idea.

| | Static | OSPF | BGP |
|---|---|---|---|
| Where | Small or stub networks, hosts | Inside one organisation | Between organisations (and large data centres) |
| Reacts to failure | No | Yes, quickly | Yes, more slowly, by design |
| Chooses paths by | Whatever you typed | Lowest total link cost | Policy, then path attributes |
| Knows | Only what you typed | The full map of its area | Paths (lists of ASes), not topology |

### 4.9 When routing goes wrong at internet scale

Because BGP decides how the whole internet reaches a network, a BGP mistake can make a perfectly healthy service disappear. A well-documented example is the outage of Facebook (now Meta) on 4 October 2021, described in the company's own public engineering postmortem. In short:

1. During routine maintenance, a command intended to check the capacity of the company's backbone network accidentally disconnected all of the links between its data centres. An auditing tool that should have blocked the command had a bug and let it through.
2. The company's DNS servers were designed to stop announcing their own prefixes in BGP if they could no longer reach the data centres, a sensible safety behaviour meant to avoid sending users to a broken location.
3. Because every data centre was now unreachable, every DNS server withdrew its BGP announcements at once. The rest of the internet no longer had any route to Facebook's DNS servers, so names such as facebook.com stopped resolving worldwide.
4. The same outage took down internal tools that engineers would normally use to fix it, and restoring service took around six hours, partly because people had to work on site.

The lessons for engineers are general: routing announcements can be withdrawn by automation as well as by people; health-check behaviour that is safe for one server can be catastrophic when every server triggers it at once; and your recovery tools should not depend on the network they are meant to repair. C22 SRE returns to postmortems like this one.

### 4.10 ECMP and policy-based routing, briefly

**ECMP (equal-cost multi-path).** If a router has several routes to the same prefix with the same cost, it can use all of them at once, spreading traffic. To avoid reordering packets within one connection, it chooses a path per *flow* by hashing fields such as the source and destination addresses and ports. Data-centre fabrics and cloud load balancers depend on ECMP. On Linux it is a route with several next hops: `ip route add 10.7.9.0/24 nexthop via 10.7.12.2 nexthop via 10.7.13.2`.

**Policy-based routing (PBR).** Normal routing looks only at the destination address. Policy routing chooses a route based on other things too, such as the source address or a firewall mark: "traffic from the guest network uses the cheap internet link; traffic from the tills uses the business link". Linux implements it with several routing tables and rules that pick a table (`ip rule add from 10.7.30.0/24 table 100`). It is powerful and easy to make confusing; document every rule.

### Key terms

| Term | What it means | Often confused with |
|---|---|---|
| Route | Destination prefix + next hop and/or interface | A path (the full list of hops) |
| Next hop / gateway | The neighbouring router a packet is handed to | The final destination |
| Connected route | Route created automatically for a subnet configured on an interface | Static route |
| Longest-prefix match | The most specific matching route wins | "First matching route wins" (that is firewall rule order) |
| Default route | `0.0.0.0/0` or `::/0`; matches everything, used last | The default gateway (the next hop of that route) |
| Metric | Cost used to choose between routes to the same prefix | Prefix length |
| IP forwarding | Kernel setting that lets a machine route between interfaces | Port forwarding (C04-L09) |
| Return route | Route the replies need on the way back | Default route (which may or may not be the return route) |
| TTL / hop limit | Counter decremented at each router; packet dropped at zero | A time in seconds |
| ICMP time exceeded | Message a router sends when it drops a packet whose TTL reached zero | Destination unreachable |
| Link-state (OSPF) | Routers share a map and each computes shortest paths | Distance-vector (neighbours share only distances) |
| Path-vector (BGP) | Routers share prefixes with the list of ASes on the path | OSPF |
| Autonomous system (AS) | A network under one routing policy, with an AS number | A subnet |
| ECMP | Several equal-cost next hops used together, per flow | Load balancing at the application layer |

## 5. Architecture and working principles

### 5.1 Three-subnet topology

The lab for this lesson uses four Linux network namespaces to build three subnets connected by two routers.

```mermaid
%% C04-D08 Routing and the path a packet takes
%% Used in: C04-L07. Alt text: Four Linux network namespaces connected across three subnets. Host h1 at 10.7.1.10 connects to router r1; r1 connects to router r2 over a /30 transit link; r2 connects to host h3 at 10.7.3.10. Arrows show a packet travelling left to right with TTL decrementing from 64 at h1 to 63 at r1 to 62 at r2.
graph LR
    h1["**h1**\n10.7.1.10/24"]
    r1["**r1** (router)\neth1: 10.7.1.1/24\neth0: 10.7.12.1/30"]
    r2["**r2** (router)\neth0: 10.7.12.2/30\neth1: 10.7.3.1/24"]
    h3["**h3**\n10.7.3.10/24"]

    h1 -- "10.7.1.0/24\nTTL=64" --> r1
    r1 -- "10.7.12.0/30 transit\nTTL=63" --> r2
    r2 -- "10.7.3.0/24\nTTL=62" --> h3

    style h1 fill:#1a73e8,color:#fff,stroke:#1557b0
    style r1 fill:#e37400,color:#fff,stroke:#b35a00
    style r2 fill:#e37400,color:#fff,stroke:#b35a00
    style h3 fill:#1a73e8,color:#fff,stroke:#1557b0
```

*Figure C04-D08: a packet travelling from h1 to h3 across three subnets. The packet's IP header never changes; each router builds a new Ethernet frame and decrements the TTL.*

### 5.2 Address plan

| Namespace | Role | Interface | Address | Subnet |
|---|---|---|---|---|
| h1 | Host | eth0 | 10.7.1.10/24 | HQ LAN 10.7.1.0/24 |
| r1 | Router | eth1 | 10.7.1.1/24 | HQ LAN |
| r1 | Router | eth0 | 10.7.12.1/30 | Transit 10.7.12.0/30 |
| r2 | Router | eth0 | 10.7.12.2/30 | Transit |
| r2 | Router | eth1 | 10.7.3.1/24 | Shop LAN 10.7.3.0/24 |
| h3 | Host | eth0 | 10.7.3.10/24 | Shop LAN |

The /30 transit link gives only four addresses, two usable: .1 and .2. That is exactly enough for two router interfaces on a point-to-point link and wastes nothing.

### 5.3 Routes that must exist

For h1 to reach h3 and get a reply, **five routes** must be in place:

| On | Route needed | Why |
|---|---|---|
| h1 | default via 10.7.1.1 | h3 is not on 10.7.1.0/24; use the gateway |
| r1 | 10.7.3.0/24 via 10.7.12.2 | r1 must know how to reach the shop LAN |
| r2 | default via 10.7.12.1 | replies from h3 must reach HQ; a default route is simplest here |
| h3 | default via 10.7.3.1 | replies to h1 are not on 10.7.3.0/24; use the gateway |

The two **connected routes** (10.7.1.0/24 on r1's eth1, 10.7.12.0/30 on r1's eth0, etc.) appear automatically when you assign an address. Only the routes in the table above need to be added by hand (static) or learned from a routing protocol.

### 5.4 How the lookup works at r1

r1's routing table (once the lab is built):

```text
10.7.1.0/24  dev r1-eth1  proto kernel  scope link  src 10.7.1.1
10.7.12.0/30 dev r1-eth0  proto kernel  scope link  src 10.7.12.1
10.7.3.0/24  via 10.7.12.2 dev r1-eth0
```

A packet arrives from h1 for 10.7.3.10. The kernel tests each prefix:

- 10.7.1.0/24: does not match (10.7.3.10 is not in the HQ LAN).
- 10.7.12.0/30: does not match.
- 10.7.3.0/24: matches with prefix length /24. This is the most specific match.
- No default route: if 10.7.3.0/24 were absent, the packet would be dropped.

Longest-prefix match selects 10.7.3.0/24, next hop 10.7.12.2 out of r1-eth0. r1 decrements TTL from 64 to 63, builds a new Ethernet frame with r2's MAC as the destination, and sends it.

## 6. Real-world engineering examples

**Brewbase deployment routing.** The production Brewbase stack runs the React frontend, `orders-api` and `inventory-api` in a data-centre subnet (10.0.2.0/24), while the shop tills live on 10.0.7.0/24. When a shop engineer set up a new till, pings to the data centre worked but API calls timed out silently. tcpdump on the till showed requests leaving; tcpdump on the `orders-api` container showed nothing arriving. The break was on a core router that had the shop-to-DC route but lacked the return route for DC-to-shop traffic. The API's reply went into a black hole: the router had no route for 10.0.7.0/24 and no default route for internal traffic. The fix was a single `ip route add` on that router, and the till connected immediately.

**Static routes and a weekend change.** An operations team had 15 static routes hand-entered on each of three distribution routers. During a Saturday change window, an engineer copied a route from a diagram that had the wrong prefix length (/16 instead of /23). Because the new route was more specific for some addresses, it matched first and silently misdirected a subset of shop traffic. No alarm fired; the error was discovered Monday morning by a shop manager whose reports were missing data. The lesson: static routes in large networks must be version-controlled and diff-reviewed exactly like code, and automated checks should compare the router's actual table to the intended one.

**Cloud VPC routing.** AWS VPCs, Azure VNets and GCP VPCs all use the same conceptual model: each subnet has a route table, entries are prefixes with next hops, and a "local" entry matching the VPC CIDR is always added automatically (like a connected route). When you attach a VPN gateway or an AWS Transit Gateway, the cloud platform adds or allows you to add routes pointing at the gateway, exactly as you would on a Linux router. Understanding `ip route` on Linux means understanding every cloud provider's routing console.

**OSPF in the data centre.** A future Brewbase DC design uses FRRouting on each server to run OSPF. Every server announces its own /32 host route into area 0, and every other server learns it. A server failing or a link going down is reflected in the OSPF database within seconds, and routes reconverge without human intervention. Static routes would require an operator to update tens of files; OSPF does it automatically.

**BGP and the cloud.** When the company buys two internet circuits from different ISPs, the edge router peers with both ISPs over BGP. The router announces the company's own prefixes and receives a default route from each ISP. Policy sets one ISP as primary, the other as backup. If the primary link fails, BGP withdraws the preference and the standby path takes over within tens of seconds. The engineering team rarely thinks about this until monitoring shows a 40-second latency spike at 02:17 — which is exactly when BGP reconvergence happened.

## 7. Technical demonstration

The commands below build the full three-subnet topology from scratch inside `ubu1`. Run each block as root or with sudo. Each step is explained so you can follow what happens before you do it yourself in the lab.

### 7.1 Build the topology

```bash
# Create the four namespaces
sudo ip netns add h1
sudo ip netns add r1
sudo ip netns add r2
sudo ip netns add h3

# Create veth pairs and assign one end to each namespace
sudo ip link add h1-eth0 type veth peer name r1-eth1
sudo ip link set h1-eth0 netns h1
sudo ip link set r1-eth1 netns r1

sudo ip link add r1-eth0 type veth peer name r2-eth0
sudo ip link set r1-eth0 netns r1
sudo ip link set r2-eth0 netns r2

sudo ip link add r2-eth1 type veth peer name h3-eth0
sudo ip link set r2-eth1 netns r2
sudo ip link set h3-eth0 netns h3

# Assign addresses
sudo ip -n h1 addr add 10.7.1.10/24 dev h1-eth0
sudo ip -n r1 addr add 10.7.1.1/24  dev r1-eth1
sudo ip -n r1 addr add 10.7.12.1/30 dev r1-eth0
sudo ip -n r2 addr add 10.7.12.2/30 dev r2-eth0
sudo ip -n r2 addr add 10.7.3.1/24  dev r2-eth1
sudo ip -n h3 addr add 10.7.3.10/24 dev h3-eth0

# Bring up all interfaces (loopback too, so pings to self work)
for ns in h1 r1 r2 h3; do
  sudo ip -n $ns link set lo up
done
sudo ip -n h1 link set h1-eth0 up
sudo ip -n r1 link set r1-eth1 up
sudo ip -n r1 link set r1-eth0 up
sudo ip -n r2 link set r2-eth0 up
sudo ip -n r2 link set r2-eth1 up
sudo ip -n h3 link set h3-eth0 up

# Enable IP forwarding on the routers
sudo ip netns exec r1 sysctl -w net.ipv4.ip_forward=1
sudo ip netns exec r2 sysctl -w net.ipv4.ip_forward=1

# Add static routes
sudo ip -n h1 route add default via 10.7.1.1
sudo ip -n r1 route add 10.7.3.0/24 via 10.7.12.2
sudo ip -n r2 route add default via 10.7.12.1
sudo ip -n h3 route add default via 10.7.3.1
```

### 7.2 Verify with ip route get

`ip route get` runs the kernel's own lookup and tells you exactly which route will be used before you send any traffic.

```bash
sudo ip -n h1 route get 10.7.3.10
# 10.7.3.10 via 10.7.1.1 dev h1-eth0 src 10.7.1.10

sudo ip -n r1 route get 10.7.3.10
# 10.7.3.10 via 10.7.12.2 dev r1-eth0 src 10.7.12.1

sudo ip -n r2 route get 10.7.1.10
# 10.7.1.10 via 10.7.12.1 dev r2-eth0 src 10.7.12.2
```

### 7.3 Ping and traceroute

```bash
sudo ip netns exec h1 ping -c 3 10.7.3.10
```

Expected:

```text
PING 10.7.3.10 (10.7.3.10) 56(84) bytes of data.
64 bytes from 10.7.3.10: icmp_seq=1 ttl=62 time=0.062 ms
64 bytes from 10.7.3.10: icmp_seq=2 ttl=62 time=0.038 ms
64 bytes from 10.7.3.10: icmp_seq=3 ttl=62 time=0.041 ms
--- 10.7.3.10 ping statistics ---
3 packets transmitted, 3 received, 0% packet loss
```

TTL 62 = 64 (Linux start) − 2 routers.

```bash
sudo ip netns exec h1 traceroute -n 10.7.3.10
```

Expected:

```text
traceroute to 10.7.3.10 (10.7.3.10), 30 hops max, 60 byte packets
 1  10.7.1.1   0.071 ms  0.020 ms  0.017 ms
 2  10.7.12.2  0.045 ms  0.028 ms  0.026 ms
 3  10.7.3.10  0.061 ms  0.039 ms  0.035 ms
```

Three hops: r1 appears as 10.7.1.1 (the interface that *received* the probe and sent back time-exceeded), r2 appears as 10.7.12.2 (not 10.7.3.1: the interface that faced r1 is the one that sent time-exceeded). The destination h3 appears last.

### 7.4 Demonstrate a missing return route

Remove r2's default route and re-ping from h1:

```bash
sudo ip -n r2 route del default
sudo ip netns exec h1 ping -c 3 10.7.3.10
# Result: all three requests time out

# tcpdump on h3 confirms the requests arrive:
sudo ip netns exec h3 tcpdump -n -c 3 icmp &
sudo ip netns exec h1 ping -c 3 10.7.3.10
# h3 shows: 10.7.1.10 > 10.7.3.10: ICMP echo request (arriving)
# and:      10.7.3.10 > 10.7.1.10: ICMP echo reply (leaving)
# but h1 never sees the reply: r2 drops it

sudo ip -n r2 route add default via 10.7.12.1   # restore
```

## 8. Hands-on lab

The full lab is in [`../labs/LAB07_Build_A_Three_Subnet_Routed_Network/README.md`](../labs/LAB07_Build_A_Three_Subnet_Routed_Network/README.md). Summary:

- **Objective:** build a four-namespace, three-subnet routed topology on `ubu1`, enable IP forwarding on the routers, add all necessary static routes, and verify end-to-end connectivity with ping and traceroute.
- **Environment and cost:** `ubu1` Ubuntu Server 24.04 LTS VM with iproute2; free; about 75 minutes.
- **You will:** create four network namespaces (h1, r1, r2, h3), connect them with veth pairs, assign addresses from the plan in section 5.2, enable forwarding, write static routes in both directions, run traceroute to confirm the path, then deliberately break the return route and use tcpdump to diagnose it.
- **Stretch task:** replace static routes with OSPF using FRRouting so that routes are learned dynamically.
- **Validation:** `check.sh` tests that forwarding is enabled, confirms adjacent-link pings work, verifies h1 ↔ h3 reachability, and checks that the TTL arriving at h3 equals 62.

Hints: [`../exercises/L07_hints.md`](../exercises/L07_hints.md) · Answers: [`../exercises/L07_answers.md`](../exercises/L07_answers.md) · Reference solution: [`../exercises/L07_solution.md`](../exercises/L07_solution.md)

## 9. Common mistakes and troubleshooting

| Symptom | Likely cause | What to check |
|---|---|---|
| `ping: connect: Network is unreachable` | No route at all from the sender | `ip -n <ns> route` on the sender; look for default or specific route |
| Ping times out (sent but no reply) | Missing return route, or forwarding off on a router | tcpdump on the destination; `sysctl net.ipv4.ip_forward` in each router namespace |
| `traceroute` shows `* * *` for all hops after hop N | Packet dropped at hop N; nothing after can reply | The break is at hop N; check the route table of that router with `ip -n <ns> route` |
| Ping works from h1 to h3 but not h3 to h1 | Return route missing (the classic case from section 4.6) | `ip -n r2 route get 10.7.1.10`; look for the missing path back to 10.7.1.0/24 |
| Connected route missing | Interface down or no address assigned | `ip -n <ns> link show`; bring the interface up with `ip -n <ns> link set <if> up` |
| IP forwarding enabled but packets not forwarded | Forwarding was set in the host namespace, not the router's namespace | `ip netns exec r1 sysctl net.ipv4.ip_forward` — must show 1 inside the namespace |
| `ip route add` returns `RTNETLINK answers: File exists` | A route for that prefix already exists | `ip -n <ns> route show`; delete with `ip -n <ns> route del <prefix>` before re-adding |
| traceroute hop count does not match expectation | Wrong TTL starting value assumed | Linux starts at 64, Windows at 128; check the first TTL value in outgoing packets with tcpdump |
| veth pair created but no traffic passes | One end ended up in the wrong namespace | `ip -n <ns> link show` for each namespace to confirm which interface is inside which |
| r2 route table is empty after adding routes | Routes were added in the host namespace | Always use `ip -n r2 route add` or `ip netns exec r2 ip route add` |

## 10. Best practices

- **Set IP forwarding explicitly and verify it.** Never assume it is on or off. Run `ip netns exec r1 sysctl net.ipv4.ip_forward` before testing. On a real server put the setting in `/etc/sysctl.d/90-router.conf` so it survives reboots.
- **Add return routes in the same step as forward routes.** Write both directions on paper before touching the keyboard. Every route you add for the forward path has a mirror-image requirement on the return path.
- **Check with `ip route get` before you ping.** `ip route get <dest>` runs the kernel's own lookup and shows exactly what will be used, before you waste time wondering why ping fails. Run it from every namespace on the path.
- **Use `ip netns exec` consistently.** Commands run without `ip netns exec` or `ip -n` act on the host namespace. Working in the wrong namespace is the single most common mistake in namespace-based labs.
- **Document static routes in version control.** A routing table is configuration. Store it with the infrastructure code, review changes in a PR, and maintain a runbook that can rebuild it from files. The Saturday-change story in section 6 is a real pattern.
- **Use a /30 for point-to-point links.** Between two routers, a /30 (two usable addresses) wastes less space than a /24 and signals in the address plan that this is a transit link.
- **Test with `mtr` as well as ping.** `mtr -n -r -c 10 <dest>` shows loss and latency per hop. Run it in both directions. Loss at a single hop that disappears at the next hop is ICMP rate-limiting, not a real problem; loss that starts at a hop and continues is real.

## 11. Knowledge check

1. You build a topology with two namespaces h1 and r1 connected by a veth pair. You assign addresses on both ends, but `ping` from h1 to a destination beyond r1 fails silently. What is the most likely single cause?
   - a) h1 does not have a default route pointing to r1
   - *b) r1 must have IP forwarding enabled (`net.ipv4.ip_forward=1`)
   - c) The veth interface MTU is too small
   - d) r1 is missing an ARP entry for h1

2. A router has these routes: `10.7.3.0/24 via r2`, `10.7.3.128/25 via r3`, `10.7.0.0/16 via r4`, `0.0.0.0/0 via r5`. A packet arrives for 10.7.3.200. Which route wins?
   - a) `0.0.0.0/0 via r5` — the default matches everything
   - b) `10.7.3.0/24 via r2` — it was added first
   - *c) `10.7.3.128/25 via r3` — longest-prefix match (most specific)
   - d) `10.7.0.0/16 via r4` — broadest match wins in ECMP

3. In a three-router topology, `ping` from h1 to h3 times out. A `tcpdump` on h3 shows ICMP echo requests arriving and echo replies leaving. What does this prove?
   - a) The forward path is broken; nothing reaches h3
   - *b) The return path is broken; replies are lost somewhere between h3 and h1
   - c) h3 is filtering ICMP; the replies do not leave h3
   - d) h1 is ignoring replies; the path in both directions is fine

4. h1 sends a ping with TTL 64 to h3 through two routers r1 and r2. What TTL value does h3 receive?
   - a) 64 — TTL is not changed by routers
   - b) 63 — only the first hop decrements TTL
   - *c) 62 — each router decrements by 1
   - d) 1 — the packet is about to be dropped

5. You run `traceroute 10.7.3.10` from h1 through r1 and r2. Hop 2 shows address `10.7.12.2`. What is `10.7.12.2`?
   - a) r2's address on the shop network (10.7.3.0/24)
   - b) r1's address on the transit link
   - *c) r2's address on the transit link (the interface that sent the ICMP time-exceeded)
   - d) h3's address (the final destination)

6. The shop network uses a static default route via the data centre. The data centre link goes down. What happens to packets destined for the data centre?
   - *a) They follow the stale static route into a black hole until an engineer removes it
   - b) They are automatically rerouted to the backup link
   - c) The kernel removes the route immediately when the link goes down
   - d) They are dropped with ICMP network unreachable returned to senders

7. Which statement correctly distinguishes OSPF from BGP?
   - a) OSPF is used between internet providers; BGP is used inside a company
   - b) OSPF uses path vectors; BGP uses link-state maps
   - *c) OSPF is used inside one organisation (link-state); BGP is used between organisations (path-vector)
   - d) Both are path-vector protocols, but OSPF uses UDP while BGP uses TCP

8. You want to verify exactly which route the kernel in namespace r1 would use to reach 10.7.3.10. Which command gives the definitive answer?
   - a) `ip -n r1 route show`
   - b) `ping -I r1 10.7.3.10`
   - *c) `ip -n r1 route get 10.7.3.10`
   - d) `traceroute -n 10.7.3.10` from the host namespace

## 12. Practical assignment

After completing C04-LAB07, extend the topology with a fault exercise:

1. Confirm end-to-end connectivity: `sudo ip netns exec h1 ping -c3 10.7.3.10`.
2. Remove the return route on r2: `sudo ip -n r2 route del 10.7.1.0/24` (or whichever route covers h1's network).
3. Without changing anything else, run the ping again. Observe that it times out.
4. Run `sudo ip netns exec h3 tcpdump -n -c6 -i eth1` while ping is retrying. Record what you see: do requests arrive? Do replies leave?
5. Run `sudo ip netns exec h1 traceroute -n 10.7.3.10`. Explain why `* * *` appears at some hops.
6. Restore the return route and confirm ping succeeds again.
7. Enable OSPF (optional, requires FRRouting): install `frr` on `ubu1`, enable `ospfd`, configure a single OSPF area on r1 and r2, and verify that static routes are no longer needed.

Write a brief incident note (see C04-L23 section 4.9 template) describing the asymmetric routing fault: what failed, the evidence from tcpdump and traceroute, the root cause, the fix, and what would prevent it.

Hints and answers are in [`../exercises/L07_hints.md`](../exercises/L07_hints.md) and [`../exercises/L07_answers.md`](../exercises/L07_answers.md). Reference solution: [`../exercises/L07_solution.md`](../exercises/L07_solution.md).

## 13. Lesson summary

- A **router** forwards IP packets one hop at a time by consulting its **routing table**: a list of prefixes, next hops and interfaces. Each router makes an independent decision for each packet.
- **Longest-prefix match** determines which route is used when several prefixes match a destination: the most specific one wins.
- **Connected routes** are created automatically when an interface is given an address. All other routes must be added explicitly (static routes) or learned from a routing protocol.
- **IP forwarding** must be enabled on Linux (`net.ipv4.ip_forward=1`) before the kernel will act as a router. This is per-namespace.
- Every conversation needs a route in **both directions**. Missing return routes are the most common cause of "ping works from A but not from B" — but remember, they almost always mean nothing works in either direction for a full TCP session.
- **TTL** protects the network from routing loops: each router decrements it by one and drops the packet at zero. **traceroute** exploits this to reveal each hop on the forward path.
- **Static routing** is simple but requires manual updates and cannot react to failures. **OSPF** (intra-domain, link-state) and **BGP** (inter-domain, path-vector) are the two protocols that most DevOps engineers will encounter in real infrastructure.
- The quickest way to verify a routing decision without sending traffic is `ip route get <dest>`, which runs the kernel's own lookup in the specified namespace.

## 14. Further learning

- **RFC 1812** — *Requirements for IP Version 4 Routers* (IETF, 1995): the normative document that defines what a router must do with TTL, forwarding and ICMP. Free at rfc-editor.org.
- **FRRouting documentation** (frrouting.org): the open-source routing-daemon suite used to run OSPF, BGP and other protocols on Linux. The FRR user guide has worked OSPF and BGP examples.
- **"BGP in the Data Centre"** by Dinesh Dutt (O'Reilly, free PDF from Cumulus Networks): explains how modern data-centre fabrics run BGP everywhere and why. Short and practical.
- **Thomas Graf, "Linux Routing Internals"** (kernel.org wiki): a detailed explanation of how the Linux kernel performs routing table lookups, relevant if you need to understand policy routing or ECMP at a lower level.
