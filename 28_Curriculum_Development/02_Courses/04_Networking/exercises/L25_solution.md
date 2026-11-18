# L25 Practical Assignment — Reference Solution

## Multi-VPC Routing and DNS Design for Brewbase

### VPCs
- Hub: `10.0.0.0/16`
- Orders: `10.1.0.0/16`
- Inventory: `10.2.0.0/16`
- On-premises: `192.168.0.0/16`

### 1. Peering connections

| Peering | VPC A | VPC B | Notes |
|---------|-------|-------|-------|
| hub-orders | Hub (10.0.0.0/16) | Orders (10.1.0.0/16) | Hub is the requester |
| hub-inventory | Hub (10.0.0.0/16) | Inventory (10.2.0.0/16) | Hub is the requester |

No spoke-to-spoke peering. Orders and Inventory cannot directly peer; they communicate via the hub.

### 2. Route tables

**Hub VPC route table:**
```
Destination      Target
10.0.0.0/16      local
10.1.0.0/16      pcx-hub-orders          ← route to Orders via peering
10.2.0.0/16      pcx-hub-inventory       ← route to Inventory via peering
192.168.0.0/16   vgw-vpn-gateway         ← route to on-premises via VPN
0.0.0.0/0        igw-hub                 ← internet for shared services
```

**Orders VPC route table (private subnets):**
```
Destination      Target
10.1.0.0/16      local
10.0.0.0/16      pcx-hub-orders          ← hub reachable via peering
10.2.0.0/16      pcx-hub-orders          ← inventory reachable via hub (non-transitive: use hub peering)
192.168.0.0/16   pcx-hub-orders          ← on-premises via hub
0.0.0.0/0        nat-orders-a            ← internet via NAT
```

**Inventory VPC route table (private subnets):**
```
Destination      Target
10.2.0.0/16      local
10.0.0.0/16      pcx-hub-inventory       ← hub reachable via peering
10.1.0.0/16      pcx-hub-inventory       ← orders reachable via hub
192.168.0.0/16   pcx-hub-inventory       ← on-premises via hub
0.0.0.0/0        nat-inventory-a         ← internet via NAT
```

### 3. On-premises VPN device route additions

```
ip route 10.0.0.0/16 via vpn-tunnel-interface   # Hub VPC
ip route 10.1.0.0/16 via vpn-tunnel-interface   # Orders VPC (via hub)
ip route 10.2.0.0/16 via vpn-tunnel-interface   # Inventory VPC (via hub)
```

Or a summary route if all three VPCs fit: `ip route 10.0.0.0/8 via vpn-tunnel-interface` — only valid if no on-premises hosts use the 10.0.0.0/8 range.

### 4. DNS conditional forwarding rule

**On-premises resolver rule:**
```
zone "brewbase.internal" {
    type forward;
    forwarders { 10.0.0.2; };  # Hub VPC private DNS resolver
};
```

Or, in AWS Route 53 Resolver rule format:
- Domain: `brewbase.internal.`
- Rule type: FORWARD
- Target IP: `10.0.0.2` (port 53)
- Associated VPCs: Orders VPC, Inventory VPC, Hub VPC

### 5. Flow trace: orders-api calls inventory-api

**DNS phase:**
1. `orders-api` (10.1.0.10) queries its VPC resolver for `inventory-api.brewbase.internal`.
2. The VPC resolver has a forwarding rule: `brewbase.internal → 10.0.0.2`.
3. The query travels from Orders VPC to Hub VPC via the hub-orders peering (route: `10.0.0.0/16 via pcx-hub-orders`).
4. The hub's private DNS resolver (10.0.0.2) looks up `inventory-api.brewbase.internal` in the private zone.
5. Response: A record `10.2.0.10`. Returns via the same peering path.
6. `orders-api` now has: destination IP = `10.2.0.10`.

**Data phase:**
1. `orders-api` (10.1.0.10) sends TCP SYN to `10.2.0.10:3000`.
2. Orders VPC route table lookup: `10.2.0.0/16 via pcx-hub-orders` → packet sent to hub.
3. Hub VPC route table lookup: `10.2.0.0/16 via pcx-hub-inventory` → packet forwarded to Inventory VPC.
4. Inventory VPC receives packet at `10.2.0.10`. Security group: inbound port 3000 from orders-api SG — ACCEPT.
5. `inventory-api` (10.2.0.10) responds: TCP SYN-ACK to `10.1.0.10:ephemeral_port`.
6. Inventory VPC route table lookup: `10.1.0.0/16 via pcx-hub-inventory` → packet sent to hub.
7. Hub VPC route table lookup: `10.1.0.0/16 via pcx-hub-orders` → packet forwarded to Orders VPC.
8. Orders VPC delivers to `orders-api`. Connection established.

**Key observation:** both DNS and data traffic must traverse the hub. If the hub route tables are missing either the Orders or Inventory route, one or both directions fail.

### Marking notes

| Criterion | Check |
|-----------|-------|
| Peerings correct | hub-orders and hub-inventory; no spoke-to-spoke |
| Hub route table complete | Entries for 10.1.0.0/16 (pcx-hub-orders), 10.2.0.0/16 (pcx-hub-inventory), 192.168.0.0/16 (VGW) |
| Spoke route tables complete | Each spoke routes the other spoke's CIDR via the hub peering |
| VPN on-premises routes | Routes for all VPC CIDRs via the VPN tunnel interface |
| DNS forwarding rule correct | Zone `brewbase.internal`, forwarding target `10.0.0.2` |
| Flow trace complete | DNS phase and data phase both described with hop-by-hop IPs |
