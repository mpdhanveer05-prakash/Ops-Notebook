---
id: C04-L03
title: "Ethernet, MAC addresses, switching and ARP"
course: C04
module: C04-M1
type: mixed
level: beginner
duration: 90
lab_id: C04-LAB03
status: draft
last_reviewed: 2026-11-18
validated_on: null
---

# Ethernet, MAC addresses, switching and ARP

## 1. Lesson introduction

The Brewbase till sends an order. The message leaves as electrical signals on a copper cable, reaches a switch with 24 ports, and must come out of the right one — the port connected to the router. How does the switch know? It reads a 6-byte address stamped on every frame, keeps a table of which address lives behind which port, and forwards accordingly. If it has never seen the destination address, it asks everyone. This lesson explains how that works.

Layer 2 is usually invisible in modern infrastructure. Engineers rarely configure MAC addresses or watch ARP exchanges — until something breaks. When two VMs can ping each other but not the gateway, when an IP address suddenly becomes unreachable on a network that was fine yesterday, when a switch port is flooded with traffic, the answer almost always lives at layer 2. Understanding Ethernet, MAC addresses, switching and ARP lets you diagnose those problems in minutes instead of hours.

## 2. Prerequisites

- C04-L01: OSI and TCP/IP models, encapsulation, PDU names.
- C04-L02: how to open a terminal and run `ip link` and `ip neigh` on the course VM.

## 3. Learning objectives

After this lesson you will be able to:

1. **Describe** the structure of an Ethernet II frame and name each field.
2. **Explain** how a switch builds and uses its MAC address table.
3. **Trace** the ARP request-reply exchange and explain why it is needed.
4. **Use** `ip neigh`, `arp -n` and `tcpdump` to observe ARP on a Linux host.
5. **Identify** common failure modes: ARP cache poisoning, stale entries, and broadcast storms.

## 4. Conceptual explanation

### 4.1 Key terms

| Term | Definition |
|---|---|
| **Ethernet** | The dominant layer-2 (data-link) technology for wired LANs, defined in IEEE 802.3 |
| **Frame** | The layer-2 PDU: a header, payload and trailer |
| **MAC address** | A 48-bit (6-byte) hardware address burned into a NIC; written as `aa:bb:cc:dd:ee:ff` |
| **OUI** | Organisationally Unique Identifier — the first 3 bytes of a MAC, assigned to a manufacturer |
| **Switch** | A layer-2 device that forwards frames between ports based on MAC addresses |
| **MAC address table** | A switch's mapping of `MAC → port`, also called the CAM table |
| **ARP** | Address Resolution Protocol — maps a known IP address to an unknown MAC address |
| **ARP cache** | A host's local table of `IP → MAC` mappings, entries time out after a few minutes |
| **Broadcast** | A frame sent to `ff:ff:ff:ff:ff:ff`; every device on the LAN processes it |
| **Unicast** | A frame addressed to one specific MAC address |
| **Unknown-unicast flood** | When a switch does not know the destination MAC it sends the frame to all ports except the source |

### 4.2 Ethernet frame structure

An Ethernet II frame (the format used for all modern IP traffic) has this layout:

```
 Bytes: 6     6     2       46-1500      4
 ┌──────────────┬────────────────┬───────┬─────────────┬─────┐
 │  Dst MAC     │  Src MAC       │ EType │   Payload   │ FCS │
 └──────────────┴────────────────┴───────┴─────────────┴─────┘
```

- **Dst MAC**: where this frame is going on this link.
- **Src MAC**: the NIC that sent it.
- **EtherType**: identifies the layer-3 protocol in the payload (`0x0800` = IPv4, `0x0806` = ARP, `0x86DD` = IPv6).
- **Payload**: 46–1500 bytes; the minimum 46 bytes is padded if needed (the minimum total frame is 64 bytes, ensuring every sender can detect a collision).
- **FCS**: 4-byte CRC checksum; a NIC that receives a bad FCS silently drops the frame.

The maximum payload of 1500 bytes is the standard Ethernet **MTU**. Sending more requires either fragmentation at layer 3 or jumbo frames (up to 9000 bytes), which must be enabled on every device on the path.

### 4.3 MAC addresses

A MAC address is 48 bits long. The first 3 bytes (OUI) are assigned by IEEE to a manufacturer; the last 3 bytes are assigned by the manufacturer to the device. When you see `52:54:00:xx:xx:xx` in the lab, that is QEMU's OUI (used for virtual NICs). The `ip link` command shows the MAC of each interface:

```bash
ip link show eth0
# 2: eth0: <BROADCAST,MULTICAST,UP,LOWER_UP> mtu 1500 ...
#     link/ether 52:54:00:c4:01:25 brd ff:ff:ff:ff:ff:ff
```

Two special addresses matter: `ff:ff:ff:ff:ff:ff` is the **broadcast** address (every device reads the frame); `01:xx:xx:xx:xx:xx` (odd first byte, bit 0 of byte 0 set) is a **multicast** address (only subscribed devices read it). All other addresses are unicast.

