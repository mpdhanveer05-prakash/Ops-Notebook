# C04-L05 Practical assignment: hints

Open one hint at a time.

<details><summary>Hint 1: choosing prefix lengths</summary>

Work out the minimum prefix length for each segment type:
- 60 servers with growth to 120 → need 128 addresses → /25 (126 usable). Note a /25 fits 126 hosts, which is tight; consider /24 for more growth room.
- 20 tills with growth room → 32 addresses → /27 (30 usable). If you want growth beyond 30, use /26.
- 10 staff with growth room → 16 addresses → /28 (14 usable). For safety use /27.
- 5 management devices → 8 addresses → /29 (6 usable). For safety use /28.
- Point-to-point: exactly 2 hosts → /30.

Sort all required subnets largest-to-smallest before you allocate.
</details>

<details><summary>Hint 2: allocating from 10.5.0.0/20</summary>

`10.5.0.0/20` covers `10.5.0.0` through `10.5.15.255` (4096 addresses). Start allocating from `10.5.0.0` upwards, largest-first. After placing the data-centre /24 (or /25), place all ten shop /27 tills, then all ten shop /27 staff, then all ten shop /28 management, then all ten /30 point-to-point links. Keep a running pointer to the next free address.
</details>

<details><summary>Hint 3: writing the Python overlap check</summary>

```python
import ipaddress, itertools

parent = ipaddress.ip_network("10.5.0.0/20")
subnets = [
    # fill in your allocations here, e.g.:
    # ("DC LAN", "10.5.0.0/24"),
]
nets = [(name, ipaddress.ip_network(prefix)) for name, prefix in subnets]

for name, net in nets:
    if not net.subnet_of(parent):
        print(f"NOT IN PARENT: {name} {net}")

for (n1, a), (n2, b) in itertools.combinations(nets, 2):
    if a.overlaps(b):
        print(f"OVERLAP: {n1} ({a}) and {n2} ({b})")

print("Check done.")
```
</details>

<details><summary>Hint 4: route summarisation</summary>

For two shops to summarise their subnets into one route, the combined address range must be a valid CIDR block. Example: if Shop 1 uses `10.5.1.0/27`, `10.5.1.32/27`, `10.5.1.64/28` and Shop 2 uses `10.5.1.96/27`, `10.5.1.128/27`, `10.5.1.160/28`, check whether these six subnets together fit in a /22 or a /23 by computing the range from the first address to the last.
</details>

<details><summary>Hint 5: wrong mask symptom description</summary>

If the Tills VLAN gateway is configured /24 instead of the correct /27: its kernel route will show the whole /24 as directly connected. It will try to ARP for hosts in other shops' tills VLANs (also in the /24) instead of sending traffic to the upstream router. You will see ARP requests that never get replies, and the gateway will be unreachable from tills that are on the correct /27 and expect to reach the gateway via the layer-2 segment only.
</details>
