---
id: C04-L11
course: C04
module: C04-M4
title: TCP and UDP in the wire
level: intermediate
type: mixed
estimated_minutes: 150
prerequisites: [C04-L07]
environment: local-vm
cost: "Free"
tools: ["The ubu1 lab VM (Ubuntu Server 24.04) with netlab from C04-L02", "iproute2 (ip, ss, tc)", "netcat-openbsd (nc)", "tcpdump and tshark", "iperf3", "Python 3 (any OS) for the header-decoding demo"]
diagrams: [C04-D12]
labs: [C04-LAB11]
browser: {runtime: simulation, mode: practice, engine: SIM-NET}
deprecations: []
status: draft
last_reviewed: 2026-11-12
validated_on: null
---

# TCP and UDP in the wire

## 1. Lesson introduction

It is Saturday morning and the tills in a Brewbase coffee shop are slow. Every order takes eight seconds to appear on the barista board instead of a fraction of a second. The network team says "ping is fine, 3 ms". The developers say "the orders-api answers in 40 ms". Both are telling the truth, and the shop is still slow.

Problems like this live in the **transport layer**, the layer between the IP routing you learned in C04-L07 and the applications you met in C01. IP moves packets from one machine to another and promises nothing: packets can be lost, duplicated or delivered out of order. Applications want something else: "deliver my order to the orders-api process, completely and in the right order, or tell me clearly that you could not". Two protocols fill that gap for almost all traffic you will ever see:

- **TCP** (Transmission Control Protocol) builds a reliable, ordered byte stream out of unreliable packets. Web pages, APIs, SSH, database connections and email all use it.
- **UDP** (User Datagram Protocol) adds almost nothing to IP: a port number and a checksum. DNS lookups, video calls, game traffic and the QUIC protocol under HTTP/3 use it.

Engineers who can read these protocols "in the wire" (in a packet capture) answer questions that otherwise turn into week-long arguments:

- "Is the server refusing us, or is something silently dropping our packets?" (A reset arrives in microseconds; a drop makes the client wait and retry for minutes. Section 4.5.)
- "Why does the server have 4,000 connections stuck in CLOSE_WAIT?" (The application forgot to close them. Section 4.9.)
- "Why is the transfer slow when ping is fast?" (Retransmissions, a full receive window, or both. Sections 4.7 and 4.8; the Saturday-morning mystery is solved in section 6.)

**The problem this lesson solves:** without a packet-level picture of TCP and UDP, "the network is slow" and "connection refused" are guesses. With it, you can point at the exact packet where things went wrong.

## 2. Prerequisites

- **C04-L07 Routing and the path a packet takes:** you can explain how an IP packet reaches another network and read `ip route`.
- **C04-L02:** the `ubu1` lab VM with netlab installed; you can run `ip netns exec` and read `ss` output at a basic level.
- **C01-L12:** you have run a small server that listens on a port and know the difference between listening on `127.0.0.1` and `0.0.0.0`. This lesson explains what happens underneath.
- Comfortable with binary and hexadecimal (C01-L01) and with reading a packet capture at the level of C04-L01.

**Self-check:**
1. What does a router look at to decide where a packet goes next, and does it care which application sent the packet?
2. If two browser tabs talk to the same web server at the same time, how does your laptop know which tab each reply belongs to?
3. What is the difference between "connection refused" and "connection timed out" in your experience?

Question 2 is the heart of section 4.2. Keep your answers and compare at the end.

## 3. Learning objectives

After this lesson you will be able to:

1. **Explain** ports, sockets and the 5-tuple, and **identify** which process owns a listening socket with `ss` (Linux) and `Get-NetTCPConnection` (Windows).
2. **Describe** the TCP three-way handshake, sequence and acknowledgement numbers, flow control with the receive window, and connection teardown with FIN and RST.
3. **Identify** retransmissions, resets and zero-window conditions in a packet capture.
4. **Compare** TCP, UDP and QUIC and **choose** the right transport for a given workload.

## 4. Conceptual explanation

### 4.1 Why IP is not enough

An IP packet carries a source address and a destination address. That is enough to deliver it to the right **machine**, but a machine runs many programs at once: a web server, an SSH daemon, a DNS resolver, three browser tabs. IP alone also gives no guarantees: a busy router may drop a packet, two packets may take different paths and arrive in the wrong order, and nobody tells the sender.

A **transport protocol** solves two problems on top of IP:

1. **Multiplexing:** deliver each piece of data to the right program on the machine. Both TCP and UDP do this with **port numbers**.
2. **Reliability (optional):** make sure every byte arrives exactly once and in order, and slow down when the network is congested. TCP does this; UDP deliberately does not and leaves it to the application.

The transport layer runs in the operating system's **kernel**, not in your application. When a Python program calls `send()`, the kernel splits the data into segments, numbers them, keeps copies until they are acknowledged and retransmits the lost ones. The application never sees individual packets. That is why a "slow network" can be invisible in application logs, and why you need captures and `ss` to see it.

### 4.2 Ports, sockets and the 5-tuple

A **port** is a 16-bit number (0 to 65,535) that names an endpoint inside one machine. Port ranges have conventional uses:

| Range | Name | Typical use |
|---|---|---|
| 0-1023 | Well-known (system) ports | Standard services: 22 SSH, 53 DNS, 80 HTTP, 443 HTTPS. On Linux, binding to them needs root or the `CAP_NET_BIND_SERVICE` capability |
| 1024-49151 | Registered ports | Assigned by IANA to applications on request: 3306 MySQL, 5432 PostgreSQL, 6379 Redis/Valkey |
| 49152-65535 | Dynamic ports, as IANA defines them | Temporary client ports |

An **ephemeral port** is the temporary port the operating system picks for the client side of a connection. The client program does not choose it; the kernel takes a free one from its configured range. Each OS uses its own range:

```bash
# Ubuntu 24.04: show the ephemeral port range
cat /proc/sys/net/ipv4/ip_local_port_range
```

```text
32768	60999
```

That is 28,232 ports (60,999 - 32,768 + 1). Windows uses 49152-65535 by default (`netsh int ipv4 show dynamicport tcp` shows it). Remember the number 28,232: section 6 shows an outage caused by running out of it.

A **socket** is the operating system object a program uses to send and receive through a port. A socket is identified by an IP address plus a port, written `10.11.0.20:7000`. You will see two kinds in `ss`:

- A **listening socket** waits for new TCP connections on a local address and port. A web server has one listening socket on `0.0.0.0:80`.
- A **connected socket** represents one conversation. Every accepted connection gets its own connected socket, while the listening socket keeps listening.

How does the kernel know which connected socket an arriving packet belongs to? It looks at five values together, the **5-tuple**:

```text
protocol   source IP     source port   destination IP   destination port
TCP        10.11.0.10    43512         10.11.0.20       7000
```

Two browser tabs talking to the same server differ only in their source port, and that is enough. A server on port 443 can hold 50,000 simultaneous connections because each has a different client address or client port. That answers self-check question 2.

**Which process owns a socket?** On Linux, `ss` (socket statistics, part of iproute2; it replaces the deprecated `netstat`) shows it:

```bash
# Ubuntu 24.04: listening TCP sockets, numeric, with the owning process (sudo shows every user's processes)
sudo ss -tlnp
```

```text
State   Recv-Q  Send-Q   Local Address:Port   Peer Address:Port  Process
LISTEN  0       4096     127.0.0.53%lo:53          0.0.0.0:*      users:(("systemd-resolve",pid=612,fd=15))
LISTEN  0       4096           0.0.0.0:22          0.0.0.0:*      users:(("sshd",pid=901,fd=3))
```

