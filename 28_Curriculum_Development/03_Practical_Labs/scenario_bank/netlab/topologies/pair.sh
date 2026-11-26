# summary: two hosts joined by one virtual cable (C04-L02)
#   h1 eth0 10.0.12.1/24  <-------->  h2 eth0 10.0.12.2/24
nl_node h1
nl_node h2
nl_link h1 eth0 h2 eth0
nl_addr h1 eth0 10.0.12.1/24
nl_addr h2 eth0 10.0.12.2/24
