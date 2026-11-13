# C16-L08 Virtual networks, subnets and routing from first principles: knowledge check answers

1. **(b) A route to an internet gateway plus a public address.** Names and sizes mean nothing to the network. A subnet is public when its route table sends `0.0.0.0/0` to an internet gateway and the resource has a public address (and the firewall allows the traffic).

2. **(b) Local.** Both rows match `10.30.16.10`, but `/16` is longer than `/0`, so the longest-prefix match picks the local route.

3. **Usable addresses.** /24 has 256 addresses, 256 - 5 = **251**. /22 has 1,024, so **1,019**. /28 has 16, so **11**. (On a provider that reserves four, as Google Cloud does in a primary range, the answers are 252, 1,020 and 12; check the provider's documentation.)

4. **Not valid.** A /22 holds 1,024 addresses = four values of the third octet, so valid starts are multiples of 4 in the third octet: ... 16, 20, 24 ... `10.30.18.0` is not a multiple of 4, so it has host bits set. The nearest valid blocks are **`10.30.16.0/22`** (below) and **`10.30.20.0/22`** (above).

5. **NAT direction.** When a private instance sends a packet, the NAT gateway rewrites the source to its own public address and port and stores a **mapping** between the two. The **reply** arrives at that public address and port, the gateway finds the mapping and rewrites the destination back to the private instance. A packet that arrives from outside with no mapping matches nothing and is dropped, so nobody outside can start a connection to the private instance.

6. **Package download fails.** In order: (1) the route table of the instance's subnet: is there a `0.0.0.0/0` route to a NAT gateway (or NAT instance)? (2) the NAT gateway itself: is it in a public subnet whose table routes to the internet gateway, is it healthy, does it have a public address? (3) the firewall layers (security group egress, subnet ACL, host firewall) and DNS resolution (`getent hosts archive.ubuntu.com`). Then test by IP address and by name to separate routing from DNS.

7. **Overlapping `10.0.0.0/16`.** A router cannot tell which `10.0.5.7` is meant, so peering or VPN between them is impossible or refused. Ways out: renumber one network (rebuild its resources in a new, non-overlapping range, the clean fix); or connect through a NAT or proxy layer that translates one side (works for a few services, fragile and complex). A temporary third answer is to publish only specific services through a private endpoint (L10) instead of connecting the networks.

8. **Namespace commands.**
   ```bash
   sudo ip netns add c16-db
   sudo ip netns exec c16-db ip link set lo up
   # cable from the router namespace: ends r-db (router) and d-eth (db)
   sudo ip link add r-db type veth peer name d-eth
   sudo ip link set r-db netns c16-rtr; sudo ip link set d-eth netns c16-db
   sudo ip netns exec c16-db ip addr add 10.10.3.10/24 dev d-eth
   sudo ip netns exec c16-db ip link set d-eth up
   sudo ip netns exec c16-db ip route add default via 10.10.3.1
   ```
   The router also needs the other end of the cable up with `10.10.3.1/24` on `r-db` (the gateway address the default route names), and `ip_forward=1` (already set). For a private data tier it needs **no** masquerade rule and the host gets no route to `10.10.3.0/24`.
