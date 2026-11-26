# summary: two LANs joined by a router (C04-L07)
#   LAN A 10.0.1.0/24: h1 eth0 10.0.1.10  <-> r1 eth1 10.0.1.1
#   LAN B 10.0.2.0/24: h2 eth0 10.0.2.10  <-> r1 eth2 10.0.2.1
#   h1 and h2 use r1 as their default gateway; r1 forwards between eth1 and eth2.
nl_node r1
nl_node h1
nl_node h2
nl_link h1 eth0 r1 eth1
nl_link h2 eth0 r1 eth2
nl_addr r1 eth1 10.0.1.1/24
nl_addr r1 eth2 10.0.2.1/24
nl_addr h1 eth0 10.0.1.10/24
nl_addr h2 eth0 10.0.2.10/24
nl_forwarding r1
nl_route h1 default 10.0.1.1
nl_route h2 default 10.0.2.1
