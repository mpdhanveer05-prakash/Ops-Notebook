# summary: client h1 and server h2 joined by one cable, offloads off (C04-LAB11)
#   h1 eth0 10.11.0.10/24  fd00:11::10/64   <-------->   h2 eth0 10.11.0.20/24  fd00:11::20/64
#   Segmentation offloads (TSO/GSO/GRO) are switched off on both ends so that captures show
#   real on-the-wire segment sizes (at most one MSS) instead of 64 KB "super segments".
# Used with: sudo NETLAB_TOPOLOGY_PATH="$PWD/files" netlab up tcp-pair
nl_node h1
nl_node h2
nl_link h1 eth0 h2 eth0
nl_addr h1 eth0 10.11.0.10/24
nl_addr h2 eth0 10.11.0.20/24
nl_addr h1 eth0 fd00:11::10/64
nl_addr h2 eth0 fd00:11::20/64
if command -v ethtool >/dev/null 2>&1; then
  for n in h1 h2; do
    ip netns exec "$n" ethtool -K eth0 tso off gso off gro off >/dev/null 2>&1 || true
  done
fi
