# summary: Brewbase shop LAN, two WAN links and a data-centre LAN for the troubleshooting gauntlet (C04-L23)
#
#   shop LAN 10.23.1.0/24 (bridge br0 in sw1)          data-centre LAN 10.23.2.0/24 (bridge br0 in sw2)
#     h1  eth0 10.23.1.11  till / manager PC              lb1  eth0 10.23.2.10  HAProxy (shop.brewbase.test)
#     h2  eth0 (DHCP)      new till                       app1 eth0 10.23.2.21  web app :8080
#     r1  eth0 10.23.1.1   shop router + DHCP server      app2 eth0 10.23.2.22  web app :8080
#                                                         h3   eth0 10.23.2.50  technician laptop
#   r1 eth1 10.23.0.1/30 <-- primary WAN, MTU 1400 --> r2 eth0 10.23.0.2/30     r2 eth1 10.23.2.1 (DC gateway)
#   r1 eth2 10.23.0.5/30 <-- backup WAN, MTU 1500  --> r2 eth3 10.23.0.6/30
#   r2 eth2 10.23.3.1/24 <--> dns1 eth0 10.23.3.53   (DNS for brewbase.test)
#
# r1 drops packets that arrive on the "wrong" interface (strict reverse-path filter), like many edge routers.

# Shop LAN
nl_node sw1
nl_bridge sw1 br0
nl_node r1
nl_node h1
nl_node h2
for n in r1 h1 h2; do
  nl_link "$n" eth0 sw1 "p-$n"
  nl_attach sw1 "p-$n" br0
done
nl_addr r1 eth0 10.23.1.1/24
nl_addr h1 eth0 10.23.1.11/24
nl_route h1 default 10.23.1.1

# WAN links between the shop router r1 and the data-centre router r2
nl_node r2
nl_link r1 eth1 r2 eth0
nl_addr r1 eth1 10.23.0.1/30
nl_addr r2 eth0 10.23.0.2/30
ip -n r1 link set eth1 mtu 1400
ip -n r2 link set eth0 mtu 1400
nl_link r1 eth2 r2 eth3
nl_addr r1 eth2 10.23.0.5/30
nl_addr r2 eth3 10.23.0.6/30

# Data-centre LAN
nl_node sw2
nl_bridge sw2 br0
nl_link r2 eth1 sw2 p-r2
nl_attach sw2 p-r2 br0
nl_addr r2 eth1 10.23.2.1/24
for pair in lb1:10 app1:21 app2:22 h3:50; do
  n=${pair%%:*}
  nl_node "$n"
  nl_link "$n" eth0 sw2 "p-$n"
  nl_attach sw2 "p-$n" br0
  nl_addr "$n" eth0 "10.23.2.${pair##*:}/24"
  nl_route "$n" default 10.23.2.1
done

# DNS server segment
nl_node dns1
nl_link dns1 eth0 r2 eth2
nl_addr dns1 eth0 10.23.3.53/24
nl_addr r2 eth2 10.23.3.1/24
nl_route dns1 default 10.23.3.1

# Routing: both routers use the primary link; the backup link is up but unused.
nl_forwarding r1
nl_forwarding r2
nl_route r1 10.23.2.0/24 10.23.0.2
nl_route r1 10.23.3.0/24 10.23.0.2
nl_route r2 10.23.1.0/24 10.23.0.1
ip netns exec r1 sysctl -qw net.ipv4.conf.all.rp_filter=1
