---
id: C04-L22
title: "Packet capture and analysis with tcpdump and Wireshark"
course: C04
module: C04-M7
type: hands-on
level: intermediate
duration: 180
lab_id: C04-LAB22
status: draft
last_reviewed: 2026-11-18
validated_on: null
---

# Packet capture and analysis with tcpdump and Wireshark

## 1. Lesson introduction

The Brewbase orders-api is intermittently slow. Response times spike every few minutes, then return to normal. The application logs show nothing unusual. The database logs show no slow queries. The CPU and memory graphs are flat. Where is the time going?

The answer is on the wire. `tcpdump` shows TCP retransmissions on the connection between the load balancer and the orders-api. A network device on that path has a full buffer and is dropping packets — the kernel is retransmitting, tripling the effective latency for some requests.

No amount of application-level monitoring would have found this. Only a packet capture did.

This lesson teaches you to capture targeted traffic with `tcpdump`, analyse it in `Wireshark` and `tshark`, and read the specific signatures of the most common network-layer problems: retransmissions, resets, DNS failures, TLS alerts and zero-window conditions.

## 2. Prerequisites

- **C04-L11 TCP and UDP:** TCP flags, sequence numbers, acknowledgements, retransmissions.
- **C04-L12 DNS from resolver to authoritative server:** DNS record types, response codes.
- **C04-L15 TLS, certificates and HTTPS:** TLS handshake steps, alert codes.
- **C04-L07 Routing:** network paths and interfaces.
- Wireshark installed on your host computer (free from wireshark.org).
- `tcpdump` on `ubu1`: `sudo apt-get install -y tcpdump tshark`.

## 3. Learning objectives

After this lesson you will be able to:

1. **Capture** targeted traffic with `tcpdump` using BPF filters, ring buffers and snap lengths.
2. **Analyse** captures in Wireshark with display filters, stream following and expert information.
3. **Use** `tshark` to filter and analyse captures from the command line.
4. **Identify** retransmissions, zero windows, resets, DNS errors and TLS alerts in captures.
5. **Explain** where to place a capture point for a given troubleshooting question.
6. **Describe** the legal and privacy constraints of capturing traffic in production.

## 4. Conceptual explanation

### 4.1 What a packet capture captures

A packet capture records the raw bytes of every network frame that passes a network interface. The capture tool copies each frame from the kernel's receive/transmit queue into a buffer; the application writes the buffer to disk as a `.pcap` or `.pcapng` file.

The standard format is PCAP-NG (libpcap Next Generation), backward-compatible with the older PCAP format. Any tool that reads pcap files can open captures made by any other tool.

**What you see depends on where you capture:**
- Capturing on the **client**: see DNS queries, TLS handshakes (encrypted) and TCP behaviour. Cannot see plaintext HTTP.
- Capturing at the **load balancer** (after TLS termination): see plaintext HTTP requests and responses.
- Capturing on the **application server**: see exactly what the application receives — after any proxy manipulation.
- Capturing on a **switch mirror port**: see all traffic on that segment from every host.

### 4.2 BPF capture filters

Berkeley Packet Filter (BPF) filters run in the kernel and discard packets before they reach the userspace capture tool. This saves CPU and disk space — essential on a busy server.

Common BPF expressions:

| Filter | Captures |
|--------|---------|
| `port 80` | Traffic to or from port 80 |
| `port 443 or port 80` | HTTPS or HTTP |
| `host 10.0.1.5` | Traffic to or from this IP |
| `net 10.0.0.0/8` | Any traffic in this subnet |
| `tcp and not port 22` | TCP, excluding SSH |
| `tcp[tcpflags] & tcp-syn != 0` | Only TCP SYN packets |
| `udp port 53` | DNS |

BPF filters are **capture** filters (before capture). Wireshark also has **display** filters (after capture) which are different syntax and far more expressive.

### 4.3 tcpdump command-line options

| Option | Meaning |
|--------|---------|
| `-i eth0` | Capture on interface eth0 |
| `-i any` | Capture on all interfaces |
| `-nn` | Do not resolve addresses or port numbers |
| `-s 0` | Capture full packets (default in modern versions) |
| `-w file.pcap` | Write to file (do not print to stdout) |
| `-r file.pcap` | Read from file |
| `-C 100 -W 5` | Ring buffer: 5 files of 100 MB each |
| `-c 1000` | Stop after 1000 packets |
| `-A` | Print payload as ASCII (useful for HTTP) |
| `-e` | Print MAC addresses (Ethernet headers) |
| `-v`, `-vv` | More verbose decode |

