# C04-L01 Practical assignment: hints

Open one hint at a time, and only after a real attempt.

<details><summary>Hint 1: where to start the list of steps</summary>

Start with what the till must know before it can send anything: the IP address of `api.brewbase.test` (DNS), and the MAC address of the device its frames should go to. The API's address is not in 10.1.7.0/24, so which device is that?
</details>

<details><summary>Hint 2: the order of the protocols</summary>

Each protocol needs the one before it: ARP gives a MAC for the frames; DNS gives an IP for the packets; TCP gives a connection; TLS runs over that connection; HTTP runs inside TLS. The response then comes back through the same layers in reverse.
</details>

<details><summary>Hint 3: filling in the layer columns</summary>

ARP: link layer, OSI 2 (it has no IP header). DNS: application, OSI 7, carried in UDP datagrams. TCP: transport, OSI 4, segments. TLS: application layer in TCP/IP, usually placed at OSI 6 (or "between 4 and 7"). HTTP: application, OSI 7. Routing: internet, OSI 3, packets.
</details>

<details><summary>Hint 4: what changes at the shop router</summary>

Think about three groups: link-layer fields (new frame on the next link), the IP header fields a router must change (TTL, checksum), and what NAT rewrites (the private source address and often the source port). What stays the same is everything the router does not need to touch.
</details>

<details><summary>Hint 5: three display filters</summary>

Filters are written as `protocol` or `protocol.field == value`. Examples to adapt: `arp`, `dns.qry.name == "api.brewbase.test"`, `tcp.flags.syn == 1`, `tls.handshake`, `ip.addr == 203.0.113.10`. Type them into Wireshark's filter bar: green means valid.
</details>

<details><summary>Hint 6: the sequence diagram</summary>

Use participants such as Till, Shop router, Internet routers, Firewall, Load balancer and orders-api. Copy the structure of figure C04-D02 and add the TLS step and the load balancer.
</details>
