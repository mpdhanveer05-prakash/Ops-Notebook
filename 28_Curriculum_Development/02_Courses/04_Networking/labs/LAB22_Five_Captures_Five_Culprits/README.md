# LAB22 — Five Captures, Five Culprits

**Course:** C04 Networking  
**Lesson:** C04-L22  
**Duration:** 120 minutes  
**Platform:** Ubuntu 24.04 VM + Wireshark on host desktop

## Overview

You will generate five network captures, each containing a different problem, analyse them with `tcpdump`, `tshark` and Wireshark, and document your findings. This lab covers the five most common network-layer signatures: TCP retransmissions, RST packets, DNS errors, TLS alerts and zero-window conditions.

## Prerequisites

- Wireshark installed on your host desktop (download from wireshark.org).
- `tcpdump` and `tshark` on `ubu1`: `sudo apt-get install -y tcpdump tshark`.
- `netcat` (`nc`), `dig`, `openssl s_client`, `iperf3`.

## Analysis template

For each capture, fill in:
- **BPF filter used:** the capture filter
- **Display filter used:** the Wireshark/tshark filter
- **Evidence frame:** the frame number and what it shows
- **Likely cause:** your diagnosis

## Capture 1 — Slow page load (TCP retransmissions)

**Setup:**
```bash
# Inject 15% packet loss
sudo tc qdisc add dev lo root netem loss 15%

# Capture
sudo tcpdump -i lo -nn -w /tmp/cap1-retrans.pcap port 9001 &

# Generate traffic
nc -l 9001 > /dev/null &
dd if=/dev/urandom bs=1024 count=500 | nc -q5 localhost 9001

# Stop
sudo pkill tcpdump
sudo tc qdisc del dev lo root
```

**Transfer the capture to your host** and open in Wireshark.

**Task:** Apply a filter to find retransmissions. How many are there? What is the effect on overall transfer time compared to running without packet loss?

**Wireshark filter to use:** `tcp.analysis.retransmission`

---

## Capture 2 — Intermittent resets (firewall blocking)

**Setup:**
```bash
# Start a listener, then stop it to simulate a closed port
# (or use nftables to RST connections to port 9002)

# Capture
sudo tcpdump -i lo -nn -w /tmp/cap2-rst.pcap port 9002 &

# Try to connect to a closed port
for i in $(seq 1 10); do nc -z -w1 localhost 9002 2>/dev/null; sleep 0.5; done

# Stop
sudo pkill tcpdump
```

**Task:** Find the RST packets. What is the response time between SYN and RST? What does that tell you?

**Wireshark filter:** `tcp.flags.reset == 1`

---

## Capture 3 — Service can't reach its dependency (DNS NXDOMAIN storm)

**Setup:**
```bash
# Capture DNS traffic
sudo tcpdump -i any -nn -w /tmp/cap3-dns.pcap udp port 53 &

# Simulate a service retrying a failed DNS lookup (bad hostname)
for i in $(seq 1 20); do
    dig missing-service.brewbase.test @127.0.0.53 +short 2>/dev/null
    sleep 0.3
done

# Stop
sudo pkill tcpdump
```

**Task using tshark:**
```bash
tshark -r /tmp/cap3-dns.pcap -Y "dns.flags.rcode == 3" -T fields \
    -e frame.number -e dns.qry.name -e dns.flags.rcode
```

What RCODE does each error response carry? How many NXDOMAIN responses are there?

---

## Capture 4 — TLS handshake failure (certificate error)

**Setup:**
```bash
# Capture TLS traffic on port 443
sudo tcpdump -i any -nn -w /tmp/cap4-tls.pcap port 443 &

# Connect to a server with a known bad certificate
openssl s_client -connect expired.badssl.com:443 2>&1 | tail -5
# or
openssl s_client -connect self-signed.badssl.com:443 2>&1 | tail -5

# Stop
sudo pkill tcpdump
```

**Task in Wireshark:**
1. Apply filter `tls.alert_message`.
2. Right-click the alert packet → `Follow → TLS Stream`.
3. What is the alert level (warning or fatal)? What is the alert description code?

---

## Capture 5 — Stalled transfer (zero window)

**Setup:**
```bash
# Capture
sudo tcpdump -i lo -nn -w /tmp/cap5-zerowin.pcap port 9003 &

# Create a situation where the receiver is too slow
# (pipe to a slow reader that only reads 1 byte/second)
nc -l 9003 | while IFS= read -r -n1 c; do
    printf '%s' "$c"
    sleep 0.001  # very slow reader
done > /dev/null &

# Send a lot of data fast
dd if=/dev/urandom bs=1024 count=2048 | nc -q5 localhost 9003

# Stop
sudo pkill tcpdump
```

**Task in Wireshark:**
1. Apply filter `tcp.analysis.zero_window`.
2. Find the zero-window packets. What is the window size?
3. Apply filter `tcp.analysis.window_update` — when does the window reopen?

---

## Compile your findings

For each capture, complete the analysis template. Write your findings in a text file or document, structured as:

```
Capture N: <Name>
- BPF filter: ...
- Display filter: ...
- Evidence frame: Frame X — <description>
- Likely cause: ...
```

## Verification checklist

- [ ] Five `.pcap` files generated
- [ ] Retransmission count documented for Capture 1
- [ ] RST response time documented for Capture 2
- [ ] NXDOMAIN count and query name documented for Capture 3
- [ ] TLS alert code and description documented for Capture 4
- [ ] Zero-window frames identified for Capture 5

## Cleanup

```bash
sudo tc qdisc del dev lo root 2>/dev/null || true
kill $(jobs -p) 2>/dev/null || true
rm -f /tmp/cap*.pcap
```