### 4.4 Wireshark display filters

Wireshark display filters use a different, more powerful syntax:

| Filter | Shows |
|--------|-------|
| `tcp.analysis.retransmission` | All retransmitted TCP segments |
| `tcp.analysis.zero_window` | Zero-window conditions |
| `tcp.flags.reset == 1` | TCP RST packets |
| `dns.flags.rcode != 0` | DNS errors (NXDOMAIN, SERVFAIL) |
| `tls.alert_message` | TLS alert records |
| `http.response.code == 503` | HTTP 503 responses |
| `ip.addr == 10.0.1.5` | Traffic involving this IP |
| `tcp.stream eq 4` | Follow stream 4 |
| `frame.time_delta > 0.1` | Gaps longer than 100 ms |

Wireshark's **Expert Information** (Analyze menu → Expert Information) automatically flags suspicious packets: retransmissions, out-of-order segments, zero windows and application-layer errors.

### 4.5 tshark — Wireshark in the terminal

`tshark` is the command-line version of Wireshark. Use it when you have a capture file on a Linux server without a GUI.

```bash
# Read a capture and apply a display filter
tshark -r capture.pcap -Y "tcp.analysis.retransmission"

# Print specific fields
tshark -r capture.pcap -T fields -e frame.number -e ip.src -e tcp.analysis.retransmission

# Count packets by type
tshark -r capture.pcap -q -z io,phs
```

### 4.6 Common signatures to look for

**Retransmissions:** TCP retransmits a segment when no acknowledgement arrives within the retransmission timeout (RTO). In Wireshark: `tcp.analysis.retransmission`. Each retransmission doubles the RTO, so three retransmissions add ~1 + 2 + 4 = 7 seconds of extra latency.

**Zero window:** the receiver advertises a window size of 0, telling the sender to stop. The sender stops and sends window probes every few seconds. In Wireshark: `tcp.analysis.zero_window`. Caused by a slow application that cannot read data fast enough.

**TCP RST (reset):** an abrupt connection termination. Causes: a port that is not listening, a firewall dropping the connection, the application crashing, or a load balancer timing out an idle connection. In Wireshark: `tcp.flags.reset == 1`.

**DNS errors:**
- `NXDOMAIN` (rcode 3): name does not exist. Usually a typo or missing DNS record.
- `SERVFAIL` (rcode 2): the recursive resolver could not complete the query.
- `REFUSED` (rcode 5): the server refused the query (ACL issue).

**TLS alerts:**
- `handshake_failure (40)`: TLS version or cipher mismatch.
- `certificate_expired (45)`: expired certificate.
- `unknown_ca (48)`: certificate from an untrusted CA.
- `bad_certificate (42)`: cert is malformed or the wrong cert is served.

### 4.7 Key terms

| Term | Meaning |
|------|---------|
| **BPF** | Berkeley Packet Filter — the kernel-level filter language for capture filters |
| **PCAP / PCAP-NG** | The standard file format for packet captures |
| **Display filter** | Wireshark/tshark post-capture filter with rich syntax |
| **Capture filter** | BPF expression applied before capture to reduce data volume |
| **Retransmission** | A TCP segment resent because no ACK was received |
| **Zero window** | Receiver signals no buffer space; sender must pause |
| **RST** | TCP Reset — abrupt connection termination |
| **Stream following** | Wireshark feature to reassemble and display the payload of a TCP or HTTP stream |
| **snap length (-s)** | Maximum bytes captured per packet; `-s 0` captures the full packet |
| **Ring buffer** | A fixed-size rotating set of capture files; oldest file overwritten when full |

## 5. Architecture and working principles

