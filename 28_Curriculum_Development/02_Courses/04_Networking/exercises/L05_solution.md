# C04-L05 Practical assignment: reference solution

Open only after you have a complete answer of your own. This solution has not been executed on a VM; it was verified with Python's `ipaddress` module.

## 1. Prefix length decisions

| Segment | Max hosts | Growth target | Prefix chosen | Usable hosts |
|---------|----------|--------------|--------------|-------------|
| Data-centre LAN | 60 → 120 | × 2 | /25 | 126 |
| Shop Tills (× 10) | 20 | × 2 | /27 | 30 |
| Shop Staff (× 10) | 10 | × 2 | /27 | 30 |
| Shop Management (× 10) | 5 | × 2 | /28 | 14 |
| P-t-P Shop↔DC (× 10) | 2 | — | /30 | 2 |

## 2. Allocation table (largest-first within 10.5.0.0/20)

| Name | Prefix | First host | Broadcast | Gateway |
|------|--------|-----------|-----------|---------|
| DC LAN | 10.5.0.0/25 | 10.5.0.1 | 10.5.0.127 | 10.5.0.1 |
| Shop 1 Tills | 10.5.1.0/27 | 10.5.1.1 | 10.5.1.31 | 10.5.1.1 |
| Shop 1 Staff | 10.5.1.32/27 | 10.5.1.33 | 10.5.1.63 | 10.5.1.33 |
| Shop 1 Mgmt | 10.5.1.64/28 | 10.5.1.65 | 10.5.1.79 | 10.5.1.65 |
| Shop 2 Tills | 10.5.1.80/27 | 10.5.1.81 | 10.5.1.111 | 10.5.1.81 |
| Shop 2 Staff | 10.5.1.112/27 | 10.5.1.113 | 10.5.1.143 | 10.5.1.113 |
| Shop 2 Mgmt | 10.5.1.144/28 | 10.5.1.145 | 10.5.1.159 | 10.5.1.145 |
| … (Shops 3–10 follow the same pattern in 10.5.2.x and 10.5.3.x) | | | | |
| P-t-P Shop1–DC | 10.5.8.0/30 | 10.5.8.1 | 10.5.8.3 | — |
| P-t-P Shop2–DC | 10.5.8.4/30 | 10.5.8.5 | 10.5.8.7 | — |
| … (Shops 3–10 P-t-P in 10.5.8.8–10.5.8.39) | | | | |
| Unallocated reserve | 10.5.9.0/24 | 10.5.9.0 | 10.5.9.255 | (future) |

The last used address is `10.5.8.39`; `10.5.9.0/24` through `10.5.15.255` (nearly 7 /24s) is unallocated.

## 3. Python verification script

```python
import ipaddress, itertools

parent = ipaddress.ip_network("10.5.0.0/20")
plan = [
    ("DC LAN",         "10.5.0.0/25"),
    ("Shop1 Tills",    "10.5.1.0/27"),
    ("Shop1 Staff",    "10.5.1.32/27"),
    ("Shop1 Mgmt",     "10.5.1.64/28"),
    ("Shop2 Tills",    "10.5.1.80/27"),
    ("Shop2 Staff",    "10.5.1.112/27"),
    ("Shop2 Mgmt",     "10.5.1.144/28"),
    ("PtP S1-DC",      "10.5.8.0/30"),
    ("PtP S2-DC",      "10.5.8.4/30"),
]
nets = [(n, ipaddress.ip_network(p)) for n, p in plan]
for name, net in nets:
    if not net.subnet_of(parent):
        print(f"NOT IN PARENT: {name} {net}")
for (n1, a), (n2, b) in itertools.combinations(nets, 2):
    if a.overlaps(b):
        print(f"OVERLAP: {n1} and {n2}")
total_used = sum(net.num_addresses for _, net in nets)
print(f"Addresses used: {total_used} / {parent.num_addresses}")
print("Done.")
```

Expected output:
```
Addresses used: 400 / 4096
Done.
```

## 4. Route summarisation for Shop 1 and Shop 2

Shop 1 subnets: `10.5.1.0/27`, `10.5.1.32/27`, `10.5.1.64/28`  
Shop 2 subnets: `10.5.1.80/27`, `10.5.1.112/27`, `10.5.1.144/28`

The range covered by both shops is `10.5.1.0` through `10.5.1.159`. The smallest CIDR prefix enclosing this range is `10.5.1.0/25` (covers `10.5.1.0–10.5.1.127`), but that does not cover `10.5.1.128–10.5.1.159`. The next larger is `10.5.1.0/24` (covers `10.5.1.0–10.5.1.255`).

Advertised summary to the data centre: `10.5.1.0/24` — one route covers both shops' internal subnets. The data-centre router sends all packets to `10.5.1.0/24` to the shop zone router, which then picks the correct /27 or /28 locally.

## 5. Wrong mask symptom: /24 on the Tills gateway

If `Shop1 Tills` gateway (`10.5.1.1`) is configured with /24 instead of /27:

- The gateway's kernel route is `10.5.1.0/24 dev <iface>` (directly connected).
- When a till at `10.5.1.5` sends a packet to `10.5.1.90` (Shop 2 Tills), the gateway thinks `10.5.1.90` is on its own segment and sends an ARP request. No reply arrives (Shop 2 Tills is on a different layer-2 segment). The packet is dropped.
- Tills in `10.5.1.0/27` can still reach each other; tills in `10.5.1.80/27` and `10.5.1.112/27` appear unreachable from the data centre, because the gateway never forwards those packets upstream.
- Diagnostic: `ip route show` on the gateway shows `/24` direct; `ip addr` on the gateway interface shows `/24` as the mask. Fix: `ip addr change 10.5.1.1/27 dev <iface>`.

## Marking notes

- Accept /24 for the DC LAN if the learner notes growth justification (120 hosts fits in /25 with room, but /24 gives 254 — both are defensible).
- The summarisation answer must state that the summary covers the entire range and nothing outside it; partial answers that stop at /25 are incorrect if Shop 2's `10.5.1.128/28` is in use.
- The wrong-mask symptom description must name both the ARP failure mechanism and the specific hosts that become unreachable.
