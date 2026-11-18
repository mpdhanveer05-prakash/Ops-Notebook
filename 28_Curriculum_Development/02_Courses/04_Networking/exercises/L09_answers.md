# C04-L09 Knowledge check: answers

1. **b) Source NAT; rewrites the source IP/port in outbound packets.** SNAT changes the source address of packets leaving the private network, allowing multiple hosts to share a single public IP.

2. **c) PREROUTING.** DNAT must run before the routing decision, because the routing decision uses the (rewritten) destination IP. POSTROUTING runs after routing is decided, so DNAT there would have no effect on routing.

3. **c) To match return packets to the original flow and reverse the address translation automatically.** Without conntrack, the router would not know which internal host a return packet belongs to, since multiple internal hosts may share the same public IP and port space.

4. **c) New connections fail because they cannot be tracked.** When the conntrack table is full, the kernel drops new connection-initiation packets (SYN, DNS queries, etc.). Existing tracked connections continue to work until they expire.

5. **b) SNAT uses a fixed source IP; masquerade automatically uses the current outgoing interface IP.** Masquerade is a dynamic SNAT that queries the interface's IP at rule evaluation time, making it suitable for interfaces with DHCP-assigned (dynamic) addresses.

6. **c) `conntrack -L`.** This command reads the kernel's nf_conntrack table. `ss -tn` shows socket states from the socket perspective but not the conntrack NAT translation details.

7. **c) By adding a DNAT rule in the iptables nat table.** Docker creates rules in the `DOCKER` chain of the `nat` table. Inspect with `iptables -t nat -L DOCKER -n`.

8. **b) 5.6.7.8.** SNAT replaces the source IP with the router's public IP before the packet reaches the internet. The server never sees the private `10.x.x.x` address — that is the whole point of SNAT.
