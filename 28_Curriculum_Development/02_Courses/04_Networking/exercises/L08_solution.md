# C04-L08 Practical assignment: reference solution

## 1. Brewbase VLAN plan

| VLAN ID | Name | Subnet | Gateway | Devices |
|---|---|---|---|---|
| 10 | Tills | 10.10.10.0/24 | 10.10.10.1 | POS terminals, till workstations |
| 20 | Servers | 10.10.20.0/24 | 10.10.20.1 | orders-api, inventory-api, DB servers |
| 30 | Phones | 10.10.30.0/24 | 10.10.30.1 | VoIP phones (SIP clients) |
| 99 | Management | 10.10.99.0/24 | 10.10.99.1 | Switch management, APs, monitoring |
| 999 | Native (unused) | — | — | Native VLAN on all trunks (no devices) |

**Justification**: Tills and servers separated so a compromised till cannot ARP for server MACs (requires routing through a firewall). Phones on a separate VLAN for QoS (voice traffic gets priority in VLAN 30). Management VLAN isolated so switch SSH is not reachable from tills. ACLs on the layer-3 switch allow tills → servers:443 only.

## 2. VLAN sub-interfaces and tcpdump

```bash
# Create VLAN sub-interfaces
sudo ip link add link eth0 name eth0.10 type vlan id 10
sudo ip link add link eth0 name eth0.20 type vlan id 20
sudo ip addr add 10.10.10.1/24 dev eth0.10
sudo ip addr add 10.10.20.1/24 dev eth0.20
sudo ip link set eth0.10 up
sudo ip link set eth0.20 up

# Capture on parent interface to see tags
sudo tcpdump -i eth0 -e vlan
# Output example:
# 09:15:00.000001 ... ethertype 802.1Q (0x8100), vlan 10, ...
```

The 802.1Q EtherType (0x8100) and VLAN ID 10 appear in each frame on the trunk/parent interface.

## 3. Router-on-a-stick frame flow: till → API server

| Step | Frame | Tags | Actor |
|---|---|---|---|
| 1 | ARP request "who has 10.10.10.1?" | None (till on access port) | Till |
| 2 | Frame arrives at switch; tagged VLAN 10 | VLAN 10 added | Switch |
| 3 | Frame leaves switch trunk → router | Tagged VLAN 10 | Switch trunk |
| 4 | Router eth0.10 receives; strips VLAN 10 tag | Untagged | Router |
| 5 | Router sends ARP reply; tags VLAN 10 for trunk | Tagged VLAN 10 | Router |
| 6 | Till caches 10.10.10.1 → router MAC | — | Till |
| 7 | Till sends IP packet (Dst: 10.10.20.5) in untagged frame to switch | None | Till |
| 8 | Switch tags VLAN 10; sends on trunk to router | Tagged VLAN 10 | Switch |
| 9 | Router eth0.10 receives; strips tag; routing lookup → eth0.20 | Untagged | Router |
| 10 | Router sends frame out eth0.20 with VLAN 20 tag | Tagged VLAN 20 | Router |
| 11 | Switch receives on trunk; strips VLAN 20 tag; delivers to server access port | Untagged | Switch |
| 12 | Server receives untagged frame | None | Server |

## Marking notes

- VLAN plan must have at least 4 VLANs with justification; gateway IPs must be distinct per VLAN subnet.
- tcpdump output must show `0x8100` or `vlan N` annotation.
- Frame flow must correctly show tagging at the access→trunk boundary and stripping at trunk→access; the router must appear as the routing decision point between VLANs.
