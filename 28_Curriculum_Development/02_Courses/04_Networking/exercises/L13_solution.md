# C04-L13 Practical assignment: reference solution

## 1. DORA exchange from tcpdump

```
sudo tcpdump -i eth0 port 67 or port 68 -n -e
```

Expected output lines:

| # | Message | Src IP | Dst IP | Src MAC | Notes |
|---|---|---|---|---|---|
| 1 | DHCP DISCOVER | 0.0.0.0 | 255.255.255.255 | aa:bb:cc:dd:ee:ff | Broadcast; chaddr = client MAC |
| 2 | DHCP OFFER | 10.1.0.1 | 255.255.255.255 | server MAC | yiaddr = 10.1.0.100; options: gw, dns, lease |
| 3 | DHCP REQUEST | 0.0.0.0 | 255.255.255.255 | aa:bb:cc:dd:ee:ff | Broadcast; selects the offer; server ID option |
| 4 | DHCP ACK | 10.1.0.1 | 10.1.0.100 | server MAC | Unicast to offered IP; lease confirmed |

The offered IP, lease time, gateway, and DNS server appear in the OFFER and ACK options (verbose `dhclient -v` output also shows them).

## 2. dnsmasq DHCP configuration for VLAN 10

```
# /etc/dnsmasq.d/vlan10-dhcp.conf

# Only serve DHCP on the VLAN 10 interface
interface=eth0.10

# IP pool: 10.10.10.100-200, 24-hour lease
dhcp-range=10.10.10.100,10.10.10.200,255.255.255.0,24h

# Option 3: default gateway
dhcp-option=3,10.10.10.1

# Option 6: DNS server
dhcp-option=6,10.10.10.1

# Option 15: domain name
dhcp-option=15,brewbase.internal

# Reservation: aa:bb:cc:11:22:33 always gets 10.10.10.21, hostname till-01
dhcp-host=aa:bb:cc:11:22:33,till-01,10.10.10.21

# Log DHCP transactions
log-dhcp
```

## 3. Expired lease with no server

**Phase 1 (0 → T1 = 43200 s)**: device uses `10.1.0.100` normally. DHCP server is unavailable; the device does not notice.

**Phase 2 (T1 = 43200 s)**: device sends a DHCPREQUEST unicast to the original server (`10.1.0.1`). No response. Device continues using `10.1.0.100`.

**Phase 3 (T2 = 75600 s)**: device broadcasts DHCPREQUEST ("rebind"). No DHCP server on the network responds.

**Phase 4 (T = 86400 s, lease expiry)**: RFC 2131 requires the client to stop using `10.1.0.100`. It removes the IP from its interface. It may:
- On Linux: leave the interface without an IP address until DHCP succeeds.
- On Windows: assign itself a 169.254.x.x APIPA address.
- Send a new DHCPDISCOVER; if still no server, the device is effectively offline.

Result: a device that was online stays online until lease expiry (not until T1). After expiry, it loses connectivity until DHCP becomes available again.

## Marking notes

- DORA table must correctly show `0.0.0.0` as source for DISCOVER and REQUEST (client has no IP yet).
- dnsmasq config must have `dhcp-range`, `dhcp-option=3`, `dhcp-option=6`, and `dhcp-host` with correct syntax.
- Lease expiry answer must distinguish T1 (device keeps IP if server unresponsive) from full expiry (device MUST stop using IP).
