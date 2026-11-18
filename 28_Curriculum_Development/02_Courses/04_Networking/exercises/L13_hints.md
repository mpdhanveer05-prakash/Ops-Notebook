# C04-L13 Practical assignment: hints

<details><summary>Hint 1: capturing the DORA exchange</summary>

Run `sudo tcpdump -i eth0 port 67 or port 68 -n -e` before releasing and re-acquiring. You should see four lines:
- Broadcast from 0.0.0.0 (DISCOVER)
- Response from the DHCP server (OFFER)
- Broadcast from 0.0.0.0 again (REQUEST — client still has no IP when it sends this)
- Unicast from server to the offered IP (ACK)

The `-e` flag shows MAC addresses (chaddr) in the output.
</details>

<details><summary>Hint 2: dnsmasq DHCP configuration</summary>

```
# /etc/dnsmasq.d/vlan10.conf
interface=br0.10
dhcp-range=10.10.10.100,10.10.10.200,255.255.255.0,24h
dhcp-option=3,10.10.10.1          # gateway (option 3)
dhcp-option=6,10.10.10.1          # DNS server (option 6)
dhcp-host=aa:bb:cc:11:22:33,till-01,10.10.10.21
```

The `dhcp-host` line creates a reservation: MAC → hostname, IP. The client must send a DISCOVER with that MAC to receive the reserved IP.
</details>

<details><summary>Hint 3: expired lease with no server</summary>

Consider three phases: (1) during the lease, the device continues using the IP normally; (2) at T1 it tries to renew unicast — if the server is down, renewal fails silently, the device keeps its IP; (3) at T2 it broadcasts to any DHCP server; still no response; (4) at lease expiry, the device MUST stop using the IP (RFC 2131). It then sends a DISCOVER. With no server, it may fall back to APIPA (169.254.x.x) on Windows, or leave the interface unconfigured on Linux.
</details>