```mermaid
%% C04-D24 Where to capture along a request path
flowchart LR
    subgraph CLIENT["Capture point 1 — Client"]
        BR([Browser]) -->|"TLS encrypted\nSees: DNS, TLS handshake\nMisses: plaintext request body"| NIC1([NIC])
    end

    subgraph LB_NODE["Capture point 2 — Load balancer"]
        NIC1 -->|"HTTPS :443"| LB([Load balancer\nTLS termination])
        LB -->|"HTTP :3000\n(plaintext after termination)"| NIC2([NIC])
    end

    subgraph APP_NODE["Capture point 3 — App server"]
        NIC2 --> APP([orders-api])
        APP -->|"TCP :5432"| NIC3([NIC])
    end

    subgraph DB_NODE["Capture point 4 — Database"]
        NIC3 --> DB([PostgreSQL])
    end
```

*Figure C04-D24: Four capture points along the Brewbase request path. Point 1 (client): sees DNS and TLS handshake but only encrypted payload. Point 2 (load balancer LAN interface): sees plaintext HTTP after TLS termination. Point 3 (app server): sees exactly what the application receives. Point 4 (database): sees SQL queries and responses.*

**Choosing a capture point:**
- If the problem is **DNS or TLS**: capture at the client or at the first hop.
- If the problem is **HTTP behaviour** (wrong status code, missing header): capture after TLS termination (at the load balancer's internal interface or on the app server).
- If the problem is **intermittent TCP issues** (retransmissions, resets): capture on the specific link where the problem is suspected.
- If you are unsure: capture on the app server — this is the most useful single point.

## 6. Real-world engineering examples

**Scenario 1 — Intermittent slowness (retransmissions):**
The Brewbase orders-api response time spikes every few minutes. Capturing on the load balancer LAN interface (`tcpdump -i eth1 -w /tmp/lb.pcap port 3000`) and opening in Wireshark shows `tcp.analysis.retransmission` packets every time a spike occurs. The retransmissions happen on the link between the load balancer and one specific app server — the network cable on that server is loose.

**Scenario 2 — Sudden connection drops (RST storm):**
Customers report "connection refused" errors. `tcpdump -nn -c 100 'tcp[tcpflags] & tcp-rst != 0'` on the load balancer shows thousands of RST packets coming from an IP address that belongs to a misconfigured firewall rule added during an earlier change.

**Scenario 3 — DNS failure during deployment:**
After a deployment, the orders-api cannot reach the inventory-api by hostname. `tcpdump -nn udp port 53` on the app server shows `NXDOMAIN` responses for `inventory-api.brewbase.internal` — the DNS record was deleted during the deployment. Fix: add the DNS record back.

## 7. Technical demonstration

### 7.1 Capture basics

```bash
# Capture 100 packets on eth0, show without resolving names
sudo tcpdump -i eth0 -nn -c 100

# Capture HTTP traffic to a file
sudo tcpdump -i any -nn -w /tmp/http.pcap port 80 or port 443

# Read the file back
tcpdump -r /tmp/http.pcap -nn | head -20

# Capture DNS queries
sudo tcpdump -i any -nn udp port 53 -A
```

### 7.2 Ring buffer (continuous capture)

For capturing on a production server without filling the disk:

```bash
sudo tcpdump -i eth0 -nn -w /tmp/capture.pcap -C 100 -W 5 &
# -C 100: rotate every 100 MB
# -W 5: keep only 5 files (500 MB total)
# Files named: capture.pcap, capture.pcap1, capture.pcap2 ...
```

Stop it after the incident:
```bash
sudo pkill tcpdump
```

### 7.3 Read captures with tshark

```bash
# Show all TCP retransmissions
tshark -r /tmp/capture.pcap -Y "tcp.analysis.retransmission" -T fields \
    -e frame.number -e frame.time -e ip.src -e ip.dst -e tcp.seq

# Show DNS errors
tshark -r /tmp/capture.pcap -Y "dns.flags.rcode != 0" -T fields \
    -e dns.qry.name -e dns.flags.rcode

# Follow a TCP stream
tshark -r /tmp/capture.pcap -q -z follow,tcp,ascii,0
```

### 7.4 Capture in a network namespace

If the application runs in a network namespace or container:

```bash
# Find the PID of the process in the namespace
ps aux | grep orders-api

# Enter the namespace and capture
sudo nsenter -t <PID> -n tcpdump -i eth0 -w /tmp/ns-capture.pcap
```

Or with Docker:
```bash
# Get the container's PID
docker inspect --format '{{.State.Pid}}' <container-name>
sudo nsenter -t <PID> -n tcpdump -i eth0 -w /tmp/docker-capture.pcap
```

### 7.5 Wireshark quickstart

1. Open a `.pcap` file: `File → Open`.
2. Apply a display filter: type in the bar above the packet list (e.g., `tcp.analysis.retransmission`).
3. Expert Information: `Analyze → Expert Information` — a list of warnings and errors.
4. Follow a stream: right-click a packet → `Follow → TCP Stream`.
5. Conversation statistics: `Statistics → Conversations` — see which pairs exchanged the most traffic.
6. IO graph: `Statistics → IO Graph` — plot packets/second over time to find spikes.

## 8. Hands-on lab

**Lab C04-LAB22 — Five captures, five culprits**

See `labs/LAB22_Five_Captures_Five_Culprits/README.md` for the full lab guide.

**Summary of tasks:**
You will analyse five provided captures (or captures you generate) and identify the problem in each:
1. A slow page load — caused by TCP retransmissions.
2. Intermittent connection failures — caused by RST packets from a firewall.
3. A service that cannot reach its dependency — caused by DNS NXDOMAIN errors.
4. A TLS handshake that never completes — caused by a TLS alert.
5. Stalled data transfer — caused by a zero-window condition.

For each: state the evidence filter, the finding and the likely cause.

## 9. Common mistakes and troubleshooting

| Symptom | Cause | Fix |
|---------|-------|-----|
| `tcpdump: Permission denied` | Not running with sudo or lacking `CAP_NET_RAW` | `sudo tcpdump ...` |
| Capture file grows too fast | No BPF filter, capturing all traffic on a busy interface | Add a specific BPF filter: `port 3000` |
| Cannot see HTTP content (looks encrypted) | Capturing before TLS termination | Capture after TLS termination (on the backend interface) or use SSLKEYLOGFILE |
| `tshark` display filter syntax error | Using tcpdump BPF syntax in tshark | Wireshark display filters use different syntax (`tcp.port == 80`, not `port 80`) |
| Wireshark shows IP addresses not names | `Preferences → Name Resolution` → enable DNS and use `Analyze → Resolve all addresses` | Or disable resolution if names are wrong |
| Cannot capture in a container | Missing privileges or wrong namespace | Use `nsenter -t <PID> -n` or add `--cap-add NET_ADMIN` to the container |

## 10. Best practices

1. **Always use BPF filters.** Capturing all traffic on a 10 Gbps link fills a disk in minutes and saturates the CPU.
2. **Use ring buffers on production servers.** `-C 100 -W 5` limits disk usage while ensuring you have recent data when an incident occurs.
3. **Capture to a file, not to stdout.** Real-time display (`tcpdump -A`) misses packets on busy interfaces.
4. **Store captures with metadata.** Name files with the timestamp and description: `orders-api-retransmissions-20261118-1403.pcap`.
5. **Be aware of privacy laws.** Captures can contain passwords, session tokens, medical data and payment details. In GDPR jurisdictions, capturing on user-facing interfaces requires a lawful basis.
6. **Never capture production TLS keys.** `SSLKEYLOGFILE` captures session keys — only use this in a lab.
7. **Understand the difference between capture and display filters.** BPF (capture) filters are limited; Wireshark display filters are powerful. Use both.
8. **Correlate with timestamps.** A capture without timestamps is hard to correlate with application logs. `tcpdump -tttt` prints human-readable timestamps.
9. **Delete captures after analysis.** pcap files stored on shared servers are a data breach risk.

## 11. Knowledge check

1. You want to capture only TCP traffic on port 3000 to a file on `eth0`. Which command is correct?
   - a) `tcpdump -i eth0 -w capture.pcap tcp port 3000 -nn`
   - b) `tcpdump -i eth0 tcp.port==3000 -w capture.pcap`
   - c) *`sudo tcpdump -i eth0 -nn -w capture.pcap tcp port 3000`*
   - d) `tshark -i eth0 tcp.port==3000 -w capture.pcap`

