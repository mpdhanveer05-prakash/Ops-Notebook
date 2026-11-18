# C04-LAB11 — Watch TCP open, carry and close a connection

## Overview

You will capture live TCP traffic with **tcpdump** and read the packets that make up the three-way handshake, a data transfer, and the connection close. You will record the sequence numbers, acknowledgement numbers, and TCP flags in `~/c04-lab11/answers.txt`, then run `check.sh` to verify your observations against what `tshark` reads from your capture files.

**Lesson:** C04-L11 (TCP: opening, carrying and closing connections)

**Estimated time:** 60 minutes

**Cost:** Free

---

## Prerequisites

- Ubuntu Server 24.04 LTS VM **ubu1** with `netlab` installed (C04-L02).
- C04-L11 completed: you should know what the SYN, SYN-ACK, ACK, PSH, FIN and RST flags mean and how sequence and acknowledgement numbers advance.
- About 500 MB free disk space.

---

## Topology

`setup.sh` builds a two-namespace topology:

```
h1 (10.23.1.11/24)  <--veth pair-->  h2 (10.23.1.12/24)
```

Both namespaces share a virtual Ethernet pair with no router between them. h2 runs a small Python TCP server on port 7000.

---

## Setup

Run once (safe to repeat):

```bash
bash setup.sh
```

The script installs `tcpdump`, `tshark`, `iperf3` and `netcat-openbsd` if they are missing, then builds the topology and creates `~/c04-lab11/` with an `answers.txt` template.

---

## Lab steps

### Part A — Capture and read the three-way handshake

**1. Start tcpdump on h1's interface, writing to a file:**

```bash
sudo ip netns exec h1 tcpdump -ni eth0 -w ~/c04-lab11/handshake.pcap &
DUMP_PID=$!
```

**2. Connect from h1 to h2's server, send a small message, then close:**

```bash
echo "hello TCP" | sudo ip netns exec h1 nc -w 2 10.23.1.12 7000
```

**3. Stop the capture:**

```bash
sleep 1 && sudo kill $DUMP_PID 2>/dev/null; wait $DUMP_PID 2>/dev/null; true
```

**4. Inspect the capture:**

```bash
tshark -r ~/c04-lab11/handshake.pcap -Y "tcp" \
  -T fields -e frame.number -e ip.src -e tcp.srcport \
  -e tcp.flags.str -e tcp.seq_raw -e tcp.ack_raw -e tcp.len
```

You should see:
- **Frame 1:** SYN from h1 (flag `S`, `ack_raw = 0`)
- **Frame 2:** SYN-ACK from h2 (flags `SA`, `ack_raw = client ISN + 1`)
- **Frame 3:** ACK from h1 (flag `A`, `ack_raw = server ISN + 1`) — handshake complete
- **Frame 4:** PSH+ACK from h1 — data ("hello TCP\n")
- **Frames 5–8:** FIN+ACK exchange closing the connection

**5. Check what is listening on h2 before the connection (also needed for answers.txt):**

```bash
sudo ip netns exec h2 ss -tlnp > ~/c04-lab11/listener.txt
cat ~/c04-lab11/listener.txt
```

**6. Fill in `~/c04-lab11/answers.txt`:**

```bash
nano ~/c04-lab11/answers.txt
```

Fields to fill:

| Key | What to write |
|---|---|
| `listener_process` | The process name owning port 7000 (from listener.txt, inside `users:((` section) |
| `client_port` | The source port h1 used in the SYN |
| `client_isn` | The raw sequence number (`tcp.seq_raw`) in the SYN |
| `server_isn` | The raw sequence number in the SYN-ACK |
| `handshake_ack` | The `tcp.ack_raw` in the third packet (the ACK that completes the handshake) |
| `payload_bytes` | The `tcp.len` of h1's first data frame (PSH+ACK) |
| `first_fin` | `client` or `server` — which side sent the first FIN |

---

### Part B — Capture a refused connection (RST)

**1. Connect to a port nothing is listening on (7001):**

```bash
sudo ip netns exec h1 tcpdump -ni eth0 -w ~/c04-lab11/refused.pcap &
DUMP_PID=$!
sudo ip netns exec h1 nc -zv -w 2 10.23.1.12 7001 || true
sleep 1 && sudo kill $DUMP_PID 2>/dev/null; wait $DUMP_PID 2>/dev/null; true
```

**2. See the RST:**

```bash
tshark -r ~/c04-lab11/refused.pcap -Y "tcp.flags.reset==1" \
  -T fields -e tcp.flags.str
```

**3. Record the flags of the reset reply in `answers.txt`:**

```
refused_flags = RST,ACK     # (or RST — write exactly what the capture shows)
```

---

### Part C — Observe TCP retransmissions under packet loss

**1. Inject 10 % random loss on h1's interface:**

```bash
sudo ip netns exec h1 tc qdisc add dev eth0 root netem loss 10%
```

**2. Start the server on h2 and run iperf3:**

```bash
sudo ip netns exec h1 tcpdump -ni eth0 -w ~/c04-lab11/loss.pcap &
DUMP_PID=$!
sudo ip netns exec h2 iperf3 -s -D -p 5201
sudo ip netns exec h1 iperf3 -c 10.23.1.12 -p 5201 -t 10 -J > ~/c04-lab11/iperf-loss.txt
sleep 1 && sudo kill $DUMP_PID 2>/dev/null; wait $DUMP_PID 2>/dev/null; true
```

**3. Remove the loss and run a clean baseline:**

```bash
sudo ip netns exec h1 tc qdisc del dev eth0 root
sudo ip netns exec h1 iperf3 -c 10.23.1.12 -p 5201 -t 10 -J > ~/c04-lab11/iperf-clean.txt
```

**4. Count retransmissions:**

```bash
tshark -r ~/c04-lab11/loss.pcap -Y "tcp.analysis.retransmission" | wc -l
```

Record the count in `answers.txt` under `retransmissions`.

---

### Part D — Observe TCP states

**While a connection is active, see it with ss:**

```bash
# In one shell: keep a connection open
sudo ip netns exec h1 nc 10.23.1.12 7000 &
NC_PID=$!
# In another (or immediately after):
sudo ip netns exec h1 ss -tnp | grep ':7000'
sudo ip netns exec h2 ss -tnp | grep ':7000'
kill $NC_PID 2>/dev/null
```

You should see `ESTABLISHED` on both sides while `nc` is running, and `TIME_WAIT` briefly on the side that initiated the close.

---

## Validation

```bash
bash check.sh
```

The checker reads your capture files with `tshark` and compares them with your `answers.txt`. Each check prints `PASS` or `FAIL` with a short explanation. All checks must pass for full credit.

---

## Cleanup

```bash
bash solution.sh   # optional: runs all steps automatically
# Then to tear down the topology:
bash setup.sh      # re-running setup.sh always tears down first
# Or to verify cleanup:
bash check.sh --cleaned
```

---

## Key observations to make

- The SYN-ACK's `ack_raw` is exactly the client ISN + 1.
- The third packet's `ack_raw` is exactly the server ISN + 1.
- After each data segment, the acknowledgement number advances by the number of bytes received.
- A port with nothing listening returns RST immediately (not a timeout).
- Under loss, `tshark` flags duplicate ACKs and retransmissions; throughput drops noticeably.
