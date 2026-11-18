# C04-LAB01 Dissect one web request in a packet capture

> Lesson: [C04-L01 Layers, packets and the journey of a request](../../lessons/L01_Layers_Packets_And_The_Journey_Of_A_Request.md) · Tier: `local` · Cost: free · About 45 minutes · Status: draft (not yet run end to end on a clean machine)

## Objective

Open a capture of one small web request (a DNS lookup, a TCP connection, one HTTP `GET` and its answer), label every header with its layer and PDU name, and answer ten questions about addresses, ports, TTLs and the HTTP status. You finish with an annotation table and an answer sheet that a script grades against the capture itself.

## Environment and cost

Your own computer (Windows 11, macOS or Linux) with Wireshark installed. Free. The capture file is provided, so you do not need a network, a VM or administrator rights to capture traffic. The automatic grading step needs Python 3 and Bash: on Ubuntu (including the `ubu1` VM you build in C04-L02) both are already installed; on Windows use Git Bash with Python, or simply compare your sheet with the answers in the lesson's exercise file.

## Prerequisites

- C04-L01 sections 4 and 5 (layers, encapsulation, PDU names, addresses at each layer).
- A copy of this course repository (download the ZIP from the repository page, or `git clone` it) so you have this lab's `files/` folder.

## Tools and versions

| Tool | Where | Notes |
|---|---|---|
| Wireshark 4.x | wireshark.org (Windows, macOS); `sudo apt-get install -y wireshark` on Ubuntu Desktop | Any 4.x release shows the panes described here. Opening a file needs no capture permissions |
| `files/brewbase-menu.pcap` | this lab | 12 frames, 1,256 bytes, classic pcap format |
| `files/read_capture.py` | this lab | A 100-line dissector written for this course; optional, for comparing with Wireshark |
| `files/make_capture.py` | this lab | The script that built the capture (read it in the stretch goal) |

## What you will look at

```text
 client 10.1.0.25                home router 10.1.0.1                         web server 203.0.113.80
 MAC 52:54:00:c4:01:25 ---LAN--- MAC 02:c4:01:00:00:01 ===(about 12 routers)=== shop.brewbase.test
        ^
        the capture was taken here, on the client's own network interface
```

The client asked its router (which is also its DNS resolver) for the address of `shop.brewbase.test`, then fetched `/menu` over plain HTTP on port 80. Plain HTTP is used on purpose so that every layer is readable; real shops use HTTPS (C04-L15).

## Steps

### Step 1: prepare the work folder

On Ubuntu or in Git Bash, from this lab's folder:

```bash
./setup.sh
```

```text
Lab ready in /home/you/c04-lab01: open brewbase-menu.pcap in Wireshark and fill in answers.txt
```

Without Bash, copy `files/brewbase-menu.pcap` and `files/answers-template.txt` (renamed to `answers.txt`) into a new folder yourself.

### Step 2: open the capture

Start Wireshark, choose **File → Open** and select `brewbase-menu.pcap`. You should see 12 rows in the packet list. Wireshark shows the times relative to the first frame: the last frame is at about 0.0759 s.

**Why:** the packet list is one row per *frame*, the unit actually captured on the wire.

### Step 3: read the packet list

Fill in this table in your notes from the **Protocol** and **Info** columns. Rows 1 and 6 are done for you.

| Frame | Protocol column | What is happening | Direction |
|---|---|---|---|
| 1 | DNS | Standard query A shop.brewbase.test | client → router |
| 2 | | | |
| 3-5 | | | |
| 6 | HTTP | GET /menu HTTP/1.1 | client → server |
| 7 | | | |
| 8 | | | |
| 9 | | | |
| 10-12 | | | |

**Expected:** 2 is the DNS answer; 3-5 are the TCP three-way handshake (`[SYN]`, `[SYN, ACK]`, `[ACK]`); 7 and 9 are acknowledgements with no data; 8 is the `HTTP/1.1 200 OK` response; 10-12 close the connection (`[FIN, ACK]` from each side and a final `[ACK]`).

### Step 4: annotate frame 6, layer by layer

Click frame 6. The **packet details** pane (middle) shows one expandable line per header, outermost first. Copy this table and complete the empty cells:

| Line in the details pane | Layer (TCP/IP model) | OSI layer number | PDU name at this layer | One address or identifier it carries |
|---|---|---|---|---|
| Frame 6: 139 bytes on wire | (capture metadata) | – | – | arrival time |
| Ethernet II | | | | |
| Internet Protocol Version 4 | | | | |
| Transmission Control Protocol | | | | |
| Hypertext Transfer Protocol | | | | |

