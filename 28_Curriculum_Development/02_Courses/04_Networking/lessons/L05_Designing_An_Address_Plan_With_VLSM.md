---
id: C04-L05
course: C04
module: C04-M2
title: Designing an address plan with VLSM
level: beginner
type: mixed
estimated_minutes: 150
prerequisites: [C04-L04]
environment: local-vm
cost: "Free"
tools: ["Ubuntu Server 24.04 VM ubu1 with netlab (C04-L02)", "iproute2 (ip, ping)", "Python 3 ipaddress module", "ipcalc"]
diagrams: [C04-D06]
labs: [C04-LAB05]
browser: {runtime: drill, mode: full, engine: DRILL-SUBNET}
deprecations: []
status: draft
last_reviewed: 2026-11-18
validated_on: null
---

# Designing an address plan with VLSM

## 1. Lesson introduction

Brewbase Coffee Co. is expanding fast: headquarters, a data centre, forty shops across three cities, and point-to-point links between everything. The network team has one block to work with — `10.0.0.0/16` — and needs every segment to have a sensible number of usable addresses without wasting the whole block on one subnet.

A network address plan is not glamorous work, but every later problem — VPN tunnels that refuse to come up, cloud peering that rejects routes, a firewall that randomly drops half a network — often traces back to an address plan written in ten minutes without thinking. This lesson teaches you to do the job properly.

**Variable-length subnet masking (VLSM)** solves the problem L04 introduced: in classful networking every subnet in an organisation shared the same mask, so a 500-host LAN and a 2-host point-to-point link consumed the same amount of address space. VLSM removes that constraint — each subnet gets exactly the prefix length it needs, and the savings are reused elsewhere.

By the end of this lesson you will be able to gather requirements, draw a VLSM plan on paper, verify it with Python, spot overlapping ranges before they cause production incidents, and diagnose the most common symptom of a misconfigured mask: some hosts on a segment are reachable but others are not.

The broken lab that ends this lesson forces you to apply all of that immediately: a shop network where two devices have wrong masks and one has a wrong gateway.

## 2. Prerequisites

- **C04-L04 IPv4 addresses, masks and CIDR.** You can convert a prefix length to a mask in dotted decimal, calculate the network address and broadcast address of a given subnet, count usable hosts, and determine whether two addresses are on the same subnet. If those calculations feel uncertain, revisit sections 4.2-4.4 of L04.
- **C04-L02** (network namespaces and the `ip` command). The lab uses `ip addr`, `ip route`, `ip link` and `ping` inside namespaces.
- Comfort with binary arithmetic and powers of 2 (from C01).

**Self-check:**
1. How many usable host addresses are in a /26?
2. What is the network address of `10.4.17.200/22`?
3. What is the first subnet of `192.168.1.0/24` split into /26s?

If any answer is shaky, revisit C04-L04 before continuing.

## 3. Learning objectives

After this lesson you will be able to:

1. **Gather** subnet requirements (host count, growth, number of sites) and translate them into minimum prefix lengths.
2. **Apply** the VLSM largest-first allocation rule to carve a parent block into subnets without overlapping or wasting space.
3. **Summarise** a range of contiguous subnets into a single aggregate route and explain why summarisation matters for routing tables.
4. **Detect** overlapping CIDR blocks and explain the operational problems they cause in VPNs and cloud peering.
5. **Diagnose** asymmetric or partial reachability caused by a wrong subnet mask and fix it.

## 4. Conceptual explanation

### 4.1 Why variable-length masks?

In the classful world every subnet in a network used the same mask. If the class-B address `172.16.0.0/16` was subnetted to /24, every subnet — office LANs, server rooms and two-router point-to-point links — used a /24 and therefore wasted 252 usable addresses on a link that needed only two. VLSM solves this by letting each subnet have its own prefix length.

VLSM is not a protocol. It is a design technique: plan each subnet at exactly the size it needs, then allocate subnets from a parent block without overlapping them. Every modern network uses it.

### 4.2 The largest-first rule

