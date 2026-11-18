# C04-L03 Practical assignment: reference solution

Open only after you have a complete answer of your own.

## 1. Capturing the ARP exchange

```bash
# Terminal 1: start the capture
sudo ip neigh flush dev eth0
sudo tcpdump -i eth0 arp -n

# Terminal 2: trigger ARP
ping -c 3 10.1.0.1
```

Expected tcpdump output:
```
09:12:01.123456 ARP, Request who-has 10.1.0.1 tell 10.1.0.25, length 28
09:12:01.123890 ARP, Reply 10.1.0.1 is-at 02:c4:01:00:00:01, length 28
```

The request is a broadcast (sent to every device); the reply is a unicast (sent only to the requester). Only two ARP packets appear even for 3 pings because the result is cached after the first exchange.

## 2. OUI lookup

For `02:c4:01:00:00:01`: the OUI is `02:c4:01`. The locally administered bit (bit 1 of byte 0) is set (0x02 = 00000010), indicating this MAC was manually assigned, not burned in. QEMU and Linux use locally-administered addresses for virtual NICs. Searching the IEEE registry for `02:c4:01` returns no vendor because locally-administered OUIs are not registered.

For a physical NIC with MAC `52:54:00:xx:xx:xx`: OUI `52:54:00` is registered to QEMU virtual NICs.

## 3. Reading bridge fdb output

```
bridge fdb show dev br0
# 02:c4:01:00:00:01 dev br0 master br0 permanent   ← bridge's own MAC
# aa:bb:cc:00:00:01 dev br0 master br0              ← dynamically learned (the till VM)
# 33:33:00:00:00:01 dev br0 self permanent           ← IPv6 all-routers multicast
# ff:ff:ff:ff:ff:ff dev br0 self permanent           ← broadcast entry
```

The `permanent` entries are configured statically. The till's MAC was learned dynamically when it sent a frame; the entry has no `permanent` flag and will age out after 300 s of inactivity.

## 4. Step-by-step first IP communication on the same switch

| Step | What happens | Protocol |
|---|---|---|
| 1 | Host A's app calls `connect(10.1.0.30, 80)` | (application) |
| 2 | Kernel checks routing table: 10.1.0.30 is in 10.1.0.0/24, same subnet as eth0 | IP routing |
| 3 | Kernel looks up 10.1.0.30 in the ARP cache: not found | ARP cache miss |
| 4 | Kernel sends ARP request: `who has 10.1.0.30? tell 10.1.0.25` to ff:ff:ff:ff:ff:ff | ARP |
| 5 | Switch learns Host A's MAC → port 1; floods to all ports | Ethernet |
| 6 | Host B (10.1.0.30) sees ARP for its IP, caches 10.1.0.25→MAC-A, sends ARP reply unicast | ARP |
| 7 | Switch learns Host B's MAC → port 7; delivers to port 1 | Ethernet |
| 8 | Host A caches 10.1.0.30 → MAC-B; sends the queued IP packet in a unicast frame | IP/Ethernet |
| 9 | Switch looks up MAC-B in its table: port 7; delivers unicast | Ethernet |

## Marking notes

- The ARP capture must show exactly one request (broadcast) and one reply (unicast).
- The OUI explanation must mention the locally-administered bit for QEMU MACs.
- The bridge fdb must distinguish permanent from dynamically learned entries.
- The step sequence must include: routing-table check, ARP cache miss, broadcast request, reply, cache update, then packet send.
