# C04-L05 Knowledge check: answers

All subnet calculations below were verified with Python's `ipaddress` module.

1. **/23 (512 addresses, 510 usable).** 300 hosts need at least 2⁹ = 512 addresses (2⁸ = 256 is too few). The prefix length is 32 − 9 = /23. A /23 provides 510 usable host addresses, which comfortably covers 300.

2. **Allocation from `172.16.0.0/16` (largest-first):**

   | Subnet | Purpose | Prefix | First host | Broadcast |
   |--------|---------|--------|-----------|-----------|
   | A | Server LANs | 172.16.0.0/22 | 172.16.0.1 | 172.16.3.255 |
   | B | Large office | 172.16.4.0/23 | 172.16.4.1 | 172.16.5.255 |
   | C | Branch 1 | 172.16.6.0/25 | 172.16.6.1 | 172.16.6.127 |
   | D | Branch 2 | 172.16.6.128/25 | 172.16.6.129 | 172.16.6.255 |
   | E | Branch 3 | 172.16.7.0/25 | 172.16.7.1 | 172.16.7.127 |
   | F | Branch 4 | 172.16.7.128/25 | 172.16.7.129 | 172.16.7.255 |

   Allocating largest-first (the /22 before the /23 before the /25s) keeps each subnet aligned on its block boundary.

3. **They overlap.** `10.10.4.0/22` covers `10.10.4.0` through `10.10.7.255` (block size 1024, four /24s). `10.10.6.0/23` covers `10.10.6.0` through `10.10.7.255` (block size 512, two /24s). The range `10.10.6.0–10.10.7.255` is inside both. Python confirms: `ipaddress.ip_network('10.10.4.0/22').overlaps(ipaddress.ip_network('10.10.6.0/23'))` → `True`.

4. **Yes.** The four /22 subnets start at `10.5.0.0`, `10.5.4.0`, `10.5.8.0` and `10.5.12.0`. Together they cover `10.5.0.0` through `10.5.15.255`, which is exactly `10.5.0.0/20` (block size 4096 = 2¹²). `10.5.0.0` has all host bits in a /20 clear, so it is a valid /20 network address.

5. **The /23 host believes `10.0.5.200` is on a different network; the /24 host believes it is local.**
   - `10.0.5.17/23` has network address `10.0.4.0` (the /23 containing `10.0.4.0–10.0.5.255`). `10.0.5.200` is inside that range, so the host tries to deliver it directly — but if `10.0.5.200` is actually on a different physical segment, there is no ARP reply and the packet is dropped.
   - `10.0.5.17/24` has network `10.0.5.0`; `10.0.5.200` is inside the same /24, so direct delivery works.

6. **The most likely cause is a missing or wrong default route on Till A, or a routing problem on the router for the second /27.** Till A (`10.0.2.5/27`) and Till C (`10.0.2.65/27`) are on different subnets; traffic must go via the router. The first command to run is `ip route show` on Till A to check whether it has a default route and that the gateway address is correct. If the route is present, check with `traceroute 10.0.2.65` where the packet stops.

7. **256.** `10.0.16.0/22` contains 2^(32−22) = 1024 addresses. Each /30 uses 4 addresses. 1024 ÷ 4 = **256** /30 subnets.

8. **`print(ipaddress.ip_network('10.0.2.0/27').num_addresses - 2)`** → **30**. `num_addresses` counts all 32 addresses in the block; subtract 2 for network and broadcast.