2. The Wireshark display filter `tcp.analysis.retransmission` shows 50 packets in a 10-second window. What does this indicate?
   - a) The TCP window size is too large
   - b) The server is behind a NAT device
   - c) *Significant packet loss on the path; the sender is resending segments that were not acknowledged*
   - d) The client is sending too many connections

3. What is the difference between a BPF capture filter and a Wireshark display filter?
   - a) BPF filters are for DNS; Wireshark display filters are for HTTP
   - b) They use the same syntax but BPF filters run faster
   - c) *BPF capture filters run in the kernel and reduce what is captured; Wireshark display filters run after capture on the full packet data and use a different, richer syntax*
   - d) Display filters are only available in the paid Wireshark version

4. You see `tcp.flags.reset == 1` packets in a capture immediately after a client sends a SYN. What does this mean?
   - a) The TCP handshake is completing normally
   - b) The server is busy and asking the client to retry
   - c) The client disconnected gracefully
   - d) *Nothing is listening on the destination port, or a firewall is rejecting the connection*

5. What is a zero-window condition?
   - a) The TCP sequence number has wrapped around to zero
   - b) The DNS record has a TTL of zero
   - c) *The receiver has no buffer space and has told the sender to pause by advertising a window size of 0*
   - d) The TLS session key has expired

