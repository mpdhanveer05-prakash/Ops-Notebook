# C04-L04 Practical assignment: reference solution

## 1. Dividing 10.20.0.0/22 into four equal /24 subnets

A /22 has 10 host bits (32−22=10 → 1024 addresses). Divided into four equal parts: each has 10−2=8 host bits = /24 (256 addresses each).

| Subnet | Network address | Broadcast | First host | Last host | Mask |
|---|---|---|---|---|---|
| 1 | 10.20.0.0 | 10.20.0.255 | 10.20.0.1 | 10.20.0.254 | 255.255.255.0 |
| 2 | 10.20.1.0 | 10.20.1.255 | 10.20.1.1 | 10.20.1.254 | 255.255.255.0 |
| 3 | 10.20.2.0 | 10.20.2.255 | 10.20.2.1 | 10.20.2.254 | 255.255.255.0 |
| 4 | 10.20.3.0 | 10.20.3.255 | 10.20.3.1 | 10.20.3.254 | 255.255.255.0 |

Verify with `ipcalc 10.20.0.0/22` and then each /24.

## 2. Python subnet calculator

```python
#!/usr/bin/env python3
import ipaddress, sys

if len(sys.argv) != 2:
    print("Usage: subnet.py <CIDR>")
    sys.exit(1)

net = ipaddress.ip_network(sys.argv[1], strict=False)
hosts = list(net.hosts())

print(f"Network:      {net.network_address}/{net.prefixlen}")
print(f"Broadcast:    {net.broadcast_address}")
print(f"Mask:         {net.netmask}")
print(f"First host:   {hosts[0] if hosts else 'N/A'}")
print(f"Last host:    {hosts[-1] if hosts else 'N/A'}")
print(f"Usable hosts: {len(hosts)}")
```

Example output for `python3 subnet.py 10.20.0.0/22`:
```
Network:      10.20.0.0/22
Broadcast:    10.20.3.255
Mask:         255.255.252.0
First host:   10.20.0.1
Last host:    10.20.3.254
Usable hosts: 1022
```

## 3. Local vs remote on the course VM

Typical course VM interface: `eth0` with `10.1.0.25/24`.

| Destination | eth0 AND /24 result | Host network | Same? | Decision |
|---|---|---|---|---|
| 10.1.0.1 (gateway) | 10.1.0.0 | 10.1.0.0 | Yes | Direct ARP |
| 8.8.8.8 | 8.8.8.0 | 10.1.0.0 | No | Via 10.1.0.1 |
| 127.0.0.1 | — | lo interface | Yes (loopback) | Loopback |

```bash
ip route get 8.8.8.8
# 8.8.8.8 via 10.1.0.1 dev eth0 src 10.1.0.25
# → "via 10.1.0.1" confirms the destination is remote
ip route get 10.1.0.1
# 10.1.0.1 dev eth0 src 10.1.0.25
# → no "via" means direct delivery on the same subnet
```

## Marking notes

- Subnet table must have correct network address, broadcast, and usable range; arithmetic errors in first/last host are acceptable if the method is correct.
- Python solution must use `ipaddress` module; must handle edge cases (/32 and /31 have no or 2 hosts).
- Route table explanation must correctly identify "via = remote gateway" vs. "no via = local subnet".