The flags spell what you asked for: `-t` TCP, `-l` listening only, `-n` numbers instead of names (`22` rather than `ssh`), `-p` process. Use `-u` for UDP and `-a` for all states. For a LISTEN socket, `Send-Q` is the backlog limit (how many completed handshakes may wait for the application to `accept()` them) and `Recv-Q` is how many are waiting right now. A Recv-Q that keeps growing on a listener means the application is too slow to accept connections. Your PIDs and list will differ from this example (the exact list depends on what is installed on your VM).

On Windows (PowerShell):

```powershell
# Windows 11 / Windows Server: listening sockets and the owning process name
Get-NetTCPConnection -State Listen |
  Select-Object LocalAddress, LocalPort, OwningProcess,
    @{n='Process'; e={(Get-Process -Id $_.OwningProcess).ProcessName}}
```

`netstat -ano` also works on Windows (the last column is the PID).

### 4.3 UDP: a port number and a checksum

UDP adds an 8-byte header to the data and sends it as one IP packet:

| Field | Size | Meaning |
|---|---|---|
| Source port | 16 bits | Where replies should go |
| Destination port | 16 bits | Which program should receive it |
| Length | 16 bits | Header plus data, in bytes |
| Checksum | 16 bits | Detects corruption; optional in IPv4, mandatory in IPv6 |

That is all. One `sendto()` call produces one **datagram**, the name for a UDP message; the receiver gets it whole or not at all. There is no handshake, no acknowledgement, no retransmission, no ordering and no slowing down when the network is busy. If a datagram is lost, nobody is told.

Why would anyone want that? Because sometimes reliability costs more than it is worth:

- **DNS:** a lookup is one small question and one small answer. Setting up a TCP connection first would add a full round trip before the question is even asked. If the answer is lost, the resolver simply asks again after a timeout (C04-L12).
- **Voice, video and games:** a voice sample that arrives 300 ms late is useless. Better to skip it and play the next one than to stall the call while TCP retransmits.
- **Protocols that do their own reliability:** QUIC (section 4.10) builds a smarter reliable transport on top of UDP.

What happens when a UDP datagram reaches a port where nothing listens? The receiving kernel usually answers with an **ICMP "port unreachable"** message (C04-L07 introduced ICMP). A firewall may suppress it, in which case the sender hears nothing. Because there is no connection, "no reply" in UDP can mean "lost", "filtered" or "the service is just slow", which is why UDP troubleshooting relies on captures at both ends.

### 4.4 The TCP header, field by field

TCP's unit of data is a **segment**: a TCP header plus a slice of the application's byte stream. The header is at least 20 bytes and at most 60 (the extra 40 are **options**):

| Field | Size | What it is for |
|---|---|---|
| Source port, destination port | 16 bits each | Multiplexing, exactly as in UDP |
| Sequence number | 32 bits | The position in the sender's byte stream of the first byte in this segment |
| Acknowledgement number | 32 bits | "I have received every byte before this number; send me this one next" |
| Data offset | 4 bits | Header length in 32-bit words (5 = 20 bytes, 15 = 60 bytes) |
| Flags | 8 bits used | Control bits, below |
| Window | 16 bits | How many more bytes the sender of this segment is willing to receive (flow control, section 4.7) |
| Checksum | 16 bits | Detects corruption of header and data |
| Urgent pointer | 16 bits | Almost never used today |
| Options | 0-40 bytes | MSS, window scale, SACK, timestamps |

The **flags** are single bits that say what kind of segment this is. The six you must know:

| Flag | Name | Meaning | tcpdump shows |
|---|---|---|---|
| SYN | Synchronise | "I want to open a connection; my sequence numbers start here" | `S` |
| ACK | Acknowledge | The acknowledgement number field is valid (set on every segment after the first) | `.` |
| FIN | Finish | "I have no more data to send" (a polite close of one direction) | `F` |
| RST | Reset | "This connection does not exist or is aborted; forget it" | `R` |
| PSH | Push | "Hand this data to the application now rather than waiting for more" | `P` |
| URG | Urgent | The urgent pointer is valid (legacy) | `U` |

Two more, ECE and CWR, carry Explicit Congestion Notification signals (tcpdump shows `E` and `W`). tcpdump combines letters, so `[S.]` means SYN+ACK, `[P.]` means PSH+ACK, `[F.]` means FIN+ACK and `[R.]` means RST+ACK.

**Options** negotiated in the handshake matter in captures:

- **MSS** (maximum segment size): the largest payload the sender wants to receive in one segment. On Ethernet with a 1,500-byte MTU and IPv4 it is 1,500 - 20 (IP header) - 20 (TCP header) = **1,460** bytes; with IPv6 (40-byte header) it is 1,440. (C04-L17 shows what happens when a tunnel makes the real MTU smaller.)
- **Window scale** (`wscale`): a multiplier for the 16-bit window field, explained in section 4.7.
- **SACK permitted:** both sides may use selective acknowledgements (section 4.8).
- **Timestamps** (`TS val ... ecr ...`): help measure round-trip time and protect against old, wrapped-around sequence numbers. They use 12 bytes of every segment, so with timestamps on, a 1,460-byte MSS carries 1,448 bytes of data per segment.

Section 7 decodes a real 40-byte SYN header byte by byte with a short Python script.

### 4.5 Opening a connection: the three-way handshake

Before any data flows, both sides must agree that the connection exists and must learn each other's starting sequence number. That takes three segments:

1. **SYN** (client → server): "I want to talk. My first sequence number is 2,814,070,657." This starting number is the **initial sequence number (ISN)**. Modern systems pick it unpredictably so that an attacker who cannot see the traffic cannot guess it and inject fake segments.
2. **SYN-ACK** (server → client): "Agreed. I acknowledge your SYN: the next byte I expect from you is 2,814,070,658. My own ISN is 1,090,322,006." A SYN counts as one byte of sequence space, which is why the acknowledgement is the ISN plus one.
3. **ACK** (client → server): "I acknowledge your SYN: next I expect 1,090,322,007." The connection is now **ESTABLISHED** on both sides and data can flow.

In tcpdump output (`-n` numeric addresses, `-S` absolute sequence numbers) it looks like this. This is an illustrative example written to match what Linux produces between two namespaces; your numbers will differ:

```text
10.11.0.10.43512 > 10.11.0.20.7000: Flags [S], seq 2814070657, win 64240, options [mss 1460,sackOK,TS val 1820 ecr 0,nop,wscale 7], length 0
10.11.0.20.7000 > 10.11.0.10.43512: Flags [S.], seq 1090322006, ack 2814070658, win 65160, options [mss 1460,sackOK,TS val 993 ecr 1820,nop,wscale 7], length 0
10.11.0.10.43512 > 10.11.0.20.7000: Flags [.], ack 1090322007, win 502, options [nop,nop,TS val 1820 ecr 993], length 0
```

Why three segments and not two? Each side must prove that it received the other side's ISN. Two messages would confirm only the client's number.

**What failure looks like, which is the most useful thing in this section:**

