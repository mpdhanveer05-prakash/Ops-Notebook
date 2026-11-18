---
id: C04-L08
title: "VLANs, trunks and inter-VLAN routing"
course: C04
module: C04-M3
type: mixed
level: intermediate
duration: 90
lab_id: C04-LAB08
status: draft
last_reviewed: 2026-11-18
validated_on: null
---

# VLANs, trunks and inter-VLAN routing

## 1. Lesson introduction

Brewbase's head office has one physical switch connecting 60 workstations, 8 IP phones, 4 printers and 12 servers. All on one flat network, every broadcast reaches every device. The phones are audibly crackling because of broadcast storms. The printers can reach the servers. The developer laptops can reach the payment terminals.

VLANs solve this. A VLAN (Virtual Local Area Network) is a logical network segment that shares physical infrastructure but is isolated at layer 2. Ports are assigned to VLANs; switches keep traffic separate. Connecting VLANs requires a router or a layer-3 switch. This lesson explains how VLANs are tagged, how trunk links carry multiple VLANs, and how inter-VLAN routing works.

## 2. Prerequisites

- C04-L03: Ethernet frames, MAC addresses, switch operation.
- C04-L04: IP subnets — each VLAN will have its own subnet.
- C04-L07: routing fundamentals.

## 3. Learning objectives

After this lesson you will be able to:

1. **Explain** what a VLAN is and why it is used.
2. **Describe** the 802.1Q VLAN tag structure.
3. **Distinguish** access ports from trunk ports.
4. **Configure** a VLAN interface on Linux using `ip link add link`.
5. **Explain** router-on-a-stick and how a layer-3 switch routes between VLANs.

## 4. Conceptual explanation

### 4.1 Key terms

| Term | Definition |
|---|---|
| **VLAN** | A logical broadcast domain created on a physical switch by grouping ports |
| **VLAN ID** | A 12-bit number (1–4094) identifying a VLAN |
| **Access port** | A switch port that belongs to one VLAN; frames leave untagged |
| **Trunk port** | A switch port that carries frames from multiple VLANs using 802.1Q tags |
| **802.1Q** | The IEEE standard that defines the 4-byte VLAN tag inserted into Ethernet frames |
| **Native VLAN** | The VLAN whose frames travel on a trunk without a tag (default VLAN 1) |
| **Router-on-a-stick** | A single physical router interface with sub-interfaces for each VLAN |
| **Layer-3 switch** | A switch that can route IP packets between VLANs using hardware forwarding tables |
| **SVI** | Switched Virtual Interface — a logical layer-3 interface on a layer-3 switch for a VLAN |
| **Inter-VLAN routing** | IP routing between two VLANs; requires a router or layer-3 switch |

### 4.2 Why VLANs?

Without VLANs, one physical switch = one broadcast domain. Every ARP request, every DHCP discover, every unknown-unicast flood reaches every device. As a network grows, broadcast traffic increases and security boundaries disappear.

VLANs provide:
- **Broadcast isolation**: broadcasts stay within the VLAN.
- **Security segmentation**: a device in VLAN 10 cannot ARP for a device in VLAN 20; inter-VLAN traffic must pass through a router (which can filter it).
- **Simplified management**: move a port between VLANs by reconfiguring the switch, not running cable.
- **Cost saving**: one physical switch hosts multiple logical networks.

### 4.3 The 802.1Q VLAN tag

IEEE 802.1Q inserts a 4-byte tag into the Ethernet frame between the Source MAC and EtherType fields:

```
Normal Ethernet II:
 ┌──────────┬──────────┬────────┬─────────┬─────┐
 │ Dst MAC  │ Src MAC  │ EType  │ Payload │ FCS │
 └──────────┴──────────┴────────┴─────────┴─────┘

802.1Q tagged:
 ┌──────────┬──────────┬────────┬─────────────────────────┬────────┬─────────┬─────┐
 │ Dst MAC  │ Src MAC  │ 0x8100 │ Tag: PCP(3) DEI(1) VID(12)│ EType  │ Payload │ FCS │
 └──────────┴──────────┴────────┴─────────────────────────┴────────┴─────────┴─────┘
```

- **0x8100**: the EtherType that signals a VLAN tag follows.
- **PCP** (3 bits): Priority Code Point (802.1p QoS priority, 0–7).
- **DEI** (1 bit): Drop Eligible Indicator.
- **VID** (12 bits): VLAN ID, 1–4094.

Tagged frames are slightly larger (up to 1522 bytes vs 1518). The FCS is recalculated to include the tag.

### 4.4 Access ports and trunk ports

An **access port** carries untagged frames for a single VLAN. The switch adds the port's VLAN ID when a frame arrives; it removes the tag before sending to the end device. End devices (computers, phones, printers) typically connect to access ports — they never see a VLAN tag.

