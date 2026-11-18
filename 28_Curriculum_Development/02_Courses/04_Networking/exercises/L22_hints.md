# L22 Practical Assignment — Hints

<details>
<summary>Hint 1 — Adding packet loss with tc netem</summary>

```bash
# Add 20% packet loss on loopback
sudo tc qdisc add dev lo root netem loss 20%

# Verify (ping should show some dropped packets)
ping -c 20 127.0.0.1

# Remove when done
sudo tc qdisc del dev lo root
```
</details>

<details>
<summary>Hint 2 — Capturing retransmissions</summary>

```bash
# Start a listener on port 9999
nc -l 9999 > /dev/null &

# Capture in background
sudo tcpdump -i lo -nn -w /tmp/retrans.pcap port 9999 &

# Send data (many retransmissions expected due to 20% loss)
dd if=/dev/urandom bs=1024 count=200 | nc -q5 localhost 9999

# Stop capture
sudo pkill tcpdump
```

In Wireshark: open `/tmp/retrans.pcap`, apply display filter `tcp.analysis.retransmission`.
</details>

<details>
<summary>Hint 3 — Generating a DNS NXDOMAIN capture</summary>

```bash
# Start capture
sudo tcpdump -i any -nn -w /tmp/dns.pcap udp port 53 &

# Query a non-existent name
dig nonexistent.brewbase.test @127.0.0.53
# or
nslookup totally-made-up-host.example.invalid

# Stop capture
sudo pkill tcpdump
```

In tshark: `tshark -r /tmp/dns.pcap -Y "dns.flags.rcode == 3"` (rcode 3 = NXDOMAIN).
</details>

<details>
<summary>Hint 4 — Generating a TLS alert capture</summary>

```bash
# Start capture
sudo tcpdump -i any -nn -w /tmp/tls.pcap port 443 &

# Connect to a server with a self-signed cert your system does not trust
# (or use a known bad cert test site)
openssl s_client -connect self-signed.badssl.com:443

# Stop capture
sudo pkill tcpdump
```

In Wireshark: apply filter `tls.alert_message`. Right-click a TLS Alert record → `Follow → TLS Stream` to see the alert code.
</details>