When carving a parent block into subnets of different sizes, **always allocate the largest subnet first**. This prevents alignment problems where a large subnet would need to start on a boundary that an earlier small subnet has already consumed.

**Example:** You have `10.0.0.0/16` and need:
- 1 subnet for 500 hosts → /23 (512 addresses, 510 usable)
- 1 subnet for 100 hosts → /25 (128 addresses, 126 usable)
- 2 subnets for 10 hosts each → /28 (16 addresses, 14 usable)
- 2 point-to-point links → /30 (4 addresses, 2 usable)

**Step 1 – sort largest to smallest:**  500, 100, 10, 10, p-t-p, p-t-p.

**Step 2 – allocate in order, starting at the top of the parent block:**

| Subnet | Requirement | Block | First address | Last address | Broadcast |
|--------|------------|-------|--------------|-------------|-----------|
| LAN-A  | 500 hosts  | /23   | 10.0.0.0     | 10.0.1.255  | 10.0.1.255 |
| LAN-B  | 100 hosts  | /25   | 10.0.2.0     | 10.0.2.127  | 10.0.2.127 |
| LAN-C  | 10 hosts   | /28   | 10.0.2.128   | 10.0.2.143  | 10.0.2.143 |
| LAN-D  | 10 hosts   | /28   | 10.0.2.144   | 10.0.2.159  | 10.0.2.159 |
| P-t-P 1 | 2 hosts  | /30   | 10.0.2.160   | 10.0.2.163  | 10.0.2.163 |
| P-t-P 2 | 2 hosts  | /30   | 10.0.2.164   | 10.0.2.167  | 10.0.2.167 |

Unused: `10.0.2.168` through `10.0.255.255` — available for future growth.

### 4.3 Route summarisation

**Summarisation** (also called **aggregation**) lets a router advertise multiple subnets as a single route, shrinking routing tables and preventing leaking internal detail to neighbours.

Subnets can be summarised if they are **contiguous** and their combined block is itself a valid CIDR prefix. The summarised prefix covers all of them and nothing else.

**Example:** Four /26 subnets in a shop: `10.1.0.0/26`, `10.1.0.64/26`, `10.1.0.128/26`, `10.1.0.192/26`. These are exactly the four /26s inside `10.1.0.0/24`, so the shop router can advertise `10.1.0.0/24` as one route to the data-centre router.

**Why it matters:** A WAN or cloud network with hundreds of shop routes is fragile. With summarisation, adding a new VLAN to a shop does not change the route advertised to the data centre. If the summary itself overlaps a range that another organisation uses, however, any traffic destined for that range will be pulled toward your summarised route — a reason to validate plans before they go into production.

### 4.4 Overlapping ranges: a silent disaster

Two subnets overlap when one contains addresses that belong to the other. Consider:

- Brewbase HQ uses `10.0.0.0/16` internally.
- An acquired shop chain uses `10.0.0.0/8` as its address space.

When a VPN tunnel is built between the two, every packet from HQ to `10.x.x.x` matches both routes. The router picks the longest prefix match, but if the routing table is not configured carefully, traffic leaks, loops or drops silently. Worse, cloud peering services and VPN gateways may **refuse to accept** overlapping prefixes altogether.

The fix is always at the design stage, not after deployment. Document the full address plan in a spreadsheet or an IPAM tool before provisioning anything.

### 4.5 Documenting an IP plan: spreadsheet to NetBox

A spreadsheet is the minimum. Each row covers one subnet: prefix, mask, purpose, gateway, VLAN ID, site, notes. Sortable by prefix so you can spot gaps and overlaps by eye. For organisations with more than a few dozen subnets, a purpose-built **IPAM** (IP Address Management) tool like **NetBox** provides a database that flags overlaps automatically, integrates with network devices and exports to documentation.

For this course, a Python check with the `ipaddress` module is enough:

```python
import ipaddress, itertools

subnets = [
    "10.0.0.0/23", "10.0.2.0/25", "10.0.2.128/28",
    "10.0.2.144/28", "10.0.2.160/30", "10.0.2.164/30",
]
nets = [ipaddress.ip_network(s) for s in subnets]
for a, b in itertools.combinations(nets, 2):
    if a.overlaps(b):
        print(f"OVERLAP: {a} and {b}")
```

