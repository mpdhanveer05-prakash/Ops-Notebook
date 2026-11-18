# summary: dual-stack router r1 with two hosts and fixed MACs (C04-LAB06)
#
#   h1 eth0 ---------------- eth1  r1  eth2 ---------------- eth0 h2
#   10.6.1.10/24         10.6.1.1/24     10.6.2.1/24         10.6.2.10/24
#   SLAAC (from radvd)   fd00:6:0:1::1   fd00:6:0:2::1       SLAAC (from radvd)
#
# MAC addresses are fixed so that the SLAAC (modified EUI-64) addresses are predictable:
#   h1 eth0 02:00:00:06:01:10 -> fd00:6:0:1:0:ff:fe06:110   r1 eth1 02:00:00:06:01:01 -> fe80::ff:fe06:101
#   h2 eth0 02:00:00:06:02:10 -> fd00:6:0:2:0:ff:fe06:210   r1 eth2 02:00:00:06:02:01 -> fe80::ff:fe06:201
# IPv4 is fully configured. IPv6 on the hosts is left for the lab: they only have link-local addresses until
# radvd runs in r1.

# lab6_mac NODE IF MAC : change a MAC address (the link must be down while it changes; its link-local address
# is then rebuilt from the new MAC when the link comes back up).
lab6_mac() {
  ip -n "$1" link set "$2" down
  ip -n "$1" link set "$2" address "$3"
  ip -n "$1" link set "$2" up
}

nl_node r1
nl_node h1
nl_node h2
nl_link h1 eth0 r1 eth1
nl_link h2 eth0 r1 eth2
lab6_mac h1 eth0 02:00:00:06:01:10
lab6_mac r1 eth1 02:00:00:06:01:01
lab6_mac h2 eth0 02:00:00:06:02:10
lab6_mac r1 eth2 02:00:00:06:02:01

# Hosts: accept router advertisements even if the namespace started with forwarding switched on.
for h in h1 h2; do
  ip netns exec "$h" sysctl -qw net.ipv6.conf.eth0.accept_ra=2
done

nl_addr r1 eth1 10.6.1.1/24
nl_addr r1 eth2 10.6.2.1/24
nl_addr h1 eth0 10.6.1.10/24
nl_addr h2 eth0 10.6.2.10/24
# Router IPv6 addresses are static; nodad skips Duplicate Address Detection so they are usable at once.
ip -n r1 addr add fd00:6:0:1::1/64 dev eth1 nodad
ip -n r1 addr add fd00:6:0:2::1/64 dev eth2 nodad
nl_forwarding r1
nl_route h1 default 10.6.1.1
nl_route h2 default 10.6.2.1
