# L07 knowledge check answers

1. **(c) r1 must have IP forwarding enabled.** Linux does not forward packets by default. The kernel drops any packet addressed to someone else unless `net.ipv4.ip_forward=1` is set in that namespace. The interfaces and addresses alone are not enough.

2. **10.7.3.128/25 wins** by longest-prefix match. The address 10.7.3.200 falls in the upper half of 10.7.3.0/24 (200 ≥ 128), so it matches 10.7.3.128/25. That prefix is more specific (/25 is longer) than /24, /16 and /0, so it wins regardless of the other routes' metrics.

3. **The return path is missing on r2.** The ping from h1 reaches h3 (the forward path works). h3 builds a reply to 10.7.1.10 and sends it to its gateway r2. r2 has no route to 10.7.1.0/24 and no default route pointing back through the transit link, so it drops the reply. Evidence: `tcpdump` on h3 shows requests arriving and replies leaving; `tcpdump` on r2's eth0 shows those replies being dropped (they never emerge from eth0 towards r1).

4. **TTL 62.** Linux starts at 64. r1 decrements it to 63 (and builds a new Ethernet frame before forwarding). r2 decrements it to 62 (same). h3 receives TTL 62. Formula: 64 − (number of router hops) = 64 − 2 = 62.

5. **Hop 2 shows 10.7.12.2**, which is r2's eth0 address on the transit link 10.7.12.0/30, not 10.7.3.1 (r2's shop-side eth1). traceroute shows the address of the interface that *sent* the ICMP time-exceeded message. When a packet with TTL=1 arrives at r2's eth0 and is decremented to 0, r2 sends the ICMP reply from that same interface.

6. **Static routing does not react to failures.** If the link between r1 and r2 goes down, the route `10.7.3.0/24 via 10.7.12.2` remains in r1's table. Packets are forwarded to the now-dead next hop and silently discarded. No alarm fires. A routing protocol such as OSPF would detect the link loss within seconds and remove the route automatically.

7. **OSPF** is used inside a single organisation (intra-domain). It is a link-state protocol: every router floods a description of its links to all others and independently computes shortest paths with Dijkstra's algorithm. **BGP** is used between organisations (inter-domain). It is a path-vector protocol: routers exchange prefixes with the list of autonomous systems on each path and choose routes by policy (business relationships) first.

8. **`ip -n r1 route get 10.7.3.10`** (or `ip netns exec r1 ip route get 10.7.3.10`). This runs the kernel's own routing lookup in r1's namespace and prints the matching route, next hop and outgoing interface. It is the most reliable way to verify what will actually be used before you send any traffic.
