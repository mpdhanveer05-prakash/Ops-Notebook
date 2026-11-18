# C04-L03 Knowledge check: answers

1. **c) 1500 bytes.** Standard Ethernet MTU is 1500 bytes for the payload. The full frame is up to 1518 bytes (including headers and FCS), or 1522 bytes with an 802.1Q VLAN tag. Jumbo frames extend this to 9000 bytes but must be enabled on all devices.

2. **c) Floods the frame to all ports except the source port.** This is called unknown-unicast flooding. The switch cannot drop the frame because the destination might be reachable; it sends it everywhere and learns the reply.

3. **b) 0x0800.** EtherType 0x0800 means IPv4. 0x0806 is ARP, 0x86DD is IPv6, and 0x8100 is an 802.1Q VLAN tag.

4. **c) The ARP cache.** The kernel stores IP→MAC mappings in the ARP cache (also called the neighbour table). `ip neigh show` displays it. Entries expire after a configurable timeout (typically 60–300 s on Linux).

5. **c) ff:ff:ff:ff:ff:ff.** An ARP request must be received by every host on the LAN so that the target can respond. The only way to reach all devices is to use the Ethernet broadcast address.

6. **c) `ip neigh show`.** On modern Linux this is the preferred command. `arp -n` also works but is deprecated. `ip route show` shows the routing table, not the ARP cache.

7. **b) The gateway's MAC.** The destination IP (10.2.0.5) is on a different subnet, so the host knows it must send the frame to its gateway (default route). The frame's destination MAC is therefore the gateway's MAC, while the IP packet inside still has 10.2.0.5 as the destination IP.

8. **c) An unsolicited ARP reply a host sends to announce its own IP→MAC mapping.** Used by high-availability systems (keepalived, Corosync) after IP failover, and by hypervisors after VM migration, so the network updates its caches immediately.
