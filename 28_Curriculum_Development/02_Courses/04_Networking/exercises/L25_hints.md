# L25 Knowledge Check — Hints

1. The key word is "transitive." Think about whether a router automatically forwards traffic between two of its peers without an explicit route.

2. Draw the diagram: Spoke A peers with Hub, Hub peers with Spoke B. What is the only path from A to B?

3. "Private" is the keyword. What does a private endpoint do to the DNS resolution of a service name?

4. The on-premises resolver cannot answer for `.brewbase.internal` — it has no zone data. What can it do instead of returning NXDOMAIN?

5. Think about what using the public internet introduces that a physical circuit bypasses.

6. For N nodes in a full mesh, every node connects to every other. Count how many unique pairs exist: N×(N-1)/2.

7. DNS works, so the name resolves correctly. The packet is being sent to the right IP. What else could prevent it from arriving?

8. NAT gateways only handle outbound internet traffic. VPC peering requires the two VPCs to be in the same provider. Something else keeps traffic on the backbone for a managed service endpoint.
