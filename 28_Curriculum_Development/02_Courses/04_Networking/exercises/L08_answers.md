# C04-L08 Knowledge check: answers

1. **c) 4094.** The VID field is 12 bits (0–4095). IDs 0 and 4095 are reserved, leaving 1–4094 usable. In practice most switches support all 4094, though some older hardware caps at 1024.

2. **a) Access port.** An access port belongs to exactly one VLAN and sends/receives untagged frames. The switch adds or removes the VLAN tag transparently, so end devices do not need to understand 802.1Q.

3. **b) 0x8100.** The EtherType 0x8100 (IEEE 802.1Q) signals that a 4-byte VLAN tag follows. 0x0800 is IPv4, 0x0806 is ARP, 0x86DD is IPv6.

4. **c) A router or layer-3 switch.** Layer-2 isolation is the whole point of VLANs. Inter-VLAN traffic must leave layer 2 entirely and be routed at layer 3. A router or layer-3 switch with SVIs performs this routing.

5. **b) The VLAN whose frames travel untagged on a trunk link.** The native VLAN is untagged on the trunk so that devices that do not understand 802.1Q can still participate. Mismatched native VLANs on the two ends cause frames to bleed between VLANs.

6. **c) VLAN-hopping — frames can leak between VLANs.** When native VLANs differ, a double-tagged frame sent on one VLAN can be delivered to the wrong VLAN on the other switch. Best practice is to use an unused VLAN as the native VLAN on all trunks.

7. **b) A logical layer-3 interface on a layer-3 switch that acts as the default gateway for a VLAN.** An SVI has an IP address that becomes the default gateway for all hosts in that VLAN. The layer-3 switch routes between SVIs in hardware.

8. **c) `ip link add link eth0 name eth0.20 type vlan id 20`.** This is the modern `iproute2` syntax. `vconfig` is deprecated. The `name` can be anything but `eth0.VID` is the convention.