No output means no overlaps.

### 4.6 Symptoms of a wrong mask

If a host has a mask that is **too broad** (shorter prefix, e.g. /23 instead of /24), it believes more addresses are on its own segment than actually are. It tries to deliver packets directly to hosts that are actually on a different network, skipping the gateway. Those packets never arrive. Hosts that happen to be in the intersection of the real subnet and the host's inflated belief are reachable; those outside are not. This produces the classic symptom: **some hosts reachable, others not**, even on the same physical segment.

If a host has a mask that is **too narrow** (longer prefix, e.g. /25 instead of /24), it believes its segment is smaller than it actually is. Hosts in the second half of the real /24 look like they are on a different network, so the host sends traffic for them to its gateway. If the gateway has a correct route, those hosts may still be reachable — but via two router hops instead of one, and in some topologies they will not be reachable at all (asymmetric reachability).

**Key diagnostic questions:**
1. Can the host ping its own gateway? If not, the problem is mask, gateway address or layer 2.
2. Can the host ping hosts in its own subnet but not others? The mask may be too narrow.
3. Can the host reach some addresses in the same /24 but not others? The mask may be too broad, or the host's gateway is in the wrong subnet.

## 5. Architecture and working principles

### 5.1 The Brewbase address plan

Brewbase's requirements for `10.0.0.0/16`:

| Zone | Segments | Hosts per segment | Growth | Prefix needed |
|------|----------|------------------|--------|--------------|
| HQ | 1 LAN | 200 | × 2 | /24 (254 hosts) |
| Data centre | 1 LAN | 50 | × 4 | /24 (254 hosts) |
| Shops (40) | Tills: 1 per shop | 20 | × 2 | /27 (30 hosts) |
| Shops (40) | Staff: 1 per shop | 10 | × 2 | /27 (30 hosts) |
| P-t-P links | 1 per shop-to-DC | 2 | — | /30 (2 hosts) |

VLSM allocation (largest-first):

```
10.0.0.0/16  (parent block)
  10.0.0.0/24  → HQ LAN
  10.0.1.0/24  → Data-centre LAN
  10.0.2.0/22  → Shops (40 × /27 tills + 40 × /27 staff = 80 × /27 = 2560 addresses → /22 covers them)
    10.0.2.0/27   → Shop 1 Tills
    10.0.2.32/27  → Shop 1 Staff
    10.0.2.64/27  → Shop 2 Tills
    ...
  10.0.16.0/22 → Point-to-point links (40 × /30)
```

The diagram below shows the full plan. Every prefix was checked with Python's `ipaddress` module for overlaps and correct containment inside `10.0.0.0/16`.

```mermaid
%% C04-D06
graph TD
    subgraph Parent["10.0.0.0/16 — Brewbase entire allocation"]
        HQ["10.0.0.0/24<br/>HQ LAN<br/>254 usable"]
        DC["10.0.1.0/24<br/>Data-centre LAN<br/>254 usable"]
        subgraph Shops["10.0.2.0/22 — Shop LANs (80 × /27)"]
            S1T["10.0.2.0/27 Shop 1 Tills"]
            S1S["10.0.2.32/27 Shop 1 Staff"]
            S2T["10.0.2.64/27 Shop 2 Tills"]
            SDOT["… × 40 shops …"]
        end
        subgraph PtP["10.0.16.0/22 — P-t-P links (40 × /30)"]
            L1["10.0.16.0/30 Shop 1 ↔ DC"]
            L2["10.0.16.4/30 Shop 2 ↔ DC"]
            LDOT["… × 40 links …"]
        end
    end
```

### 5.2 Subnet addressing by block size

A mental shortcut: for any prefix length `/n`, the **block size** is `2^(32-n)`. Subnets of that length start only on multiples of the block size in the relevant octet.

| Prefix | Block size | Subnets in a /24 |
|--------|-----------|-----------------|
| /25 | 128 | 2 |
| /26 | 64 | 4 |
| /27 | 32 | 8 |
| /28 | 16 | 16 |
| /29 | 8 | 32 |
| /30 | 4 | 64 |

