# C16-L10 Connecting networks, private service access, DNS and load balancing: knowledge check answers

1. **(b) A cannot reach C unless A and C are connected another way.** Peering is not transitive: B does not forward packets between its peers. A direct peering between A and C, or a hub with transit routing, is needed. (a) and (d) assume transitivity; a firewall (c) has nothing to do with it.

2. **(c) Dedicated interconnect.** Private circuits take weeks to order, give steadier latency and bandwidth and are not encrypted by default (add an overlay VPN or link encryption if required). A VPN is quick and always encrypted; peering and the internet gateway are not circuits to your site.

3. **Mesh versus hub.** A full mesh of 6 networks needs 6 x 5 / 2 = **15** peerings; a hub design needs **6** attachments. Gains: far fewer links to create and route, one place for shared services and inspection, and control over which spokes may talk. Losses: an extra hop, hourly and per-GB charges for the hub, and a central component that must be made redundant.

4. **Private endpoint.** It creates a network interface with a **private IP address from your subnet** for the managed service; instances connect to that address, DNS makes the service name resolve to it, and no NAT, internet or public address is needed. Service endpoints and gateway-style endpoints only change the *route* so traffic goes straight to the provider's network; the service is still addressed by its public IP. A private endpoint is the one that lets you restrict the service to accept only your network's private path (the service then rejects requests arriving by the public path).

5. **NAT charges unchanged.** Most likely the service's name still resolves to its **public** address, because the private DNS zone for the endpoint is not attached to the network, so the traffic still goes out through NAT. Check from an instance: `nslookup NAME` (or `getent hosts NAME`) should return the endpoint's private address (for example 10.30.40.5); if it returns a public address, fix the DNS association.

6. **Load balancer types.** The web application: a **layer 7** balancer, because it routes by host and path, terminates TLS with a managed certificate and can attach a WAF. The second service: a **layer 4** balancer, because it needs a fixed address (many layer 4 balancers offer static IPs) and carries arbitrary TCP, which a layer 7 balancer does not understand.

7. **Health check on `/`.** The check tests only that the web server answers; it returns 200 even when the server cannot reach `orders-api`, so the balancer keeps sending customers to a server that produces errors. Fix: point the check at a readiness endpoint that verifies the dependencies (for example `/readyz` checking the API connection), with thresholds that take a failing instance out of rotation quickly and bring it back only after consecutive passes.

8. **DNS design (example).**

   | Zone | Record | Answer | Seen by |
   |---|---|---|---|
   | Public `brewbase.example` | `shop` A/AAAA | Load balancer public addresses | Everyone on the internet |
   | Private `prod.internal` | `db` A | 10.30.32.10 | Resolvers inside production and attached networks |
   | Private `prod.internal` | `api` A | Internal load balancer or app address | Same |

   Hybrid rule: an inbound resolver endpoint in the hub (so the office can send queries for `prod.internal` to a private address) and an outbound forwarding rule for `corp.example` to the office DNS servers. Any equivalent, with the zones attached to the right networks, is acceptable.