A **trunk port** carries tagged frames for multiple VLANs. Switches, routers with sub-interfaces, and hypervisor uplinks connect via trunk ports. The switch forwards frames with their 802.1Q tag intact; the receiving device reads the VID to determine which VLAN.

**Native VLAN**: on a trunk, one VLAN can be designated "native" — its frames travel untagged. This is used for management traffic or legacy devices. Mismatch in native VLAN on the two ends of a trunk causes VLAN leakage (a security risk). Best practice is to set the native VLAN to an unused VLAN ID on all trunks.

### 4.5 Inter-VLAN routing

Layer 2 isolation means VLAN 10 and VLAN 20 cannot communicate — by design. When they must (web servers in VLAN 10 must reach a database in VLAN 20), traffic must pass through a router.

**Router-on-a-stick**: one physical router port connects to a trunk port on the switch. Sub-interfaces are created on the router for each VLAN, each with its own IP address (which becomes the default gateway for that VLAN). This is simple but the uplink can become a bottleneck.

**Layer-3 switch**: a switch with an IP routing engine. SVIs (Switched Virtual Interfaces) act as the default gateway for each VLAN. Routing between VLANs happens in hardware at line rate. This is the standard approach for data centres.

## 5. Architecture and working principles

```mermaid
%% C04-D09
graph TB
    subgraph "Physical Switch"
        P1["Port 1\nAccess VLAN 10\n(till)"]
        P2["Port 2\nAccess VLAN 10\n(till)"]
        P3["Port 3\nAccess VLAN 20\n(server)"]
        P4["Port 24\nTrunk\n(to router)"]
    end

    T1["Till A\n10.10.10.5"]
    T2["Till B\n10.10.10.6"]
    SRV["Server\n10.10.20.5"]

    subgraph "Router-on-a-stick"
        ETH0["eth0.10\nGW: 10.10.10.1\nVLAN 10"]
        ETH1["eth0.20\nGW: 10.10.20.1\nVLAN 20"]
    end

    T1 --- P1
    T2 --- P2
    SRV --- P3
    P4 --- ETH0
    P4 --- ETH1

    P1 -.->|"untagged VLAN 10"| P4
    P3 -.->|"untagged VLAN 20"| P4
    P4 -.->|"tagged 802.1Q"| ETH0
    P4 -.->|"tagged 802.1Q"| ETH1

    ETH0 -->|"IP routing"| ETH1
```

## 6. Real-world engineering examples

**Brewbase scenario**: Head office uses VLAN 10 for till workstations, VLAN 20 for kitchen display systems, VLAN 30 for management (switches, APs), and VLAN 99 as the unused native VLAN on all trunks. Inter-VLAN routing is done on a layer-3 switch. ACLs between VLANs allow tills to reach the orders API on port 443 and nothing else. Kitchen screens can receive from the orders API but cannot initiate connections to tills.

**Cloud/DevOps scenario**: In a Kubernetes cluster, nodes communicate over a VXLAN overlay (a virtual VLAN-like technology). The underlying network uses standard VLANs between the top-of-rack switch and the spine. Each Kubernetes node's uplink is a trunk carrying the management VLAN and the data-plane VLAN. The kubelet and kube-proxy run on the data-plane VLAN; SSH and monitoring use the management VLAN.

## 7. Technical demonstration

Configure VLAN interfaces on the course VM:

```bash
# Create a VLAN interface (VLAN 10 on eth0)
sudo ip link add link eth0 name eth0.10 type vlan id 10
sudo ip addr add 10.10.10.25/24 dev eth0.10
sudo ip link set eth0.10 up

# Verify
ip link show eth0.10
# eth0.10@eth0: <BROADCAST,MULTICAST,UP,LOWER_UP> ...

ip addr show eth0.10
# inet 10.10.10.25/24

# See VLAN configuration
cat /proc/net/vlan/eth0.10

# Remove when done
sudo ip link del eth0.10
```

On the switch side (Linux bridge with VLAN filtering):
```bash
sudo ip link set br0 type bridge vlan_filtering 1
sudo bridge vlan add vid 10 dev veth1 pvid untagged   # access port
sudo bridge vlan add vid 10 dev veth-uplink tagged     # trunk port
bridge vlan show
```

## 8. Hands-on lab

**Lab C04-LAB08**: Create a VLAN-aware Linux bridge with two access ports (VLAN 10 and VLAN 20) and one trunk port. Connect three namespaces. Verify that VLAN 10 and VLAN 20 hosts cannot directly ping each other, then add a router namespace and configure router-on-a-stick to allow inter-VLAN routing. See `labs/LAB08_VLAN_Aware_Bridge_And_Inter_VLAN_Routing/README.md`.

## 9. Common mistakes and troubleshooting

