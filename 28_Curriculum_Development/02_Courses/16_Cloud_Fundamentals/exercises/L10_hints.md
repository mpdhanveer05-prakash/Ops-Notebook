# C16-L10 Connecting networks, private service access, DNS and load balancing: assignment hints

Open one hint at a time, only after a real attempt.

<details>
<summary>Hint 1: pick the hub's CIDR first</summary>

The hub needs a block that overlaps nothing: not the Brewbase blocks (10.10, 10.20, 10.30), not the pretend office `10.0.0.0/16`, not `192.168.0.0/16`, not the partner's `172.20.0.0/16`. A /20 such as `10.60.0.0/20` is plenty for shared services. Note that `10.0.64.0/20` looks free but lies inside `10.0.0.0/16`.
</details>

<details>
<summary>Hint 2: what the partner gets</summary>

The partner should see one API, not your network. That is exactly the private link pattern: you publish `orders-api` as an endpoint service behind a layer 4 or layer 7 balancer, and the partner creates a private endpoint in their own network. There is no peering and no route to the whole production range.
</details>

<details>
<summary>Hint 3: the route tables</summary>

Hub table: the production CIDR to the production attachment, staging to the staging attachment, `192.168.0.0/16` to the VPN. Production table: `192.168.0.0/16` to the hub, nothing for staging. Staging table: `192.168.0.0/16` to the hub, nothing for production. Write "no route" explicitly in your answer for the combinations that must fail.
</details>

<details>
<summary>Hint 4: keeping the checker happy</summary>

The checker validates every CIDR it finds in a label and refuses ranges that sit inside the on-premises ranges. Describe the office as "Office network (on-premises)" without its CIDR in the label. Draw the partner and the hub with their CIDRs.
</details>

<details>
<summary>Hint 5: the DNS part</summary>

Three elements: the private zone `prod.internal` containing `admin`; an inbound resolver endpoint in the hub (an address the office can query); and an outbound forwarding rule for the office's own domain. State who can resolve what: the office resolves `admin.prod.internal` only through the inbound endpoint.
</details>

<details>
<summary>Hint 6: weaknesses the checker cannot see</summary>

Think about: one VPN tunnel, one NAT gateway shared by two zones, the hub as a single point of failure, a load balancer in one zone, the partner endpoint service having no rate limit, no flow logs, and admin access with no MFA.
</details>
