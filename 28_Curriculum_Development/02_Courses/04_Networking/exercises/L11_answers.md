# C04-L11 Knowledge check: answers

1. **b) The 5-tuple: protocol, source IP, source port, destination IP, destination port.** Both connections share the protocol, both IP addresses and the destination port 443; only the client's ephemeral source port differs, and that is enough. MAC addresses (d) are not even visible to the server once a router is in the path.

2. **ACK 1,301 for the data, ACK 1,302 for the FIN.** The SYN uses sequence number 1,000, so the first data byte is 1,001 and the 300 bytes are 1,001-1,300. The server acknowledges the next byte it expects, 1,301. The FIN then uses sequence number 1,301 (a FIN, like a SYN, counts as one), so its acknowledgement is 1,302.

3. **Linux: `sudo ss -tlnp 'sport = :5432'`** (or `sudo ss -tlnp | grep 5432`). `-t` TCP, `-l` listening, `-n` numeric, `-p` process; `sudo` is needed to see processes owned by other users such as `postgres`. A line in state LISTEN with `users:(("postgres",pid=...))` answers both questions; no line means nothing listens. **Windows:** `Get-NetTCPConnection -LocalPort 5432 -State Listen` and then `Get-Process -Id <OwningProcess>`, or `netstat -ano | findstr :5432`.

4. **Refused in 5 ms:** the SYN reached a host whose kernel answered with RST,ACK because nothing listens on that address and port (or a firewall rule rejects with a TCP reset). The host and path work; look at the service (is it running, bound to the right address?). **Timed out after about two minutes:** the client sent SYNs at increasing intervals (1, 2, 4 ... 64 s on Linux defaults, about 127 s in total) and nothing came back. Something silently dropped the SYN or the SYN-ACK: a firewall DROP rule, a missing route or return route, or a host that is down. Capture on both sides to find where the packets stop.

5. **Duplicate acknowledgements followed by a fast retransmission.** The receiver is missing bytes 2,897-4,344, so its cumulative acknowledgement cannot move past 2,897 even though later segments arrive; the SACK blocks list the later data it holds. After three duplicate ACKs the sender concluded that the segment starting at 2,897 was lost and resent it immediately, without waiting for the retransmission timer.

6. **A zero-window condition.** The server's receive buffer is full because the server *application* is not reading from its socket; the client's small segments are window probes asking whether space has opened. The network is working. The team that owns the server application should investigate why it stopped reading (blocked thread, full disk, overload, deadlock).

7. **The 3,000 CLOSE-WAIT sockets are worrying.** CLOSE-WAIT means the peer has closed and the kernel is waiting for the *local application* to call `close()`. Thousands that do not go away mean the application leaks connections, and it will eventually run out of file descriptors. No kernel setting can fix it, because only the application can close its sockets; the fix is in the code. Twelve TIME-WAIT sockets are normal.

8. **153,600 bytes; 2,500,000 bytes.** Scale 9 means multiply by 2⁹ = 512: 300 × 512 = 153,600 bytes. The bandwidth-delay product is 1,000,000,000 bit/s ÷ 8 × 0.020 s = 2,500,000 bytes (2.5 MB), so the window must reach about 2.5 MB to keep the path full.

9. Example answers:
   - (a) **UDP** (usually RTP): late audio is useless, so retransmission would only add delay; the codec hides small losses.
   - (b) **TCP**: every byte must arrive, in order; a little extra delay is harmless.
   - (c) **QUIC (HTTP/3)** where the server supports it, otherwise TCP: faster connection set-up, no head-of-line blocking between requests, and the connection survives a switch from Wi-Fi to mobile data.
   - (d) **UDP** (falling back to TCP for large answers or zone transfers): one small question and answer; a retry is cheaper than a handshake.

10. **b) UDP.** QUIC packets are UDP datagrams, normally to port 443. TLS 1.3 is built *into* QUIC rather than running underneath it.

11. **About 470 per second.** Ubuntu's default range 32768-60999 holds 28,232 ports. Each closed connection keeps its port in TIME-WAIT for 60 seconds, so the sustainable rate is about 28,232 ÷ 60 ≈ 470 new connections per second to the same destination address and port. Above that, `connect()` fails with `Cannot assign requested address`. The fix is connection reuse, not a shorter TIME-WAIT.