| Symptom | Likely cause | Fix |
|---|---|---|
| Hosts in same VLAN cannot ping each other | Port assigned to wrong VLAN | Check `bridge vlan show`; correct port assignment |
| Native VLAN mismatch warning | Two trunk ends have different native VLANs | Set native VLAN explicitly on both sides; use an unused VLAN |
| All inter-VLAN traffic blocked | No routes or firewall blocking SVI | Add routes; check ACLs between VLANs on the layer-3 switch |
| VLAN interface not receiving traffic | Switch port is not a trunk or missing VLAN in allowed list | Check trunk configuration; add VLAN to allowed VLAN list |
| Performance bottleneck on router-on-a-stick | All inter-VLAN traffic through one uplink | Upgrade to layer-3 switch with hardware routing |

## 10. Best practices

1. Set the native VLAN on all trunks to an unused VLAN ID (not VLAN 1) to prevent VLAN-hopping attacks.
2. Create a dedicated management VLAN for switch/router management and restrict access to it.
3. Use VLAN IDs that map to subnets semantically (VLAN 10 → 10.x.x.x/24) for easier troubleshooting.
4. Apply ACLs at the inter-VLAN routing point to enforce the principle of least privilege between segments.
5. Document every VLAN assignment in an IPAM/CMDB tool — undocumented VLANs become security liabilities.
6. Prune unused VLANs from trunk ports to reduce the blast radius of broadcast storms.

## 11. Knowledge check

1. What is the maximum number of VLANs supported by 802.1Q?
   - a) 256
   - b) 1024
   - **c) 4094** ★
   - d) 65535

2. Which type of switch port carries untagged frames for a single VLAN?
   - **a) Access port** ★
   - b) Trunk port
   - c) Native port
   - d) Uplink port

3. What EtherType value marks an 802.1Q-tagged frame?
   - a) 0x0800
   - **b) 0x8100** ★
   - c) 0x0806
   - d) 0x86DD

4. Two hosts in different VLANs need to communicate. What is required?
   - a) A switch with more ports
   - b) A hub
   - **c) A router or layer-3 switch** ★
   - d) A second switch

5. What is the native VLAN on a trunk?
   - a) The VLAN with the highest traffic
   - **b) The VLAN whose frames travel untagged on a trunk link** ★
   - c) VLAN 1 — it cannot be changed
   - d) The management VLAN

6. What security risk does a native VLAN mismatch create?
   - a) Duplicate IP addresses
   - b) Broadcast storms
   - **c) VLAN-hopping — frames can leak between VLANs** ★
   - d) MAC table overflow

7. What is a Switched Virtual Interface (SVI)?
   - a) A physical switch port
   - **b) A logical layer-3 interface on a layer-3 switch that acts as the default gateway for a VLAN** ★
   - c) A virtual NIC in a hypervisor
   - d) A VLAN trunk configuration

8. Which Linux command creates a VLAN sub-interface on `eth0` for VLAN 20?
   - a) `ip link add eth0 vlan 20`
   - b) `vconfig add eth0 20`
   - **c) `ip link add link eth0 name eth0.20 type vlan id 20`** ★
   - d) `ethtool -K eth0 vlan 20`

## 12. Practical assignment

1. Design a VLAN plan for the Brewbase head office: define at least 4 VLANs (tills, servers, phones, management), assign VLAN IDs, subnets, and default gateways. Justify the segmentation choices.
2. On the course VM, create two VLAN sub-interfaces on `eth0` (or any available interface) for VLAN 10 and VLAN 20 with addresses in different subnets. Use `tcpdump` to show that a ping within VLAN 10 produces 802.1Q-tagged frames.
3. Describe, step by step, what happens when a till on VLAN 10 sends an order to the API server on VLAN 20 through a router-on-a-stick setup. Include which frames are tagged, at which point, and what the router does.

## 13. Lesson summary

VLANs divide a physical switch into multiple logical broadcast domains identified by a 12-bit ID. The 802.1Q standard defines a 4-byte tag inserted into Ethernet frames to carry the VLAN ID across trunk links. Access ports connect end devices with untagged frames; trunk ports carry multiple VLANs with 802.1Q tags. Communication between VLANs requires a router or layer-3 switch. Router-on-a-stick uses VLAN sub-interfaces on a single router port; layer-3 switches use SVIs for hardware-speed inter-VLAN routing. VLANs are foundational to data-centre design, cloud VPC segmentation, and Kubernetes networking.

## 14. Further learning

- IEEE 802.1Q standard: the definitive VLAN tagging specification.
- RFC 1858 / RFC 7513: security considerations for VLAN networks.
- `bridge(8)` and `ip-link(8)` man pages for Linux VLAN configuration.
- Cisco Networking Academy: VLANs and trunking module.
- C04-L09: NAT — another layer-3 technique that works with VLAN segmentation.
