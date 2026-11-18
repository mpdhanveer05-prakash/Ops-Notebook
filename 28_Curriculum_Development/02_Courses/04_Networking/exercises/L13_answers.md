# C04-L13 Knowledge check: answers

1. **b) Discover, Offer, Request, Acknowledge.** The four DHCP messages form the DORA acronym. The client discovers servers (broadcast), servers offer addresses (unicast/broadcast), the client requests a specific offer (broadcast), and the server acknowledges the lease (unicast).

2. **c) To inform other DHCP servers (that may also have sent offers) which offer was accepted.** A network might have multiple DHCP servers. If the client unicasted the REQUEST only to the chosen server, the other servers would not know to return their offered IPs to their pools. Broadcasting lets all servers see the selection.

3. **b) 50%.** T1 is half the lease time. For a 24-hour (86400 s) lease, T1 is at 43200 s. T2 is at 87.5% (75600 s). These values are set by the DHCP server in the lease response.

4. **b) A permanent assignment of a specific IP to a client, keyed by MAC address.** A reservation is configured on the DHCP server: when a client with MAC `aa:bb:cc:dd:ee:ff` sends a DISCOVER, the server always offers the reserved IP. The client still uses DHCP (DORA); it just always gets the same address.

5. **a) Routers by default drop broadcasts; they do not forward them between subnets.** DHCP DISCOVER is a layer-3 broadcast (destination 255.255.255.255). Routers drop broadcasts to prevent them from flooding the entire internetwork. A DHCP relay agent (ip helper-address) converts the broadcast to a unicast UDP packet to the DHCP server, adding the giaddr field so the server knows which subnet to serve.

6. **c) Option 3.** Option 3 is the Router (default gateway). Option 1 is Subnet Mask, Option 6 is Domain Name Server, Option 15 is Domain Name. These numbers are defined in RFC 2132.

7. **b) Releases the DHCP lease and removes the IP from eth0.** `dhclient -r` sends a DHCPRELEASE message to the server and removes the IP configuration from the interface. The IP is returned to the server's pool.

8. **b) Whether DHCP completed successfully and the instance has an IP address.** No IP means no networking. Check `ip addr show` or `curl http://169.254.169.254/latest/meta-data/local-ipv4` (AWS). If the IP is a 169.254.x.x APIPA address, DHCP failed.
