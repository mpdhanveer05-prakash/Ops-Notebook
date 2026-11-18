# C04-L01 Knowledge check: answers

1. **b) Layer 2, switch.** A switch reads only the Ethernet header's destination MAC address. A hub (layer 1) does not read addresses at all; a router (layer 3) reads IP addresses; a load balancer reads ports or HTTP.

2. **d) Datagram.** TCP's PDU is a segment; UDP's is a datagram. "Packet" is the internet-layer PDU and "frame" the link-layer PDU.

3. **Because the OSI numbers are the industry's shared vocabulary.** The internet's software is organised in the four TCP/IP layers, but product descriptions and troubleshooting conversations use OSI numbers ("layer-7 load balancer", "a layer-2 loop") because they are finer-grained and everyone knows them. Engineers use TCP/IP to explain how things work and OSI numbers to say precisely where something happens.

4. **1,054 bytes; about 5.1% headers.** 1,000 (data) + 20 (TCP) + 20 (IPv4) + 14 (Ethernet) = 1,054 bytes. Headers: 54 ÷ 1,054 ≈ 0.051. (The 4-byte frame check sequence would make 1,058 bytes on the wire, but captures usually do not include it.) Compare with the 85-byte request in the lab, where headers were 39%.

5. **Source MAC and TTL change; destination IP and destination port do not.** Every router builds a new frame for the next link, with its own MAC as source (and the next device's MAC as destination). Every router decreases the TTL by one (and recalculates the IP checksum). IP addresses and ports are end-to-end fields that routers do not touch, unless a NAT device rewrites them (C04-L09).

6. **9 routers; 128 and 8 hops.** Linux starts at 64: 64 − 55 = 9. A TTL of 120 is below 128 and far above 64, so the sender most likely started at 128 (Windows): 128 − 120 = 8. The method is "nearest common start value (64, 128 or 255) above the received TTL, minus the received TTL"; it is an estimate, because a sender can be configured with any value.

7. **ARP for the gateway → DNS lookup → TCP handshake → TLS handshake → HTTP GET.** ARP comes first because even the DNS query (to a resolver on another network, or to the router) must be put in a frame addressed to a MAC; if the resolver is on the LAN, ARP is for the resolver itself. DNS gives the server's IP; TCP opens a connection to that IP; TLS runs over the connection; HTTP runs inside TLS. (If the gateway's MAC is already cached, the ARP step is skipped.)

8. **Frames 3, 4 and 5; about 23 ms.** Frame 3 is `[SYN]` at 0.005032 s, frame 4 `[SYN, ACK]` at 0.028114 s, frame 5 `[ACK]` at 0.028201 s. 0.028201 − 0.005032 = 0.023169 s ≈ 23 ms, almost all of it one round trip to the server.

9. **A firewall rule is only one layer of one device.** "Allows port 443" means the firewall will pass TCP segments to that port (layers 3-4). The requests could still fail: DNS could resolve the wrong address, a router could lack a route back, a different firewall or security group on the path could drop them, the TLS handshake could fail on a certificate, the load balancer could have no healthy targets, or the HTTP request could be rejected. Evidence is needed at each layer, for example a capture on the server or the API's access log.

10. **c) IEEE.** The IEEE 802 committee publishes 802.3 (Ethernet) and 802.11 (Wi-Fi). The IETF publishes RFCs for internet protocols; IANA maintains number registries; ISO published the OSI model.

11. **Frame 8 → Ethernet II → Internet Protocol Version 4 → Transmission Control Protocol → Hypertext Transfer Protocol.** "Frame 8" is capture metadata (time, length), not a header. Ethernet II is the link-layer header of a **frame**; IPv4 is the header of a **packet**; TCP is the header of a **segment**; HTTP is the application **message** (here `HTTP/1.1 200 OK` with 96 bytes of JSON). The order is outermost first, which is the encapsulation order.