| What the client sees | What is on the wire | Most likely cause |
|---|---|---|
| "Connection refused", in well under a second | SYN → **RST,ACK** comes back | The host is reachable but nothing listens on that port, or a firewall rule uses `reject with tcp reset` |
| "Connection timed out" after a long wait | SYN, then the same SYN again after 1 s, 2 s, 4 s ... no reply | A firewall silently drops (DROP), a routing problem (no return route), or the host is down |
| "No route to host" quickly | SYN → ICMP host/admin-prohibited, or no ARP reply | Wrong subnet, host down on the local LAN, or a firewall using `reject` with ICMP |

On Linux, `net.ipv4.tcp_syn_retries` defaults to 6. The first retry waits 1 second and each wait doubles, so the client gives up after about 1 + 2 + 4 + 8 + 16 + 32 + 64 = **127 seconds**. That is why a firewall that drops packets makes applications "hang for two minutes", while a reset fails instantly. C04-L10 used exactly this difference to explain DROP versus REJECT.

### 4.6 Sequence and acknowledgement numbers

TCP numbers **bytes**, not segments. If the client's ISN is 2,814,070,657, the first data byte has number 2,814,070,658 and a segment carrying 20 bytes covers 2,814,070,658 to 2,814,070,677. The receiver acknowledges with the number of the **next byte it expects**, 2,814,070,678. Acknowledgements are **cumulative**: "ACK 2,814,070,678" means "every byte before this one has arrived".

Large raw numbers are hard to read, so Wireshark and tcpdump (without `-S`) show **relative** numbers, counting from the ISN as 0:

```text
10.11.0.10.43512 > 10.11.0.20.7000: Flags [P.], seq 1:21, ack 1, win 502, length 20
10.11.0.20.7000 > 10.11.0.10.43512: Flags [.], ack 21, win 509, length 0
```

Read the first line as: "bytes 1 up to (not including) 21, which is 20 bytes, and I have received your bytes up to 1". The server's reply "ack 21" confirms all 20. In Wireshark you can switch between relative and raw numbers; the raw value is in the field `tcp.seq_raw`.

A worked example. The client sends three segments of 1,448 bytes each, starting at relative sequence 1:

| Segment | seq (relative) | Length | Covers bytes | Receiver's ACK after it |
|---|---|---|---|---|
| A | 1 | 1,448 | 1-1,448 | 1,449 |
| B | 1,449 | 1,448 | 1,449-2,896 | 2,897 |
| C | 2,897 | 1,448 | 2,897-4,344 | 4,345 |

If segment B is lost, the receiver still gets C but cannot acknowledge past the gap, so it keeps sending "ACK 1,449". Those repeated acknowledgements are called **duplicate ACKs**, and they are the sender's first clue that something went missing (section 4.8).

The receiver does not have to acknowledge every segment individually: Linux typically sends one ACK for every two full segments, or after a short delay (**delayed ACK**). One ACK can therefore confirm several segments.

### 4.7 Flow control: the receive window

Every TCP endpoint has a **receive buffer** in the kernel. Arriving data waits there until the application reads it. If the application reads slowly, the buffer fills. **Flow control** stops a fast sender from overflowing a slow receiver.

Every segment carries a **window** value: "I have this many bytes of free buffer space; you may send that much beyond what I have acknowledged". The sender keeps at most that many unacknowledged bytes in flight. As the receiver acknowledges data and the application reads it, the window "slides" forward: this is the **sliding window**.

**Window scaling.** The window field is only 16 bits, so its maximum is 65,535 bytes. That is far too small for fast, long-distance links. The maximum throughput of one TCP connection is roughly window ÷ round-trip time:

```text
65,535 bytes × 8 bits ÷ 0.080 s (80 ms RTT) ≈ 6.55 Mbit/s, whatever the link speed
```

The **window scale** option fixes this: both sides announce a shift count in the SYN, and the window field is then multiplied by 2 to that power. With `wscale 7` the multiplier is 128, so the `win 502` in the handshake example above means 502 × 128 = 64,256 bytes. The maximum shift is 14, allowing windows of about 1 GiB (65,535 × 2¹⁴ = 1,073,725,440 bytes). Because the scale factor is only sent in the SYN, a capture started in the middle of a connection cannot know it, and Wireshark then shows unscaled (misleading) window sizes. Always start captures before the connection opens when windows matter.

**Bandwidth-delay product (BDP).** The window needed to fill a link is bandwidth × round-trip time. For a 100 Mbit/s link with 40 ms RTT: 100,000,000 ÷ 8 × 0.040 = **500,000 bytes**. Linux tunes receive buffers automatically up to `net.ipv4.tcp_rmem`'s maximum, so you rarely set this by hand, but you must recognise when the window is the bottleneck.

**Zero window.** If the receiving application stops reading, the buffer fills and the receiver advertises **window 0**: "stop, I have no room". The sender stops and periodically sends tiny **window probes** to ask whether space has opened. In Wireshark these appear as `TCP ZeroWindow` and `TCP ZeroWindowProbe` (display filter `tcp.analysis.zero_window`), and when space appears the receiver sends a `TCP Window Update`. A zero window is not a network fault: it means **the receiving application is too slow**, for example a database client that is busy elsewhere or a log shipper whose disk is full. This is one of the most valuable things a capture can tell you, because it moves the investigation from the network team to the application team with evidence.

### 4.8 Retransmission, slow start and congestion control

TCP keeps a copy of every byte it has sent until that byte is acknowledged. It retransmits in two situations:

1. **Timeout.** If no acknowledgement arrives within the **retransmission timeout (RTO)**, the sender resends the oldest unacknowledged segment. The RTO is calculated from measured round-trip times (it starts at 1 second for a new connection; Linux never goes below 200 ms) and doubles after each failed attempt. Timeouts are slow and expensive: the connection sits idle while it waits.
2. **Fast retransmit.** When the sender receives **three duplicate ACKs** for the same number (section 4.6), it concludes that the segment starting at that number was lost and resends it immediately, without waiting for the timer. With **SACK** (selective acknowledgement), the receiver also says exactly which later blocks it does have ("I'm missing 1,449-2,896, but I have 2,897-4,344"), so the sender resends only the hole.

In Wireshark, the display filter `tcp.analysis.retransmission` shows segments that repeat data already sent (fast retransmissions are flagged as well, with the extra label `tcp.analysis.fast_retransmission`). If the capture point is *after* the place where packets are lost, you will also see `TCP Previous segment not captured` just before the retransmission arrives, which tells you roughly where the loss happened. A few retransmissions are normal on the internet; a steady stream (more than about 1 % of segments) on a LAN means a real problem such as a faulty cable, an overloaded link or a duplex mismatch.

**Congestion control** protects the *network*, while flow control protects the *receiver*. The sender keeps a second limit, the **congestion window (cwnd)**, which it adjusts based on what it learns about the path. It may only have min(receive window, cwnd) bytes in flight.

- **Slow start:** a new connection starts with a cwnd of 10 segments on Linux and roughly doubles it every round trip while all is well. The name is historical: the growth is exponential.
- **Congestion avoidance:** after the first loss (or once cwnd reaches a threshold), growth becomes gentle.
- **Reaction to loss:** a loss is read as "the path is full", so cwnd is cut, then grows again.

Congestion control in one diagram (illustrative numbers, one row per round trip):

```text
RTT  cwnd  (each # = 4 segments)                      what is happening
  1    10  ###                                        slow start: initial window of 10 segments
  2    20  #####                                      doubles every round trip
  3    40  ##########
  4    80  ####################                       a loss is detected (3 duplicate ACKs)
  5    56  ##############                             cut: CUBIC keeps 70 % (older Reno kept 50 %)
  6    58  ###############                            congestion avoidance: slow, careful growth
  7    61  ###############
  8    65  ################                           ... until the next loss, and the cycle repeats
```

