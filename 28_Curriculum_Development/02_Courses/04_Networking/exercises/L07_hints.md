# L07 hints

## Knowledge check hints

1. **Q1 (IP forwarding):** think about which sysctl controls forwarding and what the kernel does to packets addressed to someone else when forwarding is off.

2. **Q2 (longest-prefix match):** list every prefix that contains 10.7.3.200 and pick the one with the greatest prefix length.

3. **Q3 (ping works one way):** run `traceroute` from both ends and use `tcpdump` on each namespace to see where packets stop appearing.

4. **Q4 (TTL calculation):** Linux starts pings at TTL 64. Count the router hops in the topology.

5. **Q5 (traceroute hop):** each hop shows the address of the interface that *sent* the ICMP time-exceeded message. Which interface on r2 faces r1?

6. **Q6 (static routing failure modes):** think about what happens to a static route entry when the physical link it points at goes down.

7. **Q7 (OSPF vs BGP):** remember the two key words: *link-state* (OSPF) and *path-vector* (BGP). The boundary that matters is the autonomous system.

8. **Q8 (`ip route get`):** the command you want is exactly `ip route get <destination>` and it must be run inside the namespace (use `ip -n <ns>` or `ip netns exec <ns>`).

## Lab hints

**Namespace creation:** `sudo ip netns add <name>` creates the namespace; `ip netns list` lists them; `ip netns exec <ns> <cmd>` runs a command inside one.

**veth pairs:** a veth pair is two virtual interfaces connected back-to-back. Create both in one command and then move one end into each namespace: `ip link add <name1> type veth peer name <name2>`, then `ip link set <name2> netns <ns>`.

**Interface names inside a namespace:** once you move an interface into a namespace it disappears from the host. Use `ip -n <ns> link show` to see what is inside.

**IP forwarding per namespace:** `sysctl` settings are per-namespace. Set it explicitly: `ip netns exec r1 sysctl -w net.ipv4.ip_forward=1`. Verify with: `ip netns exec r1 sysctl net.ipv4.ip_forward`.

**Route not working:** run `ip -n <ns> route get <dest>` before pinging. If it says "Network is unreachable", the route is missing.

**Missing return path:** if h1 can ping h3 but h3 cannot ping h1, check `ip -n r2 route`. r2 must have a path back to 10.7.1.0/24.
