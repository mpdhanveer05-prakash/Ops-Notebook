# C04-L11 Practical assignment: reference solution

Open only after you have a complete answer of your own.

## 1. Frame annotations

| Frame | Annotation |
|---|---|
| 1 | Client SYN: opens the connection; client offers MSS 1460, SACK, window scale 7 |
| 2 | Server SYN-ACK: server's ISN, acknowledges the client's SYN (ack 1), window scale 7 |
| 3 | Client ACK: handshake complete; client window 502 × 128 |
| 4 | Data bytes 1-1,448 |
| 5 | Data bytes 1,449-2,896 |
| 6 | Data bytes 4,345-5,792: **gap**, bytes 2,897-4,344 never reached the server |
| 7 | Server ACK 2,897: everything up to the gap has arrived (a normal, cumulative ACK) |
| 8 | **Duplicate ACK 1** for 2,897, SACK says 4,345-5,792 is held |
| 9 | Data bytes 5,793-7,240 (sender keeps going; the window allows it) |
| 10 | **Duplicate ACK 2**, SACK now 4,345-7,240 |
| 11 | Data bytes 7,241-8,688 |
| 12 | **Duplicate ACK 3**, SACK 4,345-8,688 |
| 13 | **Fast retransmission** of the missing bytes 2,897-4,344 |
| 14 | Server ACK 8,689: the hole is filled; everything so far has arrived |
| 15 | Data bytes 8,689-10,136, PSH set |
| 16 | Server ACK 10,137 with **window 0**: buffer full, stop sending |
| 17 | **Window probe** from the client (an empty segment just below the window edge, about 0.21 s later) |
| 18 | Server: still window 0 |
| 19 | Second window probe, about 0.42 s after the first (the probe interval doubles) |
| 20 | Server: still window 0 |
| 21 | **Server sends RST,ACK** about 4.5 s later: connection aborted by the server |

(Wireshark may label frames 17 and 19 "TCP ZeroWindowProbe" or "TCP Keep-Alive", depending on how the probe is built; either way they are the client asking whether space has opened.)

## 2. Events by frame

- Handshake: frames 1-3.
- Missing segment: becomes visible at frame 6 (bytes 2,897-4,344 absent); it was lost somewhere between the till and the server.
- Duplicate ACKs: frames 8, 10 and 12 (frame 7 is the original ACK).
- Retransmission: frame 13 (a fast retransmission, triggered by the third duplicate ACK; recovery completed at frame 14, 3 ms after the gap appeared).
- Zero window: starts at frame 16, repeated in 18 and 20.
- Window probes: frames 17 and 19.
- Reset: frame 21, sent by the **server** (10.11.0.20:3000).

## 3. Calculations

- Client window at frame 3: 502 × 2⁷ = 502 × 128 = **64,256 bytes**.
- Data acknowledged by the end: the last cumulative ACK is 10,137 and data started at relative sequence 1, so 10,137 - 1 = **10,136 bytes** (seven segments of 1,448 bytes).

## 4. Diagnosis (example)

> The capture at the orders-api host shows one TCP segment from the till was lost in transit, but TCP recovered it with a fast retransmission within 3 ms (frames 6-14); this loss did not cause the delay. The real problem starts at frame 16: the orders-api advertised a zero receive window, meaning the application stopped reading the order data the kernel had already received. The till waited and probed (frames 17-20), and about five seconds later the orders-api host reset the connection (frame 21), which the till reports as "connection reset". The fix belongs to the orders-api team: they should check why request processing stalls under large uploads (thread pool, database calls, request-size limits or a timeout that aborts the request) using application logs and `ss -tanp` Recv-Q values for port 3000 during the next occurrence. The network team should keep an eye on the loss rate, but it is not the cause.

## 5. Transport choices (example)

- (a) Live order updates to barista tablets: **TCP** (for example a WebSocket or server-sent events over HTTP), because every update must arrive and in order; tablets stay on one in-shop network, so QUIC's migration adds little.
- (b) Fridge temperature every second: **UDP**, because a lost or late reading is harmless and the next reading replaces it; the sender must never block or build up a backlog.
- (c) Customer phone app: **QUIC (HTTP/3)** with TCP fallback, because phones switch between Wi-Fi and mobile data (connection IDs survive the switch), set-up is faster, and one lost packet does not stall unrelated requests.

## Marking notes

- Accept "frame 6" or "between frames 5 and 6" for the moment the loss became visible. Do not accept "frame 13 was lost": frame 13 is the retransmission.
- A diagnosis that blames the packet loss for the five-second delay misses the main finding; ask the learner to compare the time spent recovering the loss (3 ms) with the zero-window period (about 5 s).
- Reasons in requirement 5 matter more than labels: a learner who picks TCP for (c) with a sound argument about middleboxes blocking UDP and keeps HTTP/3 as an option is acceptable.
