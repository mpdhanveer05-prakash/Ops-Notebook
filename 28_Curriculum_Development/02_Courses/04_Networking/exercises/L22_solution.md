# L22 Practical Assignment — Reference Solution

## Capture 1 — Retransmissions

**Setup:**
```bash
sudo tc qdisc add dev lo root netem loss 20%
nc -l 9999 > /dev/null &
sudo tcpdump -i lo -nn -w /tmp/retrans.pcap port 9999 &
dd if=/dev/urandom bs=1024 count=200 | nc -q5 localhost 9999
sudo pkill tcpdump
sudo tc qdisc del dev lo root
```

**BPF filter:** `port 9999`

**Display filter:** `tcp.analysis.retransmission`

**Evidence:** Packets with the same sequence number appearing multiple times, each with increasing time delta. The Wireshark info column shows "TCP Retransmission" in black on a red background.

**Likely cause:** 20% packet loss injected by `tc netem`. Each retransmission doubles the retransmission timeout (RTO), causing cascading slowdowns.

## Capture 2 — DNS NXDOMAIN

**Setup:**
```bash
sudo tcpdump -i any -nn -w /tmp/dns.pcap udp port 53 &
dig nonexistent.brewbase.test @127.0.0.53
sudo pkill tcpdump
```

**BPF filter:** `udp port 53`

**Display filter / tshark command:**
```bash
tshark -r /tmp/dns.pcap -Y "dns.flags.rcode != 0" -T fields \
    -e dns.qry.name -e dns.flags.rcode
```

**Evidence:** Response packet with `dns.flags.rcode == 3` (NXDOMAIN). The query name is `nonexistent.brewbase.test` and the response contains no answer records.

**Likely cause:** The DNS record does not exist in the zone. In production this would indicate a missing or deleted DNS record, a typo in a hostname, or a configuration referring to the wrong domain.

## Capture 3 — TLS alert

**Setup:**
```bash
sudo tcpdump -i any -nn -w /tmp/tls.pcap port 443 &
openssl s_client -connect self-signed.badssl.com:443 2>&1 | head -20
sudo pkill tcpdump
```

**BPF filter:** `port 443`

**Display filter:** `tls.alert_message`

**Evidence:** A TLS Alert record containing alert code `48` (unknown_ca) or `45` (certificate_expired), depending on the test site. Following the TLS stream shows the full handshake up to the alert.

**Likely cause:** The server's certificate is signed by a CA not in the client's trust store (self-signed or private CA). The client sends an alert and terminates the handshake.

## Marking notes

| Criterion | Check |
|-----------|-------|
| Three pcap files submitted | Naming convention: `retrans.pcap`, `dns.pcap`, `tls.pcap` |
| Retransmission: correct display filter | `tcp.analysis.retransmission` or `tcp.flags.reset == 0 and tcp.analysis.flags` |
| DNS: rcode identified | Student names `NXDOMAIN` (rcode 3) with the queried name |
| TLS: alert code identified | Student names the alert (e.g., `unknown_ca`, `certificate_expired`) and frame number |
| tc netem removed | `tc qdisc show dev lo` shows no netem qdisc |
