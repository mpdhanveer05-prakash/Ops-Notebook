# C04-L04 Practical assignment: hints

<details><summary>Hint 1: dividing a /22 into four equal subnets</summary>

A /22 has 2 host bits more than a /24. To split into four equal parts, add 2 to the prefix: /22 + 2 = /24. So the four subnets are four consecutive /24 blocks. For 10.20.0.0/22: the blocks are 10.20.0.0/24, 10.20.1.0/24, 10.20.2.0/24, 10.20.3.0/24.
</details>

<details><summary>Hint 2: Python ipaddress module</summary>

```python
import ipaddress, sys
net = ipaddress.ip_network(sys.argv[1])
hosts = list(net.hosts())
print("Network:", net.network_address)
print("Broadcast:", net.broadcast_address)
print("First usable:", hosts[0])
print("Last usable:", hosts[-1])
print("Usable count:", len(hosts))
```
</details>

<details><summary>Hint 3: checking local vs remote with ip route get</summary>

`ip route get 8.8.8.8` asks the kernel "which route would you use for this destination?" and shows the gateway. If the output contains `via`, the destination is remote. If not (or if it says `dev lo` for loopback), it is local.
</details>
