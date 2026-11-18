# C04-L06 Knowledge check: answers

All address calculations below were checked with Python's `ipaddress` module.

1. **c) `2001:db8:0:0:1::`.** After dropping leading zeros the address is `2001:db8:0:0:1:0:0:0`. There are two zero runs: groups 3-4 (two groups) and groups 6-8 (three groups). The longest run is compressed, so the trailing three groups become `::` and the earlier `0:0` stays. Option a uses `::` twice, which is never allowed; b compresses the shorter run; d has nine groups' worth of digits and is invalid.

2. **`fd00:0006:0000:0002:0000:0000:0000:0001`.** Five groups are visible (`fd00`, `6`, `0`, `2`, `1`), so `::` stands for three zero groups. Pad every group to four digits.

3. **Link-local, global unicast, unique local, multicast.**
   - `fe80::1c2b:3aff:fe11:2` starts with `fe80`: link-local (valid on one link only). The `ff:fe` in the middle hints that it was built with EUI-64 from a MAC.
   - `2a02:c7f:1234::5` starts with hex digit 2, inside `2000::/3`: global unicast.
   - `fd5e:91a2:7c00:4::20` starts with `fd`: unique local (with a properly random-looking prefix).
   - `ff02::2` starts with `ff`: multicast, link scope, the all-routers group.

4. **65,536 subnets; the subnet with ID 30 is `2001:db8:4b00:1e::/64`.** A /48 leaves 64 - 48 = 16 bits of subnet ID, 2¹⁶ = 65,536. The subnet ID is the fourth group; 30 in hex is `1e`.

5. **`fd00:6:0:2:0:ff:fe06:210`, solicited-node group `ff02::1:ff06:210`.** Flip the universal/local bit of the first byte (`02` becomes `00`), insert `ff:fe` between the third and fourth bytes: `00:00:00:ff:fe:06:02:10`, written as groups `0000:00ff:fe06:0210`. Append to the prefix `fd00:0006:0000:0002`. The canonical form cannot use `::` because no two zero groups are adjacent. The solicited-node group is `ff02::1:ff` plus the last 24 bits (`06:02:10`).

6. **(a) Neighbour MAC:** IPv4 broadcasts an ARP request that every host on the segment must read; IPv6 sends an ICMPv6 Neighbor Solicitation to the target's solicited-node multicast group, so normally only the target processes it, and the answer is a Neighbor Advertisement. **(b) Default router:** IPv4 gets it from DHCP (option 3) or static configuration; IPv6 learns it from Router Advertisements, using the router's link-local address as the next hop.

7. **M (managed) = 1 tells hosts to obtain addresses from a stateful DHCPv6 server.** DHCPv6 has no option for a default route, so hosts still take their default router from the Router Advertisement itself (its source address and router lifetime). If RAs stop, hosts keep their DHCPv6 address but lose their way off the link.

8. **Two things that break:** (1) Neighbor Discovery: blocking NS/NA/RS/RA (types 133-136) stops address resolution, autoconfiguration and default-router discovery on links where the filter applies. (2) Path MTU discovery: dropping Packet Too Big (type 2) creates black holes where large packets vanish because IPv6 routers do not fragment. Also traceroute (Time Exceeded, type 3) and fast failure (Destination Unreachable, type 1) stop working. **Better rule:** permit ICMPv6 types 1, 2, 3 and 4 everywhere; permit 133-136 on local links (they use hop limit 255 and never cross routers); decide on echo (128/129) by policy, often allowed with rate limiting.

9. **Happy Eyeballs.** Browsers start an IPv6 connection, and when it has not completed after about 250 ms they start IPv4 in parallel and use whichever finishes first. The broken IPv6 path costs a quarter of a second, which nobody notices. Detect it by testing each stack explicitly (`curl -6` and `curl -4`, `ping -6`), by monitoring each stack separately, or by looking at the server's logs for a sudden drop in IPv6 clients.

10. **The server listens only on IPv4.** `0.0.0.0:8080` is an IPv4-only wildcard socket, so IPv6 connection attempts get no listener (the client sees "connection refused"). Restart the service bound to `::` (for example `python3 -m http.server 8080 --bind ::`), or configure it to listen on both, and confirm `ss -ltn` shows `*:8080` (one dual-stack socket) or both `0.0.0.0:8080` and `[::]:8080`. Then check the IPv6 firewall rules too.