6. Where should you capture to see plaintext HTTP traffic on a system that terminates TLS at the load balancer?
   - a) On the client
   - b) On the internet router
   - c) On the load balancer's external interface
   - d) *On the load balancer's internal interface or on the application server (after TLS termination)*

7. The `tshark` command `tshark -r cap.pcap -Y "dns.flags.rcode != 0"` shows many entries. What does this mean?
   - a) DNS traffic is encrypted
   - b) The capture was taken on the wrong interface
   - c) DNS queries are being forwarded correctly
   - d) *DNS queries are returning errors (NXDOMAIN, SERVFAIL or similar)*

8. You are capturing traffic on a production server that handles customer orders. What must you consider before starting?
   - a) Nothing — capturing is always allowed on your own servers
   - b) Only capture if the CEO has approved it
   - c) *Data protection and privacy requirements — captures may contain personal data, passwords or payment information; ensure you have a lawful basis and delete captures after use*
   - d) You must disable TLS first to capture useful data

## 12. Practical assignment

**Task:** Generate and analyse captures for three common network problems.

Using your `ubu1` VM:
1. **Retransmission capture:** use `tc netem` to add 20% packet loss on `lo`. Connect `nc -l 9999` as a server and send data with `nc localhost 9999`. Capture with `tcpdump` and find retransmissions in Wireshark.
2. **DNS error capture:** query a non-existent hostname (`dig nonexistent.brewbase.test`). Capture with `tcpdump udp port 53`. Open in tshark with `dns.flags.rcode != 0` and explain what you see.
3. **TLS alert capture:** connect `openssl s_client` to a server with a self-signed cert that your system does not trust. Capture the TLS alert in Wireshark.

For each capture:
- State the BPF filter you used.
- State the display filter you used to find the problem.
- Identify the specific packet that shows the problem and describe the evidence.

**Acceptance criteria:**
- Three separate `.pcap` files submitted.
- Three analysis write-ups, each naming the display filter and the evidence packet.
- Packet loss removed: `sudo tc qdisc del dev lo root`.

## 13. Lesson summary

Packet captures are the definitive source of truth for network-layer problems. `tcpdump` captures raw traffic at the kernel level using BPF filters to limit scope; Wireshark and `tshark` analyse the resulting `.pcap` files with a richer display filter language and automatic problem detection.

The five most important signatures in a capture are: TCP retransmissions (packet loss), zero-window (slow receiver), RST (abrupt termination or firewall), DNS NXDOMAIN/SERVFAIL (name resolution failure), and TLS alert (certificate or cipher problem).

The choice of capture point matters: capturing before TLS termination shows only encrypted payload; capturing after termination (on the internal network) shows plaintext HTTP. Always use BPF filters to limit volume, ring buffers on production systems to avoid filling disk, and handle captures with the same care as any sensitive data.

## 14. Further learning

- **Wireshark documentation:** `wireshark.org/docs/` — user guide and display filter reference.
- **tcpdump BPF filter expressions:** `man pcap-filter` — the complete BPF expression language.
- **The Wireshark Book (Gerald Combs et al.):** comprehensive reference for Wireshark features.
- **Packet Analysis with Wireshark (Anish Nath):** practical use cases including real capture analysis.