Ubuntu uses the **CUBIC** algorithm by default (`sysctl net.ipv4.tcp_congestion_control` prints `cubic`); Google's **BBR** is an alternative that models bandwidth and RTT instead of reacting only to loss. You do not need to tune these in this course. You need to recognise the consequences: every new connection starts slowly, so reusing connections (HTTP keep-alive, connection pools, C04-L14) is faster than opening a new one per request, and packet loss hurts throughput far more than its percentage suggests.

### 4.9 Closing a connection: FIN, RST, TIME_WAIT and CLOSE_WAIT

A TCP connection carries two independent byte streams, one in each direction, and each side closes its own direction separately:

1. The side that finishes first (the **active closer**) sends **FIN**.
2. The other side acknowledges it. Its application is told "end of data" (a `read()` returns 0 bytes).
3. When that application has also finished, it calls `close()`, and its kernel sends its own **FIN**.
4. The active closer acknowledges, and the connection is gone.

Often steps 2 and 3 travel together as one `FIN,ACK` segment, so a capture shows three segments rather than four:

```text
10.11.0.10.43512 > 10.11.0.20.7000: Flags [F.], seq 21, ack 1, win 502, length 0
10.11.0.20.7000 > 10.11.0.10.43512: Flags [F.], seq 1, ack 22, win 509, length 0
10.11.0.10.43512 > 10.11.0.20.7000: Flags [.], ack 2, win 502, length 0
```

Like SYN, a FIN uses one sequence number, which is why the server acknowledges 22 after the client's data ended at 21.

**RST** is different: it aborts. No acknowledgement, no waiting; both sides forget the connection at once and any data in flight is lost. Resets are sent when:

- a SYN reaches a port where nothing listens ("connection refused");
- a segment arrives for a connection the receiver does not know, for example after a server restart or after a firewall or NAT device forgot an idle connection (C04-L09's connection tracking);
- an application closes a socket while unread data is still waiting in its receive buffer, or deliberately aborts;
- a firewall, load balancer or proxy is configured to end connections that way.

The application sees "Connection reset by peer" (Linux `ECONNRESET`). When you meet that error, capture at both ends: the side that **sent** the RST, or the middle box that **injected** it, is the one to investigate.

**TIME_WAIT.** After the active closer sends the last ACK, it does not free the connection immediately. It waits in **TIME_WAIT** for twice the maximum segment lifetime (on Linux a fixed **60 seconds**) for two reasons: if that last ACK is lost, the other side will resend its FIN and must get an answer; and old delayed segments from this connection must die out before a new connection with the same 5-tuple could confuse them for its own. TIME_WAIT is normal and harmless in small numbers. Thousands of them on a busy *client* can exhaust ephemeral ports to one destination (section 6). Do not "fix" it by shortening timers; reuse connections instead.

**CLOSE_WAIT.** The passive side enters CLOSE_WAIT when the peer's FIN arrives, and stays there until **its own application** calls `close()`. The kernel cannot do that for the application. A handful of CLOSE_WAIT sockets that come and go is fine. **Hundreds that never go away mean an application bug**: code that forgets to close connections on an error path. Each leaked socket holds a file descriptor, and eventually the process fails with "Too many open files".

Count states with `ss`:

```bash
# Ubuntu 24.04: summary, then count sockets in one state (-H hides the header line)
ss -s
ss -Htan state close-wait | wc -l
ss -tan state time-wait
```

The full set of states and the transitions between them are drawn in section 5.

### 4.10 QUIC, and choosing a transport

TCP has two built-in limits that modern web traffic runs into:

- **Head-of-line blocking:** TCP delivers one ordered byte stream. If one segment is lost, everything behind it waits, even data that belongs to a completely different web request sharing the connection.
- **Slow set-up and ossification:** a new HTTPS connection needs the TCP handshake and then the TLS handshake (C04-L15) before the first request. TCP lives in operating system kernels and middleboxes inspect its headers, so changing it takes many years.

**QUIC** (RFC 9000, published 2021) is a newer transport that runs **on top of UDP**, normally on port 443, and is implemented in applications and libraries rather than in the kernel. It provides:

- reliable, ordered **streams**, many per connection; a loss delays only the stream it belongs to;
- **TLS 1.3 built in**, with the transport and encryption handshakes combined, so a new connection is ready after one round trip (and a resumed one can send data immediately, "0-RTT");
- **connection IDs** instead of the 5-tuple, so a phone moving from Wi-Fi to mobile data keeps its connection;
- encrypted transport headers, so middleboxes cannot interfere with (or easily observe) its internals.

HTTP/3 is HTTP carried over QUIC; C04-L14 compares it with HTTP/1.1 and HTTP/2. Some corporate networks block UDP 443, so browsers always keep TCP as a fallback.

**Choosing a transport** comes down to two questions: does every byte matter, and is late data still useful?

| Workload | Transport | Why |
|---|---|---|
| REST API, database connection, SSH, file transfer, backups | TCP (or QUIC for HTTP/3) | Every byte must arrive in order; a short delay is acceptable |
| DNS lookup | UDP, falling back to TCP for large answers and zone transfers | One small question and answer; a retry is cheaper than a handshake |
| Voice or video call, live game state | UDP (RTP, WebRTC, or a custom protocol) | Late data is useless; the application hides small losses |
| Metrics fire-and-forget (StatsD style) | UDP | Losing an occasional sample is fine; the sender must never block |
| Web browsing on mobile networks | QUIC (HTTP/3) where available | Faster set-up, no cross-request head-of-line blocking, survives network changes |

### 4.11 Measuring latency and throughput: ping, iperf3 and nc

- **Latency** is how long a round trip takes. `ping` measures it with ICMP echo requests (C04-L07). It tells you the path's base RTT, not how fast TCP will be.
- **Throughput** is how many bits per second a connection actually achieves. **iperf3** measures it: run `iperf3 -s` on one end (it listens on TCP port 5201) and `iperf3 -c <server>` on the other. By default it sends for 10 seconds and reports each second, including a `Retr` column (TCP retransmissions). `-R` reverses the direction, `-P 4` runs four parallel streams, and `-u -b 50M` sends UDP at 50 Mbit/s and reports loss and jitter instead.
- **nc** (netcat; Ubuntu installs the OpenBSD variant `netcat-openbsd`) is the quickest way to create a TCP or UDP listener or client by hand: `nc -l 7000` listens, `nc 10.11.0.20 7000` connects, `-u` switches to UDP, `-v` prints what happened, `-z` only tests whether a port accepts connections, and `-N` closes the sending direction (sends FIN) when its input ends.

### Key terms

| Term | What it means | Often confused with |
|---|---|---|
| Port | 16-bit number naming an endpoint inside a host | An interface or a "physical port" on a switch |
| Ephemeral port | Temporary client port chosen by the OS (Linux 32768-60999) | The server's well-known port |
| Socket | OS object for sending and receiving through an address and port | A connection (a listening socket has no peer) |
| 5-tuple | Protocol, source IP, source port, destination IP, destination port | The 4-tuple (same without protocol) |
| Segment / datagram | TCP's and UDP's data units | Packet (IP) and frame (Ethernet) |
| ISN | Initial sequence number chosen in the SYN | Relative sequence number 0 or 1 in Wireshark |
| Cumulative ACK | "Every byte before this number has arrived" | An acknowledgement of one particular segment |
| Receive window | Free buffer space the receiver advertises (flow control) | Congestion window (sender's estimate of the path) |
| Zero window | Receiver advertises no space: its application is not reading | Packet loss |
| Retransmission | Data sent again because it was not acknowledged | Duplicate ACK (the receiver's signal) |
| RST | Abort; the connection is forgotten immediately | FIN (an orderly close of one direction) |
| TIME_WAIT | Active closer waits 60 s (Linux) after closing | CLOSE_WAIT (waiting for *our* application to close) |
| QUIC | Encrypted, multi-stream transport over UDP; carries HTTP/3 | "UDP is unreliable", which is true of UDP but not of QUIC |

## 5. Architecture and working principles

Every TCP connection is a small state machine kept by the kernel on each side. `ss -tan` shows the current state of every socket, and almost every TCP problem shows up as sockets stuck in the wrong state.

```mermaid
%% C04-D12 TCP connection lifecycle
stateDiagram-v2
    state "CLOSED" as CLOSED
    state "LISTEN" as LISTEN
    state "SYN-SENT" as SYN_SENT
    state "SYN-RECEIVED" as SYN_RCVD
    state "ESTABLISHED" as ESTAB
    state "FIN-WAIT-1" as FIN_WAIT_1
    state "FIN-WAIT-2" as FIN_WAIT_2
    state "CLOSING" as CLOSING
    state "TIME-WAIT" as TIME_WAIT
    state "CLOSE-WAIT" as CLOSE_WAIT
    state "LAST-ACK" as LAST_ACK

    [*] --> CLOSED
    CLOSED --> LISTEN: server app calls listen()
    CLOSED --> SYN_SENT: client app calls connect(), send SYN
    LISTEN --> SYN_RCVD: SYN arrives, send SYN+ACK
    SYN_SENT --> ESTAB: SYN+ACK arrives, send ACK
    SYN_SENT --> CLOSED: RST arrives (connection refused)
    SYN_RCVD --> ESTAB: ACK arrives
    ESTAB --> FIN_WAIT_1: our app closes first, send FIN
    ESTAB --> CLOSE_WAIT: peer FIN arrives, send ACK
    FIN_WAIT_1 --> FIN_WAIT_2: ACK of our FIN arrives
    FIN_WAIT_1 --> CLOSING: peer FIN arrives first (simultaneous close)
    FIN_WAIT_2 --> TIME_WAIT: peer FIN arrives, send ACK
    CLOSING --> TIME_WAIT: ACK of our FIN arrives
    TIME_WAIT --> CLOSED: 2 x MSL timer expires (60 s on Linux)
    CLOSE_WAIT --> LAST_ACK: our app calls close(), send FIN
    LAST_ACK --> CLOSED: ACK of our FIN arrives
    ESTAB --> CLOSED: RST sent or received (abort)
```

*Figure C04-D12: the TCP connection lifecycle as seen by one endpoint.*

1. A server application calls `listen()`; its socket enters **LISTEN** and waits.
2. A client application calls `connect()`; its kernel sends a SYN and the socket enters **SYN-SENT**. If a RST comes back, the attempt ends at once: "connection refused".
3. The server's kernel answers the SYN with SYN+ACK; that half-open connection is **SYN-RECEIVED** (`SYN-RECV` in `ss`). When the client's ACK arrives, both sides are **ESTABLISHED** (`ESTAB`) and the server application can `accept()` the new connected socket.
4. Data flows in both directions while ESTABLISHED, governed by sequence numbers, windows and retransmissions (sections 4.6-4.8).
5. The side whose application closes first sends a FIN and moves through **FIN-WAIT-1** and **FIN-WAIT-2** while it waits for the peer's acknowledgement and FIN, then spends 60 seconds in **TIME-WAIT**.
6. The other side receives that FIN and sits in **CLOSE-WAIT** until its application calls `close()`, then sends its own FIN and waits in **LAST-ACK** for the final acknowledgement.
7. A RST from either side, at any point, ends the connection immediately without these steps.

*Alt text: A state diagram of one TCP connection. A client goes from CLOSED to SYN-SENT to ESTABLISHED; a server goes from LISTEN to SYN-RECEIVED to ESTABLISHED. The side that closes first passes through FIN-WAIT-1, FIN-WAIT-2 and TIME-WAIT; the other side passes through CLOSE-WAIT and LAST-ACK; a reset jumps straight to CLOSED.*

**Reading the states as symptoms:**

| Many sockets in | On which side | Usually means |
|---|---|---|
| SYN-SENT | Client | SYNs get no answer: firewall drop, routing problem, server down |
| SYN-RECV | Server | Handshakes do not complete: return path broken, or a SYN flood |
| ESTAB with a growing Recv-Q | Either | The local application is not reading fast enough |
| ESTAB with a growing Send-Q | Either | The peer or the network is not accepting data: loss, zero window |
| TIME-WAIT | The side that closed first | Normal; a problem only when it exhausts ephemeral ports |
| CLOSE-WAIT | The passive closer | The local application never closes sockets: a bug |
| FIN-WAIT-2 | The active closer | The peer application has not closed its side yet |

**Where the kernel keeps data.** Each connected socket has a **send buffer** (data the application wrote that is not yet acknowledged) and a **receive buffer** (data that arrived but the application has not read). In `ss -tan` output, `Send-Q` and `Recv-Q` on an ESTAB socket are the bytes currently in these buffers. Normally both hover near zero. That simple pair of columns, read during an incident, tells you whether the bottleneck is the local application (Recv-Q grows), or the network and the peer (Send-Q grows).

## 6. Real-world engineering examples

These are illustrative scenarios built from common failure patterns; they are not reports about specific companies.

**The Saturday-morning tills.** Back to the introduction. The network engineer captures on the shop router's inside interface while a till places an order and sees: SYN, then the same SYN 1 second later, then 2 seconds after that, then 4 seconds after that, and only then a SYN-ACK. Three lost SYNs cost 1 + 2 + 4 = 7 seconds before the request even starts. Ping is fine because the continuous ping reuses one existing connection-tracking entry, while each new order needs a new one. The router's log shows `nf_conntrack: table full, dropping packet`: a music-streaming box in the shop opens thousands of short UDP flows, filling the router's connection tracking table (C04-L09). Fixes: correct the streaming box's behaviour, shorten UDP conntrack timeouts and raise the table size. The evidence that cracked it was the **1 s, 2 s, 4 s spacing**, which is TCP's SYN retransmission back-off and points directly at "new connections are being dropped".

**Ephemeral port exhaustion.** A nightly job calls the Brewbase inventory-api 600 times a second, opening a new TCP connection for each call and closing it from the client side. Each closed connection stays in TIME-WAIT for 60 seconds, so after a minute about 600 × 60 = 36,000 sockets would be needed to the same destination address and port, but there are only 28,232 ephemeral ports. New connections fail with `Cannot assign requested address` (`EADDRNOTAVAIL`). Shortening TIME-WAIT is the wrong fix. The right fix is HTTP keep-alive or a connection pool, so that a few dozen long-lived connections carry all the requests (and skip slow start each time, as a bonus).

**The CLOSE-WAIT leak.** After a deployment, the Brewbase worker's memory and open-file count rise steadily, and after six hours it logs `Too many open files`. `ss -tan state close-wait` shows 1,020 sockets, all to the inventory-api, all in CLOSE-WAIT. The inventory-api correctly closes idle connections after 30 seconds, but a new error-handling branch in the worker returns without closing its HTTP response object, so the socket is never closed. The network is innocent; the fix is a one-line code change and an alert on the CLOSE-WAIT count.

**A zero window from a full disk.** A log shipper forwards logs over TCP to a collector. Shipping stalls. A capture on the collector side shows the collector advertising `win 0`, with `TCP ZeroWindowProbe` segments from the shipper every few seconds. The collector's disk is full, so its process stopped reading from its sockets. The capture took two minutes and saved the network team an afternoon.

## 7. Technical demonstration

The demonstration has two parts: decoding a TCP header with Python (runs on any OS), and watching a connection between two netlab namespaces on `ubu1`.

### 7.1 Decode a TCP header by hand (any OS with Python 3)

Save this as `decode_tcp.py`. The hex string is the 40-byte TCP header of a SYN, as it would appear in a capture's byte pane:

```python
import struct

# A TCP SYN header as it appears on the wire (20 fixed bytes + 20 bytes of options), in hex.
hexdump = ("a9f8 1b58 a7bb 4f81 0000 0000 a002 faf0 3c1d 0000"
           " 0204 05b4 0402 080a 0000 071c 0000 0000 0103 0307")
raw = bytes.fromhex(hexdump.replace(" ", ""))
src, dst, seq, ack, off_flags, win, csum, urg = struct.unpack("!HHIIHHHH", raw[:20])
offset = (off_flags >> 12) * 4          # top 4 bits: header length in 32-bit words
names = ["FIN", "SYN", "RST", "PSH", "ACK", "URG", "ECE", "CWR"]
flags = [n for i, n in enumerate(names) if off_flags & (1 << i)]
print(f"source port      {src}")
print(f"destination port {dst}")
print(f"sequence number  {seq}")
print(f"ack number       {ack}")
print(f"header length    {offset} bytes")
print(f"flags            {' '.join(flags)}")
print(f"window           {win}")
print(f"options          {raw[20:offset].hex(' ')}")
```

```bash
# Ubuntu 24.04 (python3) or Windows (py); output is the same
python3 decode_tcp.py
```

```text
source port      43512
destination port 7000
sequence number  2814070657
ack number       0
header length    40 bytes
flags            SYN
window           64240
options          02 04 05 b4 04 02 08 0a 00 00 07 1c 00 00 00 00 01 03 03 07
```

(This output was produced by running the script with Python 3.13.) What to notice: `!` in the `struct` format means network byte order (big-endian); `0xa002` holds the data offset (`a` = 10 words = 40 bytes) and the flags (`002` = the SYN bit). In the options, `02 04 05 b4` is MSS with value 0x05b4 = 1,460; `04 02` is SACK permitted; `08 0a ...` is the 10-byte timestamps option; `01` is a padding no-op; `03 03 07` is window scale 7.

### 7.2 Watch a connection between two namespaces (ubu1)

These commands use the built-in netlab `pair` topology from C04-L02 (`h1` 10.0.12.1 and `h2` 10.0.12.2). They are written for Ubuntu Server 24.04 and were **not executed** while writing this lesson; expected output is shown as it should appear, with your port numbers, sequence numbers and PIDs differing.

```bash
# ubu1, any terminal: install the tools (once) and build the topology
sudo apt-get install -y netcat-openbsd tcpdump iperf3
sudo netlab up pair
```

**Terminal 1: a server.** `nc -l 7000` listens on TCP port 7000 inside `h2` and prints whatever it receives.

```bash
sudo ip netns exec h2 nc -l 7000
```

**Terminal 2: who owns the port, then a capture.**

```bash
sudo ip netns exec h2 ss -tlnp
```

```text
State  Recv-Q Send-Q Local Address:Port Peer Address:Port Process
LISTEN 0      1            0.0.0.0:7000      0.0.0.0:*     users:(("nc",pid=2417,fd=3))
```

The listener belongs to process `nc` with PID 2417 (yours will differ). Now start a capture in `h1` and leave it running. `-i eth0` chooses the interface, `-nn` keeps addresses and ports numeric, `-S` prints absolute sequence numbers:

```bash
sudo ip netns exec h1 tcpdump -i eth0 -nn -S 'tcp port 7000 or tcp port 7001'
```

**Terminal 3: a client.** `-N` makes nc send FIN when its input ends:

```bash
printf 'ORDER 42 flat white\n' | sudo ip netns exec h1 nc -N 10.0.12.2 7000
```

Terminal 1 prints `ORDER 42 flat white` and nc exits. Terminal 2 shows the handshake, a 20-byte data segment and the teardown (timestamps and options trimmed here):

```text
IP 10.0.12.1.43512 > 10.0.12.2.7000: Flags [S], seq 2814070657, win 64240, length 0
IP 10.0.12.2.7000 > 10.0.12.1.43512: Flags [S.], seq 1090322006, ack 2814070658, win 65160, length 0
IP 10.0.12.1.43512 > 10.0.12.2.7000: Flags [.], ack 1090322007, win 502, length 0
IP 10.0.12.1.43512 > 10.0.12.2.7000: Flags [P.], seq 2814070658:2814070678, ack 1090322007, win 502, length 20
IP 10.0.12.2.7000 > 10.0.12.1.43512: Flags [.], ack 2814070678, win 509, length 0
IP 10.0.12.1.43512 > 10.0.12.2.7000: Flags [F.], seq 2814070678, ack 1090322007, win 502, length 0
IP 10.0.12.2.7000 > 10.0.12.1.43512: Flags [F.], seq 1090322007, ack 2814070679, win 509, length 0
IP 10.0.12.1.43512 > 10.0.12.2.7000: Flags [.], ack 1090322008, win 502, length 0
```

The client closed first, so within 60 seconds it still holds the connection in TIME-WAIT:

```bash
sudo ip netns exec h1 ss -tan state time-wait
```

```text
Recv-Q Send-Q Local Address:Port  Peer Address:Port Process
0      0          10.0.12.1:43512    10.0.12.2:7000
```

**A closed port.** Port 7001 has no listener:

```bash
sudo ip netns exec h1 nc -vz 10.0.12.2 7001
```

```text
nc: connect to 10.0.12.2 port 7001 (tcp) failed: Connection refused
```

Terminal 2 shows the SYN and the reset that answered it. The RST,ACK acknowledges the SYN (ISN + 1) so that the client accepts it as genuine:

```text
IP 10.0.12.1.51870 > 10.0.12.2.7001: Flags [S], seq 3011255810, win 64240, length 0
IP 10.0.12.2.7001 > 10.0.12.1.51870: Flags [R.], seq 0, ack 3011255811, win 0, length 0
```

**Latency and throughput.** Add 40 ms of delay to `h1`'s outgoing packets with `tc netem` (network emulator) and measure:

```bash
sudo ip netns exec h1 tc qdisc add dev eth0 root netem delay 40ms
sudo ip netns exec h1 ping -c 3 10.0.12.2
sudo ip netns exec h2 iperf3 -s -1 -D        # -1: serve one test then exit; -D: run in the background
sudo ip netns exec h1 iperf3 -c 10.0.12.2 -t 5
sudo ip netns exec h1 tc qdisc del dev eth0 root
```

Ping reports an RTT of about 40 ms (`rtt min/avg/max/mdev = 40.1/40.2/40.3/0.1 ms` or similar). iperf3's final lines report the transfer and bit rate; between two namespaces on one VM the rate is limited by the CPU and is typically several Gbit/s, lower with the delay added because each connection needs time to grow its window. Your numbers will differ; what matters is how they change when you change delay or loss, which the lab explores.

**Common errors.** `Cannot open network namespace "h2": No such file or directory` means the topology is not up (`sudo netlab up pair`). `nc: Address already in use` means an earlier listener is still running (`sudo ip netns exec h2 ss -tlnp` shows it). `RTNETLINK answers: File exists` from `tc qdisc add` means a netem qdisc is already attached: use `tc qdisc change` or delete it first. Finish with `sudo netlab down pair`.

## 8. Hands-on lab

The full lab is in [`../labs/LAB11_Watch_TCP_Open_Carry_And_Close_A_Connection/README.md`](../labs/LAB11_Watch_TCP_Open_Carry_And_Close_A_Connection/README.md). Summary:

- **Objective:** capture a TCP connection between two namespaces from SYN to final ACK, see a reset from a closed port, add packet loss with `tc netem` and find the retransmissions, then answer questions that are checked against your own capture files.
- **Environment and cost:** the `ubu1` VM with netlab (C04-L02); free; about 60 minutes. The lab ships its own topology `tcp-pair` (`h1` 10.11.0.10, `h2` 10.11.0.20).
- **You will:** identify the process that owns a listening socket; record the client's ephemeral port, both ISNs and the third handshake ACK; find who sent the first FIN; read the flags of a reset; count retransmissions with tshark; measure throughput with iperf3 with and without loss.
- **Validation:** `bash check.sh` reads your `answers.txt` and compares every answer with what tshark finds in your capture files, printing PASS or FAIL per answer.

**Browser practice:** the SIM-NET exercises on this lesson's page let you step through a handshake, a lost segment with its retransmission, and a teardown, and compare the same exchange over UDP. They need no installation.

## 9. Common mistakes and troubleshooting

| Symptom | Likely cause | How to confirm and fix |
|---|---|---|
| "Connection refused" immediately | Nothing listens on that address and port, or a REJECT rule with TCP reset | On the server: `sudo ss -tlnp` shows whether the port is listening and on which address. A service bound to `127.0.0.1` refuses connections arriving on other addresses |
| "Connection timed out" after about 2 minutes | SYNs dropped: firewall DROP, missing return route, host down | Capture on the client: SYN repeated at 1 s, 2 s, 4 s ... with no reply. Capture on the server: does the SYN arrive? If it arrives and a SYN-ACK leaves but never reaches the client, look at the return path (C04-L10's missing return route) |
| `Connection reset by peer` in the middle of a transfer | Peer application aborted, peer restarted, or a middlebox (NAT, firewall, load balancer) timed out an idle connection | Capture at both ends. A RST seen at the client but not sent by the server was injected in between. Idle-timeout resets come right after a long quiet period |
| Thousands of CLOSE-WAIT sockets | The application does not close connections after the peer closed | `ss -tanp state close-wait` shows the process; fix the code path that leaks sockets |
| Thousands of TIME-WAIT sockets and `Cannot assign requested address` | A client opens and closes a new connection per request | Reuse connections (keep-alive, pooling). Do not shorten TIME-WAIT; the old `tcp_tw_recycle` option was removed from Linux in version 4.12 because it broke clients behind NAT |
| Throughput far below the link speed although ping is fast | Packet loss (retransmissions), a small or unscaled window, or a long RTT | `iperf3` shows `Retr`; in a capture, filter `tcp.analysis.retransmission` and `tcp.analysis.zero_window`; `ss -ti` on Linux shows `rtt`, `cwnd` and `retrans` for each live connection |
| Wireshark shows impossible window sizes such as 502 bytes | Capture started after the handshake, so the window scale is unknown | Start the capture before the connection opens |
| Segments in a capture are larger than the MTU (for example 65,160 bytes) | Segmentation offload: the NIC or veth splits large chunks after the capture point | Normal on the sending host. Turn offloads off with `ethtool -K <if> tso off gso off gro off` when you need on-the-wire sizes (the lab topology does this) |
| `nc -u` reports success to a port where nothing listens | UDP has no handshake, so "success" only means a datagram was sent | Capture and look for an ICMP port-unreachable reply, or test with the real application protocol |

## 10. Best practices

- **Capture before you argue.** Thirty seconds of `tcpdump -w` at the right place settles "network or application" faster than any meeting. Capture at both ends when a reset or a loss is involved, and start before the connection opens.
- **Read the timing, not only the flags.** 1 s, 2 s, 4 s gaps mean retransmission back-off; a reply in microseconds means a local kernel answered; a reset after exactly 60, 300 or 3,600 seconds of silence usually means a middlebox idle timeout.
- **Reuse connections.** Keep-alive and connection pools avoid handshakes, slow start and ephemeral port exhaustion. Set idle timeouts on clients a little shorter than on the servers and load balancers they talk to, so the client closes first and never writes to a connection that was silently dropped.
- **Monitor socket states.** Export counts of ESTAB, TIME-WAIT and CLOSE-WAIT per service (C25 covers how). A CLOSE-WAIT count that only goes up is an early warning of a leak.
- **Prefer REJECT inside your own networks and DROP at the internet edge** (C04-L10): internal clients then fail fast with a clear error instead of hanging for two minutes.
- **Leave kernel TCP defaults alone unless a measurement says otherwise.** Linux auto-tunes buffers and windows well; change a sysctl only with a before-and-after iperf3 or capture to prove it helped.
- **Choose the transport on purpose.** Use TCP (or HTTP over QUIC) when every byte matters; UDP only when late data is worthless or the application adds its own reliability.

## 11. Knowledge check

1. **(Multiple choice)** Which set of values lets a server's kernel tell apart two simultaneous connections from the same laptop to its port 443?
   a) Source IP and destination IP b) Protocol, source IP, source port, destination IP, destination port c) Destination port only d) The client's MAC address