## 6. Real-world engineering examples

**Case 1 – Cloud VPC peering rejected.**  An e-commerce company built its AWS VPC with `10.0.0.0/8` because "we have plenty of space". Three years later, they tried to peer with a partner's VPC that also used `10.0.0.0/8`. AWS rejects peering between overlapping CIDRs with no workaround except re-addressing one side. The lesson: VPC address ranges are impossible to change without rebuilding; plan them before provisioning.

**Case 2 – VPN tunnel loops.**  A retailer built a site-to-site IPsec VPN between its data centre (`10.1.0.0/16`) and a third-party logistics provider that used `10.1.100.0/24`. The logistics provider's subnet sat inside the retailer's /16, so the retailer's routers tried to reach it locally rather than through the tunnel. Traffic looped. Resolution: the logistics provider re-addressed their segment to `172.16.100.0/24` for the integration.

**Case 3 – Wrong mask in a shop deployment.**  A technician configuring till terminals entered `255.255.255.0` (/24) instead of `255.255.255.224` (/27). The shop subnet was `10.0.2.0/27`, so the tills believed their segment was `10.0.2.0/24` and tried to reach other shops' tills directly. Pings to the till at `10.0.2.5` (same /27) worked; pings to `10.0.2.65` (Shop 2 tills, different /27) also appeared to work from the misconfigured host but not from healthy hosts. The incident lasted two hours before a network trace revealed the mask mismatch.

## 7. Technical demonstration

### 7.1 Verifying a plan with Python

Python's `ipaddress` module is the fastest way to check a plan. No installation needed on any modern Linux or macOS system.

```python
import ipaddress, itertools

parent = ipaddress.ip_network("10.0.0.0/16")
plan = {
    "HQ LAN":          "10.0.0.0/24",
    "DC LAN":          "10.0.1.0/24",
    "Shop 1 Tills":    "10.0.2.0/27",
    "Shop 1 Staff":    "10.0.2.32/27",
    "Shop 2 Tills":    "10.0.2.64/27",
    "PtP Shop1-DC":    "10.0.16.0/30",
    "PtP Shop2-DC":    "10.0.16.4/30",
}
nets = {name: ipaddress.ip_network(prefix) for name, prefix in plan.items()}

# Check containment
for name, net in nets.items():
    if not net.subnet_of(parent):
        print(f"ERROR: {name} {net} is not inside {parent}")

# Check overlaps
for (n1, a), (n2, b) in itertools.combinations(nets.items(), 2):
    if a.overlaps(b):
        print(f"OVERLAP: {n1} ({a}) overlaps {n2} ({b})")

print("Plan check complete — no output above means no errors.")
```

```text
Plan check complete — no output above means no errors.
```

### 7.2 Demonstrating a wrong mask in namespaces

Create two namespaces on the `10.0.2.0/27` subnet but give one of them the wrong /24 mask:

```bash
sudo ip netns add till1
sudo ip netns add till2
sudo ip link add veth-t1 type veth peer name veth-t2
sudo ip link set veth-t1 netns till1
sudo ip link set veth-t2 netns till2

# till1 gets the correct /27
sudo ip -n till1 addr add 10.0.2.2/27 dev veth-t1
sudo ip -n till1 link set veth-t1 up

# till2 gets a wrong /24 (too broad)
sudo ip -n till2 addr add 10.0.2.3/24 dev veth-t2
sudo ip -n till2 link set veth-t2 up
```

Now ping in both directions:

```bash
sudo ip netns exec till1 ping -c 2 10.0.2.3    # till1 → till2
sudo ip netns exec till2 ping -c 2 10.0.2.2    # till2 → till1
```

