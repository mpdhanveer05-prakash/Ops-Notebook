# summary: three hosts on one switch (C04-L03)
#   h1 10.0.10.11/24, h2 10.0.10.12/24, h3 10.0.10.13/24, each eth0 plugged into bridge br0 inside node sw1
#   switch ports are named after the host they connect to: sw1:p-h1, sw1:p-h2, sw1:p-h3
nl_node sw1
nl_bridge sw1 br0
for i in 1 2 3; do
  nl_node "h$i"
  nl_link "h$i" eth0 sw1 "p-h$i"
  nl_attach sw1 "p-h$i" br0
  nl_addr "h$i" eth0 "10.0.10.1$i/24"
done