2. **(Calculation)** A client's SYN carries ISN 1,000. After the handshake it sends 300 bytes of data and then a FIN. Which acknowledgement number does the server send for the data, and which for the FIN?
3. **(Practical)** On an Ubuntu server, which command shows whether anything listens on TCP port 5432 and which process owns it? What would you run on Windows?
4. **(Scenario)** Two developers test the same API from different networks. One gets "connection refused" in 5 ms; the other gets "connection timed out" after about two minutes. Explain what each saw on the wire and what each tells you about the cause.
5. **(Capture reading)** In a capture taken at the receiver, you see `ack 2897` sent four times in a row (three of them carrying SACK blocks), followed by a segment from the sender with `seq 2897:4345`. Name what you are looking at and explain why it happened.
6. **(Capture reading)** A server keeps advertising `win 0` to a client, and the client sends a small segment every few seconds. What is happening, and which team should investigate?
7. **(Conceptual)** A server shows 3,000 sockets in CLOSE-WAIT and 12 in TIME-WAIT. Which of the two numbers is worrying, what does it mean, and can a kernel setting fix it?
8. **(Calculation)** A connection negotiated window scale 9, and a segment shows `win 300`. How many bytes may be in flight? Separately, what window (in bytes) is needed to fill a 1 Gbit/s path with a 20 ms RTT?
9. **(Scenario)** Choose TCP, UDP or QUIC for each and justify in one line: (a) a drive-through voice intercom; (b) nightly database replication to another data centre; (c) a phone app loading the Brewbase menu over mobile data; (d) a DNS query.
10. **(Multiple choice)** QUIC is carried directly inside:
    a) TCP b) UDP c) IP, as its own protocol number d) TLS over TCP