### 4.4 How a switch works

A switch has a table: MAC → port. When a frame arrives on port 5 from source MAC `aa:aa:aa`, the switch adds `aa:aa:aa → port 5`. When a frame arrives with destination `bb:bb:bb`:

1. If `bb:bb:bb` is in the table, forward to that port only (**unicast forwarding**).
2. If not, copy the frame to every other port (**unknown-unicast flood**).
3. If the destination is `ff:ff:ff:ff:ff:ff`, copy to every other port (**broadcast flood**).

Entries age out (typically 300 s) so a device that moves ports will eventually be re-learned. The table has limited size; filling it with fake MACs (a MAC flooding attack) forces every frame to be broadcast, which lets an attacker capture all traffic.

### 4.5 Address Resolution Protocol (ARP)

IP routing gives you the destination IP. But to put the packet in a frame, you need the destination MAC. If the destination is on the same subnet, you need the destination host's MAC; if it is on a different subnet, you need the gateway's MAC.

ARP is how you get it. It is a simple two-message exchange at layer 2:

1. **Request**: broadcast to `ff:ff:ff:ff:ff:ff`: "Who has IP 10.1.0.1? Tell 10.1.0.25."
2. **Reply**: unicast back to the asker: "10.1.0.1 is at `02:c4:01:00:00:01`."

The reply is cached in the **ARP cache** for a few minutes (typically 60–300 s on Linux). Check it with:

```bash
ip neigh show        # Linux
arp -n               # older Linux / macOS
Get-NetNeighbor      # Windows PowerShell
```

**Gratuitous ARP**: a host sends an ARP reply without a request, announcing its own IP→MAC mapping. This updates caches on the network and is used by high-availability systems to claim an IP after failover.

**ARP cache poisoning**: an attacker sends unsolicited ARP replies mapping a victim's IP to the attacker's MAC. All traffic to the victim passes through the attacker first. Modern switches can mitigate this with Dynamic ARP Inspection (DAI).

## 5. Architecture and working principles

```mermaid
%% C04-D04
sequenceDiagram
    participant T as Till 10.1.0.25<br/>MAC aa:bb:cc:00:00:01
    participant SW as Switch (port 1←till, port 3←router)
    participant R as Router 10.1.0.1<br/>MAC 02:c4:01:00:00:01

    Note over T,R: Till needs router MAC (ARP cache empty)
    T->>SW: ARP Request (broadcast ff:ff:ff:ff:ff:ff)<br/>"Who has 10.1.0.1? Tell aa:bb:cc:00:00:01"
    SW->>SW: Learn: aa:bb:cc:00:00:01 → port 1
    SW->>R: Flood to all ports except port 1
    R->>SW: ARP Reply (unicast to aa:bb:cc:00:00:01)<br/>"10.1.0.1 is at 02:c4:01:00:00:01"
    SW->>SW: Learn: 02:c4:01:00:00:01 → port 3
    SW->>T: Forward to port 1 (unicast)
    Note over T: Cache: 10.1.0.1 → 02:c4:01:00:00:01
    T->>SW: IP packet to router (Dst MAC 02:c4:01:00:00:01)
    SW->>R: Forward to port 3 (unicast, table hit)
```

## 6. Real-world engineering examples

**Brewbase scenario — mystery duplicate IP:** Two new Brewbase tills were given the same IP address by mistake. Both respond to ARP. The switch's MAC table flaps between their two MACs as they respond to each other's traffic. Result: packets alternate between both devices, connections drop intermittently. `ip neigh show` on the router shows the till's IP bouncing between two MACs every few seconds. Fix: assign unique IPs; use DHCP with reservations (C04-L13) to prevent manual errors.

**CI/CD scenario — Docker bridge network:** When you start a Docker container, the Docker daemon creates a virtual Ethernet pair (`veth`), puts one end in the container and the other in a bridge. The bridge is a software switch. `bridge fdb show` shows the MAC table of that bridge. If container A cannot reach container B, `ip neigh show` inside container A tells you if ARP succeeded; if the ARP cache is empty, ARP was dropped (a network policy or missing veth).

## 7. Technical demonstration

Observe ARP on the course VM:

```bash
# 1. Flush the ARP cache for the gateway
sudo ip neigh flush dev eth0

# 2. Watch ARP exchanges in the background
sudo tcpdump -i eth0 arp -n &

# 3. Trigger ARP by pinging the gateway (10.1.0.1 in the lab)
ping -c 1 10.1.0.1

# Expected tcpdump output:
# ARP, Request who-has 10.1.0.1 tell 10.1.0.25, length 28
# ARP, Reply 10.1.0.1 is-at 02:c4:01:00:00:01, length 28

# 4. Check the cache
ip neigh show dev eth0
# 10.1.0.1 dev eth0 lladdr 02:c4:01:00:00:01 REACHABLE

# 5. Watch a switch's MAC table (if using the lab topology)
# On a Linux bridge acting as a switch:
bridge fdb show
```

## 8. Hands-on lab