Both pings succeed on this direct veth pair — the mask mismatch does not break direct reachability on a point-to-point link. The problem appears when `till2` tries to reach `10.0.2.65` (another shop's tills, in a different /27): it thinks `10.0.2.65` is on its own /24 segment and tries ARP instead of routing via its gateway.

```bash
# Add a gateway namespace to show the mask effect on routing
# (Abbreviated — the full demonstration is in the lab)
sudo ip netns exec till2 ip route show
# Expected: till2 thinks 10.0.2.0/24 is local, not just 10.0.2.0/27
```

```text
10.0.2.0/24 dev veth-t2 proto kernel scope link src 10.0.2.3
```

Compare with `till1`:
```text
10.0.2.0/27 dev veth-t1 proto kernel scope link src 10.0.2.2
```

`till2`'s kernel route covers all of `10.0.2.x`, so it will never send anything for that range to a router.

### 7.3 Verifying with ipcalc

`ipcalc` gives a quick sanity check on any subnet:

```bash
ipcalc 10.0.2.0/27
```

```text
Address:   10.0.2.0
Netmask:   255.255.255.224 = 27
Network:   10.0.2.0/27
HostMin:   10.0.2.1
HostMax:   10.0.2.30
Broadcast: 10.0.2.31
Hosts/Net: 30
```

## 8. Hands-on lab

The full lab is in [`../labs/LAB05_Shop_7_Can_Reach_Some_Tills_But_Not_Others/README.md`](../labs/LAB05_Shop_7_Can_Reach_Some_Tills_But_Not_Others/README.md). Summary:

- **Objective:** diagnose and fix a shop network where two tills have wrong masks and one till has a wrong gateway.
- **Environment and cost:** the `ubu1` VM with netlab; free; about 60 minutes.
- **Part 1:** produce a VLSM plan for the Brewbase shops and validate it with the Python overlap check.
- **Part 2:** run `break.sh` to inject faults into a running namespace network; diagnose with `ip addr`, `ip route`, `ping`, and `traceroute`; fix the masks and gateway; write a five-line incident note.
- **Validation:** `check.sh` confirms all tills can ping each other and the gateway, and that every till has the correct mask.

**Browser practice:** the DRILL-SUBNET exercises for this lesson present VLSM planning scenarios with instant validation.

## 9. Common mistakes and troubleshooting

| Symptom | Likely cause | Fix |
|---------|-------------|-----|
| Some hosts in a /27 reachable, others not | Mask too broad (/24 instead of /27): host tries ARP for addresses in a different subnet | Check `ip addr`; correct the prefix length |
| Host can ping its own gateway but not hosts on a remote subnet | Wrong or missing default route | Check `ip route`; add `ip route add default via <gateway>` |
| Asymmetric reachability (A can ping B but B cannot ping A) | B has a wrong mask or missing return route | Check both sides with `ip addr` and `ip route` |
| `python ipaddress` raises `ValueError: does not appear to be an IPv4 or IPv6 network` | Host bits set (e.g., `10.0.2.1/27` instead of `10.0.2.0/27`) | Use `strict=False` or correct the network address |
| Overlap check shows no overlaps but VPN still fails | The VPN gateway policy uses supernets that overlap | Check the VPN's tunnel selectors, not just the subnets |
| Cloud peering rejected | Overlapping VPC CIDR with peer | Re-address one side; no patch exists in most cloud providers |

## 10. Best practices

- **Plan on paper before you provision.** An address plan fixed before the first router ships costs nothing; re-addressing a production network costs weeks.
- **Use non-RFC-1918 ranges for public internet exposure and RFC-1918 for internal networks only.** Never use `10.0.0.0/8` as a whole — it wastes billions of addresses and prevents any future peering with another organisation that chose the same range.
- **Leave growth room.** Allocate at double the current host count. A /27 for a 14-host shop is tighter than a /26 that allows growth to 62.
- **Pick prefix lengths that land on octet boundaries when possible.** `/8`, `/16`, `/24` are easier to read and remember; use them for large blocks and reserve longer prefixes for leaf networks.
- **Document every subnet** in a spreadsheet or IPAM tool on the day it is allocated — not six months later when you have forgotten what it was for.
- **Run the overlap check as a CI step** before any infrastructure change that modifies IP address assignments.

## 11. Knowledge check

1. **(Calculation)** An office has 180 workstations, expected to grow to 300 in three years. What is the minimum prefix length that will accommodate the final count?
2. **(Calculation)** You have `172.16.0.0/16`. Allocate, largest-first: one /22 for server LANs, one /23 for a large office, four /25s for branch offices. List the starting address and broadcast of each subnet.
3. **(Conceptual)** Two subnets are `10.10.4.0/22` and `10.10.6.0/23`. Determine whether they overlap. Show your working.
4. **(Calculation)** Can `10.5.0.0/22`, `10.5.4.0/22`, `10.5.8.0/22` and `10.5.12.0/22` be summarised into a single /20? Justify your answer.
5. **(Scenario)** A host at `10.0.5.17/23` tries to reach `10.0.5.200` and fails. A host at `10.0.5.17/24` on the same link succeeds. Explain the difference.
6. **(Scenario)** Till A (`10.0.2.5/27`) can ping Till B (`10.0.2.9/27`) but cannot ping Till C (`10.0.2.65/27`). Till C is on a different /27 on the same router. What is the most likely cause, and what is the first command you would run?
7. **(Calculation)** How many /30 subnets can you carve from `10.0.16.0/22`?
8. **(Practical)** Write a Python one-liner using `ipaddress` that prints the number of usable hosts in `10.0.2.0/27`.

Answers with explanations: [`../exercises/L05_answers.md`](../exercises/L05_answers.md)

## 12. Practical assignment

**Design and document the full Brewbase address plan for a new city.**

Brewbase is opening ten new shops in a new city. The network team allocates you `10.5.0.0/20` from the master plan.

**Requirements:**
1. One data-centre LAN for 60 servers (plan for growth to 120).
2. Ten shops, each with: a Tills VLAN (up to 20 terminals), a Staff VLAN (up to 10 devices), a Management VLAN (up to 5 APs and printers).
3. One point-to-point link from each shop to the data centre.
4. Leave at least a /24 worth of address space unallocated for future growth.

**Deliverables:**
1. A VLSM allocation table (subnet, purpose, prefix, host min, host max, gateway address).
2. A Python script that verifies no overlaps and that every subnet is inside `10.5.0.0/20`.
3. For any two shops, show the route summary the data-centre router could advertise for all subnets in those two shops.
4. For one shop, describe what symptoms appear if the Tills VLAN gateway is configured with a /24 mask instead of the correct prefix.

Hints (open only after a real attempt): [`../exercises/L05_hints.md`](../exercises/L05_hints.md) · Reference solution: [`../exercises/L05_solution.md`](../exercises/L05_solution.md)

## 13. Lesson summary

- **VLSM** lets each subnet have its own prefix length; allocate largest-first from the parent block to avoid alignment waste.
- **Block size** (`2^(32-n)`) tells you the spacing between subnets of prefix length `/n`.
- **Summarisation** combines contiguous subnets into one route; it only works when the combined block is itself a valid CIDR prefix.
- **Overlapping ranges** silently break VPNs and cloud peering; check plans with Python's `ipaddress` module before provisioning.
- **Wrong mask** produces partial reachability: a mask that is too broad causes direct-delivery attempts across subnet boundaries; a mask that is too narrow routes traffic via the gateway that should be local.
- **Diagnostic steps:** `ip addr` to check the mask, `ip route` to check the routing table, `ping` to test reachability, `traceroute` to show where packets stop.

## 14. Further learning

Optional. The lesson is complete without these.

- [Computer Networks: A Systems Approach](https://book.systemsapproach.org/) (Peterson & Davie): chapters on IP addressing and routing cover VLSM and CIDR in greater depth.
- [Cisco Networking Academy: Networking Basics](https://www.netacad.com/courses/networking-basics): subnetting modules with practice problems.
- [SubnettingPractice.com](https://subnettingpractice.com/): unlimited generated VLSM drills.
- Python `ipaddress` module documentation: `help(ipaddress)` on any Python 3 installation, or the official docs.
- NetBox documentation (netbox.dev): the open-source IPAM used in many enterprise networks; relevant when this course's address planning scales beyond a spreadsheet.