11. **(Calculation)** A Linux client opens a new connection for every request to one server address and port and closes each one first. Using the default ephemeral range and a 60-second TIME-WAIT, roughly how many new connections per second can it sustain before running out of ports?

Answers with explanations: [`../exercises/L11_answers.md`](../exercises/L11_answers.md)

## 12. Practical assignment

**Diagnose a slow order from a capture.** A till in Shop 4 sometimes takes several seconds to submit an order and occasionally fails with "connection reset". The network team captured at the orders-api host (`10.11.0.20`, port 3000) while the till (`10.11.0.10`) uploaded a large batch of orders. tcpdump printed relative sequence numbers; timestamps are seconds since the first frame; options are trimmed:

```text
 1 0.000 10.11.0.10.50114 > 10.11.0.20.3000: Flags [S], seq 0, win 64240, options [mss 1460,sackOK,nop,wscale 7], length 0
 2 0.000 10.11.0.20.3000 > 10.11.0.10.50114: Flags [S.], seq 0, ack 1, win 65160, options [mss 1460,sackOK,nop,wscale 7], length 0
 3 0.001 10.11.0.10.50114 > 10.11.0.20.3000: Flags [.], ack 1, win 502, length 0
 4 0.002 10.11.0.10.50114 > 10.11.0.20.3000: Flags [.], seq 1:1449, ack 1, win 502, length 1448
 5 0.002 10.11.0.10.50114 > 10.11.0.20.3000: Flags [.], seq 1449:2897, ack 1, win 502, length 1448
 6 0.002 10.11.0.10.50114 > 10.11.0.20.3000: Flags [.], seq 4345:5793, ack 1, win 502, length 1448
 7 0.003 10.11.0.20.3000 > 10.11.0.10.50114: Flags [.], ack 2897, win 509, length 0
 8 0.003 10.11.0.20.3000 > 10.11.0.10.50114: Flags [.], ack 2897, win 509, options [sack 1 {4345:5793}], length 0
 9 0.003 10.11.0.10.50114 > 10.11.0.20.3000: Flags [.], seq 5793:7241, ack 1, win 502, length 1448
10 0.004 10.11.0.20.3000 > 10.11.0.10.50114: Flags [.], ack 2897, win 509, options [sack 1 {4345:7241}], length 0
11 0.004 10.11.0.10.50114 > 10.11.0.20.3000: Flags [.], seq 7241:8689, ack 1, win 502, length 1448
12 0.004 10.11.0.20.3000 > 10.11.0.10.50114: Flags [.], ack 2897, win 509, options [sack 1 {4345:8689}], length 0
13 0.005 10.11.0.10.50114 > 10.11.0.20.3000: Flags [.], seq 2897:4345, ack 1, win 502, length 1448
14 0.005 10.11.0.20.3000 > 10.11.0.10.50114: Flags [.], ack 8689, win 509, length 0
15 0.210 10.11.0.10.50114 > 10.11.0.20.3000: Flags [P.], seq 8689:10137, ack 1, win 502, length 1448
16 0.211 10.11.0.20.3000 > 10.11.0.10.50114: Flags [.], ack 10137, win 0, length 0
17 0.420 10.11.0.10.50114 > 10.11.0.20.3000: Flags [.], seq 10136, ack 1, win 502, length 0
18 0.420 10.11.0.20.3000 > 10.11.0.10.50114: Flags [.], ack 10137, win 0, length 0
19 0.840 10.11.0.10.50114 > 10.11.0.20.3000: Flags [.], seq 10136, ack 1, win 502, length 0
20 0.840 10.11.0.20.3000 > 10.11.0.10.50114: Flags [.], ack 10137, win 0, length 0
21 5.300 10.11.0.20.3000 > 10.11.0.10.50114: Flags [R.], seq 1, ack 10137, win 0, length 0
```