**Lab C04-LAB03**: Build a mini switched network with two namespaces and a Linux bridge. Flush ARP caches, capture the ARP exchange with `tcpdump`, and verify that the bridge MAC table updates after each ping. See `labs/LAB03_Build_A_Mini_Switched_Network/README.md`.

## 9. Common mistakes and troubleshooting

| Symptom | Likely cause | Fix |
|---|---|---|
| Ping works to gateway but nothing beyond | ARP cache has wrong MAC for gateway | `ip neigh flush all`; check for duplicate IPs |
| `INCOMPLETE` state in ARP cache | Host is not responding to ARP requests | Check firewall rules, check if host is up, check for IP mismatch |
| Intermittent drops to one host | Duplicate IP, ARP thrashing | `arp -n` on both sides; check DHCP leases |
| All traffic slows on a switch | MAC table full (flooding attack) or broadcast storm | Check port security or storm-control settings; look for misconfigured hub |
| `FAILED` state in ARP cache | No ARP reply received within timeout | Host offline or in a different VLAN |

## 10. Best practices

1. Use DHCP with reservations for infrastructure devices — do not assign gateway/server IPs by hand.
2. Enable port security on access switches to limit the number of learned MACs per port.
3. Enable Dynamic ARP Inspection (DAI) on managed switches in environments where you control the DHCP server.
4. Set appropriate ARP cache timeouts. Very short timeouts cause unnecessary ARP traffic; very long ones cause stale entries after failovers.
5. Use Gratuitous ARP in your high-availability scripts so failover is instant rather than waiting for cache expiry.
6. Document MAC-to-port mappings for critical infrastructure devices in your IPAM tool.

## 11. Knowledge check

1. What is the maximum payload size of a standard Ethernet frame?
   - a) 1024 bytes
   - b) 9000 bytes
   - **c) 1500 bytes** ★
   - d) 1518 bytes

2. A switch receives a frame with a destination MAC it has never seen. What does it do?
   - a) Drops the frame
   - b) Sends an ARP request
   - **c) Floods the frame to all ports except the source port** ★
   - d) Sends the frame to the default gateway

3. What EtherType value identifies an IPv4 payload in an Ethernet frame?
   - a) 0x0806
   - **b) 0x0800** ★
   - c) 0x86DD
   - d) 0x8100

4. After a successful ARP exchange, where is the IP→MAC mapping stored on the requesting host?
   - a) The switch MAC table
   - b) The routing table
   - **c) The ARP cache** ★
   - d) The DNS cache

5. What is the destination MAC address in an ARP request?
   - a) The target host's MAC
   - b) The gateway MAC
   - **c) ff:ff:ff:ff:ff:ff** ★
   - d) The switch's MAC

6. What command shows the ARP cache on Linux?
   - a) `netstat -r`
   - b) `ip route show`
   - **c) `ip neigh show`** ★
   - d) `ip addr show`

7. A host in 10.1.0.0/24 wants to send a packet to 10.2.0.5. Whose MAC does it put in the frame?
   - a) The destination host's MAC (10.2.0.5)
   - **b) The gateway's MAC** ★
   - c) The switch's MAC
   - d) Its own MAC

8. What is a gratuitous ARP?
   - a) An ARP request that expects no reply
   - b) An ARP request broadcast to find the gateway
   - **c) An unsolicited ARP reply a host sends to announce its own IP→MAC mapping** ★
   - d) An ARP reply sent when the IP is not found

## 12. Practical assignment

1. On the course VM, flush the ARP cache for `eth0`, then run `ping -c 3 <gateway>` while capturing with `tcpdump -i eth0 arp`. Record the full ARP request and reply as they appear in the capture output.
2. Find the OUI of the gateway's MAC address. Look it up at `macvendors.com` or the IEEE registry. What vendor does it belong to?
3. Inspect the switch MAC table. On the course VM the Linux bridge `br0` acts as a switch. Run `bridge fdb show dev br0` and explain each line.
4. Describe what happens, step by step, when two devices on the same switch try to communicate via IP for the first time (starting from before any ARP cache entries exist).

## 13. Lesson summary

Ethernet is the layer-2 technology that carries IP packets across a local network. Every NIC has a 48-bit MAC address. Switches forward frames by looking up the destination MAC in their MAC address table; if not found, they flood to all ports. ARP resolves an IP address to a MAC address via a broadcast request and unicast reply; the result is cached. Understanding these mechanics is essential for diagnosing connectivity problems at layer 2 and for understanding VLANs (C04-L08), NAT (C04-L09) and firewalls (C04-L10).

## 14. Further learning

- IEEE 802.3 standard: the authoritative Ethernet specification.
- RFC 826: the original ARP specification (3 pages; worth reading).
- Wireshark: open `brewbase-menu.pcap` from C04-LAB01 and filter on `arp` to see real ARP frames.
- *Computer Networks* by Tanenbaum, chapter on the data-link layer.
- For ARP security: RFC 5227 (IPv4 Address Conflict Detection) and your switch vendor's guide on Dynamic ARP Inspection.
