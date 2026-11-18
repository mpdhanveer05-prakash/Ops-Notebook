# C04-L01 Practical assignment: reference solution

Open only after you have a complete answer of your own. Your wording and level of detail can differ; the marking notes say what must match.

## 1-2. The journey, step by step

| # | Step | Protocol | TCP/IP layer (OSI) | PDU | Addresses / ports | Handled by |
|---|---|---|---|---|---|---|
| 1 | Till app builds `POST /orders` with the order as JSON, for `https://api.brewbase.test` | HTTP (prepared, not yet sent) | Application (7) | Message | Hostname `api.brewbase.test`, port 443 implied by `https` | Till software |
| 2 | Till sees that its resolver 10.1.7.1 is on its own subnet and needs its MAC: broadcasts "who has 10.1.7.1?" (skipped if cached) | ARP | Link (2) | Frame | Dst MAC ff:ff:ff:ff:ff:ff, target IP 10.1.7.1 | Till OS kernel; shop switch floods it |
| 3 | Router replies with its MAC | ARP | Link (2) | Frame | Router MAC → till MAC | Shop router |
| 4 | Till asks for the A record of `api.brewbase.test` | DNS over UDP | Application (7) over transport (4) | Message in a UDP datagram | 10.1.7.21:ephemeral → 10.1.7.1:53 | Till resolver library → shop router's DNS forwarder |
| 5 | Resolver answers 203.0.113.10 | DNS | Application (7) | Message in a datagram | 10.1.7.1:53 → 10.1.7.21 | Shop router (which may ask upstream servers first) |
| 6 | Till decides 203.0.113.10 is not in 10.1.7.0/24, so frames go to the gateway's MAC (already known from step 3) | (routing decision) | Internet (3) | – | Gateway 10.1.7.1 | Till kernel routing table |
| 7 | TCP three-way handshake: SYN, SYN-ACK, ACK | TCP | Transport (4) | Segments in packets in frames | 10.1.7.21:ephemeral ↔ 203.0.113.10:443 | Till kernel; load balancer's kernel |
| 8 | Shop router translates the source to the shop's public address and forwards each packet; each internet router reads the destination IP, decreases TTL and builds a new frame | IPv4 (+ NAT) | Internet (3) | Packets | Source 10.1.7.21 becomes the shop's public IP; destination 203.0.113.10 unchanged | Shop router, ~8 internet routers |
| 9 | Firewall checks the packets against its rules (TCP to port 443 allowed) and remembers the connection | IPv4/TCP filtering | Internet/transport (3-4) | Packets/segments | Destination 203.0.113.10:443 | Firewall |
| 10 | TLS handshake: ClientHello, server certificate for `api.brewbase.test`, key exchange, Finished | TLS 1.3 | Application (OSI 6, or "between 4 and 7") | TLS records in segments | Same connection | Till TLS library; load balancer (which terminates TLS) |
| 11 | HTTP request `POST /orders` sent, encrypted inside TLS | HTTP | Application (7) | Message | `Host: api.brewbase.test`, path `/orders` | Till app → load balancer |
| 12 | Layer-7 load balancer reads the request and forwards it to one of three `orders-api` servers on a new connection | HTTP | Application (7) | Message | Load balancer → e.g. 10.x.x.x:3000 (private) | Load balancer |
| 13 | `orders-api` stores the order and returns `201 Created` | HTTP | Application (7) | Message | Reverse path | orders-api |
| 14 | Response returns through load balancer, firewall, internet routers and the shop router (which reverses the NAT) to the till | HTTP in TLS in TCP in IP in Ethernet | All | All | Destination rewritten back to 10.1.7.21 | All devices on the path |
| 15 | Till displays "Order placed"; the connection is reused or closed with FIN | TCP | Transport (4) | Segments | – | Till kernel |

## 3. What changes at the shop router

| Field | Changes? | Why |
|---|---|---|
| Source and destination MAC | Yes | The router ends the shop-LAN frame and builds a new frame for its ISP link, with its WAN MAC as source and the next hop's MAC as destination |
| TTL (and IP header checksum) | Yes | Every router decreases TTL by one; the checksum covers the TTL, so it must be recalculated |
| Source IP address | Yes (NAT) | The private 10.1.7.21 is not routable on the internet; the router replaces it with the shop's public address |
| Source TCP port | Often (NAT) | The router may change it so it can tell apart many tills' connections sharing one public address |
| Destination IP and port | No | The router needs them to forward the packet; it has no reason to change them |
| TLS records and HTTP request | No | They are encrypted and above the router's layers; the router does not read them |

## 4. Sequence diagram (example)

```mermaid
sequenceDiagram
    participant T as Till 10.1.7.21
    participant R as Shop router (NAT, DNS)
    participant I as Internet routers
    participant F as Firewall
    participant L as Load balancer 203.0.113.10
    participant A as orders-api
    T->>R: ARP who has 10.1.7.1?
    R-->>T: ARP reply (router MAC)
    T->>R: DNS A? api.brewbase.test
    R-->>T: 203.0.113.10
    T->>L: TCP SYN :443 (via R, I, F)
    L-->>T: SYN-ACK
    T->>L: ACK
    T->>L: TLS ClientHello
    L-->>T: ServerHello, certificate, Finished
    T->>L: HTTP POST /orders (encrypted)
    L->>A: POST /orders (new connection)
    A-->>L: 201 Created
    L-->>T: 201 Created (encrypted)
```

## 5. Display filters (on a capture taken at the till)

| Step | Filter |
|---|---|
| ARP for the gateway | `arp` |
| DNS lookup | `dns.qry.name == "api.brewbase.test"` |
| TCP handshake | `tcp.flags.syn == 1 && ip.addr == 203.0.113.10` |
| TLS handshake | `tls.handshake` |

(Note that `http` will show nothing in this capture: the HTTP request is inside TLS.)

## Marking notes

- Order must be valid: ARP/DNS before TCP, TCP before TLS, TLS before HTTP. Placing ARP after DNS is acceptable only if the learner says the resolver is off-LAN and the gateway MAC was cached.
- PDU names and layer numbers must be correct; TLS placed at OSI 6, or described as "between 4 and 7", are both accepted.
- The till's destination MAC must be the shop router's. Saying it is the load balancer's or the API's is a fundamental error: return for rework.
- Change/no-change section must mention MACs, TTL and NAT of the source address. Mentioning source-port translation is a bonus.
- Filters must be syntactically valid; any filter that isolates the step is accepted.