Now click each line in turn and watch the **bytes** pane (bottom): Wireshark highlights the bytes that header occupies. Write down how many bytes each one uses. They must add up to 139.

**Expected:** Ethernet 14 bytes, IPv4 20, TCP 20, HTTP 85: 14 + 20 + 20 + 85 = 139.

### Step 5: answer the ten questions

Edit `answers.txt` (any text editor). Each answer goes after the `=` with no spaces.

1. `q1_client_mac`: the source MAC address of frame 6 (Ethernet II → Source).
2. `q2_destination_mac_of_request`: the destination MAC address of frame 6. Does it belong to the web server? (Think before you answer; the lesson explains.)
3. `q3_client_ip`: the source IP address of frame 6.
4. `q4_server_ip`: the destination IP address of frame 6.
5. `q5_client_port`: the TCP source port of frame 6.
6. `q6_server_port`: the TCP destination port of frame 6.
7. `q7_request_ttl`: the Time to Live in frame 6's IPv4 header.
8. `q8_hops_from_server`: look at the TTL in frame 8 (from the server). If the server started at 64, how many routers decreased it on the way?
9. `q9_http_status`: the status code in frame 8.
10. `q10_http_bytes_in_request_frame`: how many bytes the HTTP request itself occupies in frame 6 (Wireshark shows it as `[TCP Segment Len: ...]` or `TCP payload (... bytes)`).

### Step 6 (optional): compare with the course dissector

```bash
python3 read_capture.py brewbase-menu.pcap
```

```text
 1  0.000000s   78B | Eth 52:54:00:c4:01:25 -> 02:c4:01:00:00:01 | IPv4 10.1.0.25 -> 10.1.0.1 TTL 64 | UDP 41873 -> 53  len 36 | DNS query
 ...
 6  0.028390s  139B | Eth 52:54:00:c4:01:25 -> 02:c4:01:00:00:01 | IPv4 10.1.0.25 -> 203.0.113.80 TTL 64 | TCP 50312 -> 80 [PSH,ACK] len 85 | HTTP GET /menu HTTP/1.1
 ...
```

(The middle lines are cut here so you still have something to find.) This script and Wireshark read the same bytes in the same order; Wireshark simply knows thousands of protocols.

## Validation

Run the checker from the lab folder:

```bash
./check.sh
```

```text
PASS capture file is intact (all checksums valid)
PASS q1_client_mac (source MAC of the HTTP request frame)
...
PASS q10_http_bytes_in_request_frame (TCP payload length of the request frame)
```

It exits 0 only if all ten answers are right. The checker has no answer key inside it: it reads the facts from the capture with `read_capture.py`, so it also proves the file is intact. Your annotation table (step 4) is checked by you against the lesson's figure C04-D01 and the answers file.

## Troubleshooting

| Symptom | Cause | Fix |
|---|---|---|
| Wireshark shows `TCP` instead of `HTTP` for frame 6 | HTTP dissection on port 80 was turned off | Analyze → Enabled Protocols → tick HTTP; or right-click → Decode As → HTTP |
| Times look like dates (`2026-11-02 09:15:00.028390`) | Time display format is absolute | View → Time Display Format → Seconds Since First Captured Packet (named "Seconds Since Beginning of Capture" in older releases) |
| `FAIL q1_client_mac: '52-54-00-c4-01-25' is not right` | Windows-style dashes | Use colons: `52:54:00:c4:01:25` |
| `FAIL work folder ... is incomplete` | `setup.sh` was not run, or `LAB_WORKDIR` differs | Run `./setup.sh` in the same shell |
| `python3: command not found` (Git Bash) | Windows names it `python` or `py` | Run the checker on Ubuntu, or compare by hand with the answers file |
| Frames shorter than 60 bytes | Normal: the capture was taken on the sender, before the network card added padding | Nothing to fix; L03 explains Ethernet's minimum size |

## Cleanup

```bash
./cleanup.sh
```

This deletes `~/c04-lab01`. Keep a copy of your annotation table for your notes first.

## Stretch goals

- Apply the display filter `ip.ttl < 64` and explain why exactly the server's frames remain.
- In frame 6, find the byte `0x40` in the IPv4 header and say which field it is (hint: 0x40 = 64).
- Read `files/make_capture.py`. Find where the IPv4 header is packed and match each value with what Wireshark shows. Change the HTTP path to `/orders`, rebuild the capture, and see which lengths and checksums change.