**Requirements:**

1. Annotate every frame with one short phrase (for example "frame 2: SYN-ACK, server ISN, acknowledges client SYN").
2. Identify, by frame number: the handshake, the moment a segment went missing, the duplicate acknowledgements, the retransmission, the start of the zero-window condition, the window probes, and the reset. Say which side sent the reset.
3. Calculate the client's real window in bytes at frame 3, and how many bytes of order data the server had acknowledged by the end.
4. Write a four-to-six sentence diagnosis for the incident channel: what the network did, what the application did, which team owns the fix and what evidence they should gather next.
5. Brewbase is adding three features. Choose TCP, UDP or QUIC (HTTP/3) for each and justify: (a) live order updates pushed to barista tablets inside the shop; (b) fridge temperature readings sent every second from each shop to a monitoring service, where losing one reading is harmless; (c) the customer phone app downloading the menu and order status over mobile networks.

**Acceptance criteria:**

- Every frame is annotated, and the frame numbers in requirement 2 match the reference within the explanations given.
- The calculation in requirement 3 shows its working (window × 2^scale; last cumulative ACK minus the starting relative sequence number).
- The diagnosis separates the short, recovered packet loss from the main problem, names the side that stopped reading and the side that sent the reset, and contains no claim the capture does not support.
- Each transport choice in requirement 5 names the property (ordering, reliability, latency tolerance, connection migration) that decided it.

Hints (open only after a real attempt): [`../exercises/L11_hints.md`](../exercises/L11_hints.md) · Reference solution (open last): [`../exercises/L11_solution.md`](../exercises/L11_solution.md)

## 13. Lesson summary

- The transport layer delivers data to the right **process** using **ports**; the kernel matches packets to sockets with the **5-tuple**. `ss -tlnp` (Linux) and `Get-NetTCPConnection` (Windows) show which process owns a port.
- **UDP** adds only ports, a length and a checksum: no connection, no reliability, no ordering. It suits DNS, real-time media and protocols such as QUIC that add their own reliability.
- **TCP** opens with a three-way handshake (SYN, SYN-ACK, ACK) that exchanges initial sequence numbers and options (MSS, window scale, SACK, timestamps).
- TCP numbers **bytes**; acknowledgements are cumulative and name the next byte expected. Duplicate ACKs and SACK reveal a missing segment; the sender retransmits on a timeout or fast-retransmits after three duplicate ACKs.
- The **receive window** is flow control (protects the receiver; zero window = the application is not reading). The **congestion window** protects the network: slow start, then cautious growth, cut on loss.
- Connections close with **FIN** in each direction or abort with **RST**. The active closer waits 60 s in **TIME-WAIT** (Linux); piles of **CLOSE-WAIT** mean an application is not closing sockets.
- Refused = RST came back; timed out = SYNs were silently dropped (about 127 s on Linux defaults).
- **QUIC** runs over UDP with TLS 1.3, independent streams and connection migration; it carries HTTP/3.
- `ping` measures latency, `iperf3` measures throughput, `nc` makes quick listeners and clients, `tc netem` adds delay and loss for experiments.

## 14. Further learning

Optional. Our lesson is complete without these.

- [Computer Networks: A Systems Approach](https://book.systemsapproach.org/) (Larry Peterson & Bruce Davie): the end-to-end protocols chapter explains TCP's sliding window and congestion control in depth, free online.
- [High Performance Browser Networking](https://hpbn.co/) (Ilya Grigorik, O'Reilly; free online): the TCP and UDP chapters connect transport behaviour to real application latency.
- [Wireshark User's Guide](https://www.wireshark.org/docs/wsug_html_chunked/) (Wireshark Foundation): reference for the TCP analysis flags used in this lesson's lab.
