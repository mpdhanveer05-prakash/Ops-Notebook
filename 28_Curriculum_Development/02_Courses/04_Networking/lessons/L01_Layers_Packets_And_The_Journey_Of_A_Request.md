---
id: C04-L01
course: C04
module: C04-M1
title: Layers, packets and the journey of a request
level: foundation
type: concept
estimated_minutes: 90
prerequisites: [C01-L10]
environment: local
cost: "Free"
tools: ["Wireshark 4.x on your own computer (Windows, macOS or Linux)", "The capture file brewbase-menu.pcap from this lesson's lab", "Python 3 (optional, for the course's small dissector script)"]
diagrams: [C04-D01, C04-D02]
labs: [C04-LAB01]
browser: {runtime: simulation, mode: practice, engine: SIM-NET}
deprecations: []
status: draft
last_reviewed: 2026-11-12
validated_on: null
---

# Layers, packets and the journey of a request

## 1. Lesson introduction

A barista at Brewbase Coffee Co. taps "Place order" on a till. Forty milliseconds later the order is on the kitchen screen. In between, the till's message was cut into pieces, wrapped in several envelopes, turned into electrical signals and radio waves, passed through a switch, a router, an internet provider, a firewall and a load balancer, unwrapped again and handed to the right program on the right server. Nobody saw any of it.

Most of the time nobody needs to. But one Tuesday the order screen stays empty, and four teams look at each other:

- The developer says: "The app is fine; it must be the network."
- The network engineer says: "Ping works, so the network is fine."
- The cloud engineer says: "The load balancer shows the target as healthy."
- The security engineer says: "The firewall allows port 443."

Every statement can be true while orders still fail. What is missing is a **shared map**: a way to say exactly *where* along that journey the message stopped, using words everyone understands. Networking has such a map. It is called a **layered model**, and engineers use it every day when they say "that's a layer 2 problem", "we need a layer 7 load balancer" or "the packet is fine but the segment was reset".

**The problem this lesson solves:** without the layered model, networking looks like hundreds of unrelated acronyms. With it, every protocol, address and device in this course has a place, and you can follow a single request from a keyboard to a server and back, header by header. By the end of the lesson you will open a real-format packet capture and read it like a document.

This lesson is the map for the whole course. Each later lesson zooms into one stop on the journey.

## 2. Prerequisites

You need C01-L10 (client-server architecture), where you met clients and servers, requests and responses, hostnames, IP addresses, ports and DNS, and watched a page load in the browser's Network tab. This lesson takes the same request and looks *underneath* it.

You also need:
- Comfort with binary and hexadecimal for small numbers (C01-L01). You will see bytes written as hex, such as `0x40`.
- A computer on which you can install Wireshark (free). No virtual machine is needed yet; you build the course VM in C04-L02.

**Self-check (answer in your head before reading on):**
1. When you visit a web page, which comes first: looking up the name, or connecting to the server?
2. Does your laptop need to know the web server's hardware (MAC) address to send it a request?
3. Is a router the same thing as a switch?

All three are answered precisely in section 4.

## 3. Learning objectives

After this lesson you will be able to:

1. **Describe** the role of each layer in the OSI and TCP/IP models and **name** one protocol and one device per layer.
2. **Explain** encapsulation and decapsulation using the correct PDU names: frame, packet, segment and datagram.
3. **Trace**, at a high level, the steps between typing a URL and seeing a page: DNS, TCP, TLS, HTTP and routing.
4. **Identify** layers and headers in a provided packet capture of one web request.

## 4. Conceptual explanation

### 4.1 What a network is

A **network** is a set of devices that can exchange data over shared connections according to agreed rules. Five words carry most of that sentence:

| Term | Meaning | Brewbase example |
|---|---|---|
| **Host** | A device that sends or receives data for its own use: a laptop, phone, server, till, printer | The till in shop 7; the `orders-api` server |
| **Link** | A connection that carries signals between two or more devices: a copper cable, a fibre, a Wi-Fi radio channel | The cable from the till to the shop's switch |
| **Node** | Any device attached to the network, including ones that only pass data on (switches, routers) | The shop's router |
| **Packet** | A small, self-contained chunk of data with addressing information on the front, sent across a network on its own | One piece of the order message |
| **Protocol** | A written agreement about message formats and the order of messages, so devices from different makers understand each other | HTTP, TCP, IP, Ethernet |

Every host is a node, but not every node is a host: a switch passes data along without being the destination.

**Why packets?** Early telephone networks reserved a dedicated circuit for the length of a call, even during silence. Data networks instead cut messages into packets and send each one separately. Many conversations share the same links, packets from different senders interleave, and if a link breaks, later packets can take another path. This is called **packet switching**, and the internet is built on it. The price is that packets can arrive late, out of order or not at all, so some protocol has to notice and fix that (TCP does, in C04-L11).

### 4.2 LAN, WAN and the internet

Networks are usually described by how far they reach and who runs them:

- A **LAN** (local area network) covers one building or site: the shop's tills, the office floor, your home Wi-Fi. One organisation owns it, links are fast (1 Gbit/s or more is normal) and devices can usually reach each other directly.
- A **WAN** (wide area network) connects sites that are far apart: Brewbase head office to its data centre and to 40 shops. The long-distance links are normally rented from a telecoms provider.
- **The internet** is a network *of* networks: tens of thousands of independently run networks that agree to carry each other's traffic.

An **ISP** (internet service provider) sells internet access: your home broadband company is one. Large networks on the internet (ISPs, cloud providers, universities, big companies) are each an **autonomous system (AS)**: a group of networks under one administration with one routing policy, identified by an AS number such as AS64500 (a number reserved for documentation). Autonomous systems tell each other which addresses they can reach using a protocol called **BGP** (Border Gateway Protocol). You will not configure BGP in this course; you only need to know that "the internet" is not one thing, and that a packet from a Brewbase shop to a cloud server may cross several autonomous systems, each run by a different company.

### 4.3 Why layers?

Sending an order across the world involves very different problems: turning bits into light pulses, finding the next device on a cable, choosing a route across continents, recovering lost pieces, and agreeing what "place an order" means. Solving all of them in one program would be impossible to build and to debug.

So networking splits the job into **layers**. Each layer:

1. solves one kind of problem,
2. *uses* the service of the layer below without caring how it works, and
3. *offers* a service to the layer above.

The result is that you can swap one layer without touching the others. Your browser speaks the same HTTP whether the bottom layer is Wi-Fi, a mobile network or fibre. A Wi-Fi card does not know or care whether it is carrying a web page or a video call.

There are two layered models in daily use.

### 4.4 The OSI seven-layer model

The **OSI model** (Open Systems Interconnection) was published by the International Organization for Standardization (ISO) in 1984. The protocols designed for it mostly disappeared, but its **seven-layer vocabulary** won: when engineers say "layer 2" or "layer 7", they mean OSI layer numbers. Read the table from the bottom up, because that is the order in which the layers were built on each other.

| # | Layer | Job (one sentence) | Example protocol or standard | Example device or software |
|---|---|---|---|---|
| 7 | Application | Defines the messages a particular application exchanges | HTTP, DNS, SSH | Web browser, web server, DNS resolver |
| 6 | Presentation | Represents data so both sides understand it: character encoding, compression, encryption | TLS (often placed here), UTF-8, gzip | TLS library inside the browser |
| 5 | Session | Opens, maintains and closes a dialogue between two programs | (Rarely a separate protocol today; parts live in TLS and HTTP) | – |
| 4 | Transport | Carries data between two *programs* (identified by port numbers), reliably or not | TCP, UDP, QUIC | Operating system kernel; layer-4 load balancer |
| 3 | Network | Moves packets between *networks*, end to end, using logical addresses | IPv4, IPv6, ICMP | **Router**, firewall |
| 2 | Data link | Moves frames between devices on the *same* link or LAN, using hardware addresses | Ethernet (IEEE 802.3), Wi-Fi (IEEE 802.11), ARP | **Switch**, network interface card (NIC), Wi-Fi access point |
| 1 | Physical | Turns bits into signals (voltage, light, radio) and back | 1000BASE-T copper, fibre optics, Wi-Fi radio | Cable, connector, transceiver, hub, repeater |

Memory aid, top to bottom: **A**ll **P**eople **S**eem **T**o **N**eed **D**ata **P**rocessing. (Any sentence you remember is fine.)

Layers 5 and 6 cause the most confusion. In modern systems their jobs are done *inside the application* or by libraries it calls: TLS encryption, for example, is a library the browser uses before handing data to TCP. Engineers therefore rarely say "layer 5" or "layer 6" out loud, while "layer 2", "layer 3", "layer 4" and "layer 7" are everyday words.

### 4.5 The TCP/IP four-layer model

The internet was built from a different, simpler model, named after its two most important protocols. It has four layers:

| TCP/IP layer | Covers OSI layers | What it does here |
|---|---|---|
| **Application** | 5, 6, 7 | Everything an application does: HTTP, DNS, SSH, and TLS encryption |
| **Transport** | 4 | TCP or UDP between two programs, identified by ports |
| **Internet** | 3 | IP packets between any two hosts on any networks |
| **Link** (also called network access) | 1, 2 | Getting a frame across one physical link: Ethernet, Wi-Fi |

Some books split the link layer into "data link" and "physical" and call it a five-layer model. The idea is identical.

**Why engineers use both.** The TCP/IP model describes how the software in your operating system is actually organised: the kernel implements the link, internet and transport layers, and applications do everything above. The OSI model gives finer, numbered vocabulary that the whole industry uses for products and problems: a *layer-4* load balancer forwards TCP connections without reading them; a *layer-7* load balancer reads HTTP requests and can route `/api` and `/images` to different servers (C04-L18). In this course we name the TCP/IP layer when explaining how things work and the OSI number when talking like an engineer.

### 4.6 Encapsulation: an envelope at every layer

When the till sends an order, the data travels **down** the layers on the sending host. Each layer treats whatever it receives from above as an opaque payload and puts its own **header** in front: a small block of fields that the *same* layer on the other side will read. The link layer also adds a **trailer** at the end. This wrapping is called **encapsulation**. On the receiving host the data travels **up** the layers and each layer removes and reads its own header: **decapsulation**.

The unit of data at each layer has a name, the **PDU** (protocol data unit). Use the right name and other engineers know immediately which layer you mean:

| Layer | PDU name | What it contains |
|---|---|---|
| Application | **Message** (or simply "data") | The HTTP request text, a DNS question |
| Transport, TCP | **Segment** | TCP header + a piece of the message |
| Transport, UDP | **Datagram** | UDP header + the message |
| Internet | **Packet** | IP header + one segment or datagram |
| Link | **Frame** | Ethernet header + one packet + trailer (frame check sequence) |
| Physical | **Bits** (symbols, signals) | The frame as voltages, light or radio |

People often say "packet" loosely for any of these, and that is fine in conversation. When you describe a problem, be precise: "the *frame* was dropped by the switch" and "the *packet* was dropped by the router" point at different devices.

Here is the HTTP request from this lesson's capture, measured byte by byte:

```text
  HTTP request text (application message) ........................ 85 bytes
+ TCP header  (source port, destination port, sequence numbers ...)  20 bytes  -> TCP segment    = 105 bytes
+ IPv4 header (source IP, destination IP, TTL, protocol = TCP ...)  20 bytes  -> IP packet      = 125 bytes
+ Ethernet header (destination MAC, source MAC, type = IPv4)        14 bytes  -> Ethernet frame = 139 bytes
  (+ 4-byte frame check sequence, added and removed by the network card; captures usually do not show it)
```

Two things to notice:

- **Overhead.** 54 of the 139 bytes (39%) are headers. Small messages pay a high price for being addressed; large transfers pay much less, because the headers stay the same size while the payload grows to about 1,460 bytes per segment.
- **Each layer only reads its own header.** A switch looks at the Ethernet header and nothing else. A router looks at the IP header (and rewrites a few fields). Only the server's web software reads the HTTP text. This is why a firewall that "allows port 443" knows nothing about whether the HTTP request inside is valid.

### 4.7 Addresses at each layer

Every layer that has to choose *where* something goes has its own kind of address:

| Address | Layer | Example | Identifies | Scope |
|---|---|---|---|---|
| **MAC address** | Link (2) | `52:54:00:c4:01:25` | A network interface (hardware or virtual) | One LAN only; never crosses a router |
| **IP address** | Internet (3) | `10.1.0.25`, `203.0.113.80` | A host's interface on a network | End to end, across the internet |
| **Port number** | Transport (4) | `80`, `443`, `50312` | One program (socket) on a host | Meaningful only together with an IP address |
| **Hostname** | Application (7) | `shop.brewbase.test` | A service, for humans | Translated to IP addresses by DNS |

A **MAC address** (media access control) is 48 bits written as six hex bytes. An **IPv4 address** is 32 bits written as four decimal numbers (C04-L04 takes it apart). A **port** is a 16-bit number from 0 to 65,535; servers listen on well-known ports (80 for HTTP, 443 for HTTPS, 53 for DNS, 22 for SSH) and clients pick a temporary **ephemeral port** for each connection (on Linux, from 32768 to 60999 by default).

**The most important idea in this lesson:** the IP addresses in a packet stay the same from the client to the server, but the MAC addresses are **replaced at every router**. MAC addresses only get a frame to the next device on the same link. When the till sends to a cloud server, the destination MAC in the frame that leaves the till is the MAC of the **shop's router** (its *default gateway*), not the server's. The router removes that frame, looks at the IP packet inside, and builds a brand-new frame for the next link. So the answer to self-check question 2 is **no**: your laptop never learns the web server's MAC address and never needs it. (Network address translation, C04-L09, is the exception that rewrites IP addresses too.)

### 4.8 Devices by layer

A device is described by the highest layer it has to read to do its job:

| Device | Layer | What it reads | What it does |
|---|---|---|---|
| **NIC** (network interface card) | 1-2 | Signals and MAC addresses | Turns frames into signals and back; accepts frames addressed to its own MAC (or broadcast) |
| Hub, repeater | 1 | Signals only | Regenerates signals and copies them to every port; obsolete in wired networks |
| **Switch** | 2 | Destination MAC address | Forwards each frame only out of the port where that MAC lives (C04-L03) |
| Wi-Fi access point | 2 | MAC addresses | Bridges radio frames to the wired Ethernet |
| **Router** | 3 | Destination IP address | Chooses the next hop toward the destination network; decreases the TTL (C04-L07) |
| **Firewall** | 3-4 (some 7) | IP addresses, protocol, ports, connection state | Allows or drops traffic according to rules (C04-L10) |
| **Load balancer** | 4 or 7 | Ports (L4) or HTTP requests (L7) | Spreads connections or requests across several servers (C04-L18) |

Real boxes often combine several roles. Your home "router" is a router, a switch, a Wi-Fi access point, a firewall, a NAT gateway, a DHCP server and a DNS forwarder in one plastic case. Self-check question 3: a switch and a router are different jobs, even when one box does both.

### 4.9 Who writes the rules: IETF, IEEE and RFCs

Protocols only work because their formats are published and everyone follows the same text.

- The **IETF** (Internet Engineering Task Force) develops internet protocols: IP, TCP, UDP, DNS, HTTP, TLS. Its documents are called **RFCs** (originally "Requests for Comments"). Each RFC has a permanent number and is never edited after publication; a revision gets a new number and *obsoletes* the old one. Some you will meet: RFC 791 (IPv4), RFC 9293 (TCP, which in 2022 replaced the original 1981 RFC 793), RFC 1035 (DNS), RFC 9110 and RFC 9112 (HTTP semantics and HTTP/1.1), RFC 8446 (TLS 1.3), RFC 9000 (QUIC). RFCs are free to read at rfc-editor.org.
- The **IEEE** (Institute of Electrical and Electronics Engineers) standardises the lower layers through its **802** committee: **802.3** is Ethernet, **802.11** is Wi-Fi, **802.1Q** is VLAN tagging (C04-L08).
- **IANA** (Internet Assigned Numbers Authority) keeps the registries that make numbers mean the same thing everywhere: well-known port numbers, protocol numbers (6 = TCP, 17 = UDP) and the top of the IP address hierarchy.

You do not need to read RFCs now. You need to know they exist, because when two engineers disagree about how a protocol behaves, the RFC settles it.

### 4.10 What happens when you type a URL: the course map

Here is the journey of one request, at the level of detail this course will fill in. A customer at home types `http://shop.brewbase.test/menu` into a browser (we use plain HTTP so every layer is visible; real shops use HTTPS).

1. **Parse the URL.** The browser splits it into scheme (`http`, so port 80 by default), hostname (`shop.brewbase.test`) and path (`/menu`).
2. **Resolve the name with DNS.** The browser asks the operating system, which asks a DNS resolver (here, the home router at 10.1.0.1) for the IPv4 address of the name. The answer is 203.0.113.80. DNS questions normally travel in UDP datagrams to port 53. *(C04-L12)*
3. **Decide where to send.** The laptop compares the server's address with its own network (10.1.0.0/24). 203.0.113.80 is not local, so the packet must go to the **default gateway**, 10.1.0.1. *(C04-L04, C04-L07)*
4. **Find the gateway's MAC address with ARP.** If the laptop does not already know the router's MAC, it broadcasts an ARP question on the LAN ("who has 10.1.0.1?") and the router replies. *(C04-L03)*
5. **Open a TCP connection.** The laptop's kernel sends a SYN segment to 203.0.113.80 port 80, the server replies SYN-ACK, the laptop replies ACK: the **three-way handshake**. *(C04-L11)*
6. **Secure it with TLS (for HTTPS only).** Over the new connection, client and server exchange TLS handshake messages, the server proves its identity with a certificate, and both derive encryption keys. Our plain-HTTP example skips this step. *(C04-L15)*
7. **Send the HTTP request.** `GET /menu HTTP/1.1` plus headers such as `Host:`, in a TCP segment, in an IP packet, in an Ethernet or Wi-Fi frame. *(C04-L14)*
8. **Route across networks.** The home router strips the frame, decreases the IP TTL by one, translates the private source address to its public one (NAT, C04-L09) and forwards the packet to the ISP. Each router on the way repeats "read destination IP, pick next hop, build a new frame". On the server's side, a firewall and a load balancer may inspect it before a web server receives it. *(C04-L07 to C04-L10, C04-L18)*
9. **Receive the response.** The server's HTTP response (`200 OK` plus the menu as JSON) comes back the same way, encapsulated in reverse.
10. **Render and close.** The browser displays the page; later the TCP connection is closed with FIN segments (or kept open for further requests).

Notice that steps 2 to 6 happen *before* a single byte of the actual request is sent. When a page is slow to start, they are where the time often goes, and when a request "fails", the step that failed tells you which team and which lesson to look at.

### 4.11 Reading your first capture in Wireshark

A **packet capture** is a recording of the frames that passed a network interface, saved to a file (usually `.pcap` or `.pcapng`). **Wireshark** is a free program that opens these files and decodes every header into named fields. It has three panes:

- **Packet list** (top): one row per frame, with its number, time, source, destination, the highest protocol it recognised and a summary ("Info").
- **Packet details** (middle): the selected frame as a tree, one line per layer, *outermost first*: `Frame` (capture metadata, not a real header), `Ethernet II`, `Internet Protocol Version 4`, `Transmission Control Protocol`, `Hypertext Transfer Protocol`. Expand a line to see its fields.
- **Packet bytes** (bottom): the raw bytes in hex and as text. Clicking a field in the details pane highlights its bytes here.

The order of lines in the details pane *is* the encapsulation order. Reading a capture top-down means reading from the outside envelope inwards.

A capture shows only what passed the interface where it was recorded. This lesson's capture was taken on the customer's laptop, so it shows the laptop's own MAC and private IP address; a capture taken on the server would show different MAC addresses and, because of NAT, a different client IP address for the very same request.

### Key terms

| Term | What it means | Often confused with |
|---|---|---|
| Protocol | An agreed message format and set of rules | A program (one program can speak many protocols) |
| Layer | One level of a networking model with one job | A device (one device can work at several layers) |
| Encapsulation | Wrapping data from the layer above in this layer's header | Encryption (encapsulation hides nothing) |
| PDU | The unit of data at a layer: message, segment, datagram, packet, frame | "Packet" used loosely for all of them |
| Frame | Link-layer PDU; carries MAC addresses | Packet (layer 3) |
| Segment / datagram | Transport-layer PDU for TCP / UDP | IP packet |
| MAC address | 48-bit link-layer address of an interface; local to one LAN | IP address (end to end) |
| Port | 16-bit number that identifies a program on a host | A physical socket on a switch, also called a port |
| Default gateway | The router a host sends to for any non-local destination | DNS server (often the same box at home, but a different job) |
| TTL (time to live) | IPv4 header field each router decreases by one; the packet is dropped at zero | DNS TTL (how long an answer may be cached) |
| Autonomous system | A network under one administration with its own routing policy | An ISP (an ISP is one kind of AS) |
| RFC | A numbered IETF document that defines or describes a protocol | A law (RFCs are agreements; compliance is voluntary) |

## 5. Architecture and working principles

### 5.1 Encapsulation down one stack and up the other

```mermaid
%% C04-D01 Encapsulation across the TCP/IP layers
flowchart TB
    subgraph SENDER["Sending host (the customer's laptop)"]
      direction TB
      A1["Application: HTTP message<br/>GET /menu ... (85 B)"]
      T1["Transport: TCP segment<br/>[TCP hdr 20 B | message]"]
      I1["Internet: IP packet<br/>[IP hdr 20 B | segment]"]
      L1["Link: Ethernet frame<br/>[Eth hdr 14 B | packet | FCS 4 B]"]
      A1 -->|"add ports"| T1 -->|"add IP addresses"| I1 -->|"add MAC addresses"| L1
    end
    WIRE(["Physical: bits on copper, fibre or radio"])
    subgraph RECEIVER["Receiving host (the web server)"]
      direction BT
      L2["Link: check FCS, read MACs,<br/>remove Ethernet header"]
      I2["Internet: read IP addresses,<br/>remove IP header"]
      T2["Transport: read ports, deliver<br/>to the program on port 80"]
      A2["Application: web server reads<br/>GET /menu"]
      L2 --> I2 --> T2 --> A2
    end
    L1 --> WIRE --> L2
```

*Figure C04-D01: encapsulation across the TCP/IP layers, with the byte sizes from this lesson's capture.*

1. The browser produces an 85-byte HTTP message: the application layer's PDU.
2. The transport layer (TCP in the kernel) adds a 20-byte header with source port 50312 and destination port 80, producing a segment.
3. The internet layer adds a 20-byte IPv4 header with source 10.1.0.25, destination 203.0.113.80 and TTL 64, producing a packet.
4. The link layer adds a 14-byte Ethernet header with destination MAC (the router) and source MAC (the laptop), plus a 4-byte frame check sequence: a frame.
5. The physical layer sends the frame as signals.
6. The receiver reverses the process: each layer checks and removes its own header and passes the rest upward, until the web server program reads the request.

*Alt text: Two vertical stacks. On the sender, an HTTP message gains a TCP header, then an IP header, then an Ethernet header and trailer as it moves down through transport, internet and link layers to the physical wire. On the receiver, the frame moves up through the same layers, each removing its header, until the web server reads the message.*

In reality the frame crosses several routers between the two stacks. Each router runs only the bottom two layers and the internet layer: it decapsulates the frame, reads and updates the IP header, and encapsulates the packet in a new frame for the next link. The transport and application layers are only touched at the two ends. That is why TCP and HTTP are called **end-to-end** protocols.

### 5.2 The journey of a web request

```mermaid
%% C04-D02 The journey of a web request from browser to server
sequenceDiagram
    autonumber
    participant B as Browser (laptop 10.1.0.25)
    participant R as Home router and DNS resolver (10.1.0.1)
    participant N as Internet routers (ISPs, about 12 hops)
    participant S as Web server shop.brewbase.test (203.0.113.80)
    B->>R: ARP: who has 10.1.0.1? (only if not cached)
    R-->>B: ARP: 10.1.0.1 is at 02:c4:01:00:00:01
    B->>R: DNS query (UDP to port 53): A record for shop.brewbase.test?
    R-->>B: DNS response: 203.0.113.80
    B->>N: TCP SYN to 203.0.113.80:80 (via the router, which applies NAT)
    N->>S: SYN forwarded hop by hop, TTL decreasing
    S-->>B: SYN-ACK (back along the routers)
    B->>S: ACK - the connection is open
    Note over B,S: HTTPS only: TLS handshake here (C04-L15)
    B->>S: HTTP GET /menu, Host: shop.brewbase.test
    S-->>B: HTTP/1.1 200 OK + JSON menu
    B->>S: FIN - client closes its side
    S-->>B: FIN - server closes its side, final ACK follows
```

*Figure C04-D02: the journey of a web request from browser to server, as covered step by step in this course.*

1. Steps 1-2: the laptop learns its gateway's MAC address with ARP (C04-L03). Usually this is already cached.
2. Steps 3-4: DNS turns the hostname into an IP address (C04-L12).
3. Steps 5-8: TCP's three-way handshake opens a connection; every packet passes the home router (NAT, C04-L09) and a chain of internet routers (C04-L07).
4. The note marks where TLS would run for HTTPS (C04-L15).
5. Steps 9-10: the HTTP request and response (C04-L14).
6. Steps 11-12: both sides close the connection (C04-L11).

*Alt text: A sequence diagram with four participants: browser, home router, internet routers and web server. The browser resolves the gateway's MAC with ARP, asks the router for the server's address with DNS, opens a TCP connection through the internet routers with SYN, SYN-ACK and ACK, sends an HTTP GET, receives a 200 OK, and both sides close the connection with FIN messages.*

### 5.3 Which fields change on the way

| Field | Set by | Changes at each router? |
|---|---|---|
| Source and destination MAC | Link layer of each sender on each link | **Yes**, a new frame on every link |
| TTL | Sender (64 on Linux and macOS, 128 on Windows) | **Yes**, decreased by 1 per router |
| IP header checksum | Each sender and router | **Yes**, because the TTL changed |
| Source and destination IP | The client and server | No (except at NAT devices) |
| Source and destination port | The client's kernel and the server program | No (except at NAT devices) |
| HTTP request | The browser | No (unless a proxy deliberately changes it) |

This table explains a trick you will use constantly: if a server's replies arrive with TTL 52 and the server is a Linux machine that starts at 64, the replies crossed 64 - 52 = **12** routers. If a host on your own LAN replies with TTL 64, no router was involved.

## 6. Real-world engineering examples

**"Ping works, so the network is fine."** A shop's tills cannot submit orders, but the shop manager can ping the API server. Ping uses ICMP, a layer-3 protocol: it proves that packets can travel to the server's IP address and back. It proves nothing about TCP port 443 (layer 4), the TLS certificate (application) or the HTTP response. An engineer who thinks in layers says: "Layers 1-3 work; test layer 4 next" and runs a port test (C04-L02 shows `Test-NetConnection` and `nc`). In this illustrative case a firewall rule change had blocked port 443 from the shop networks.

**Choosing a load balancer.** A team wants requests for `/images` to go to a cheap static file service and everything else to `orders-api`. A layer-4 load balancer sees only IP addresses and ports, so it cannot tell the two apart. They need a layer-7 load balancer that reads the HTTP path. The layer number in a product's description tells you what it can see, and therefore what it can do (C04-L18).

**Reading a ticket correctly.** A ticket says "the packet never arrives at the server". A capture on the client shows the TCP SYN leaving with the right destination IP, but the destination MAC is that of an old, decommissioned router: the client's default gateway setting was wrong. The fix is at layer 3 configuration, discovered by reading layer 2 fields. Naming the PDU and the field ("the frame's destination MAC is wrong") points straight at the cause.

**Estimating overhead for small messages.** A fleet of 2,000 sensors each sends a 20-byte reading over UDP every second. On the wire each frame is 14 (Ethernet) + 20 (IPv4) + 8 (UDP) + 20 (data) = 62 bytes, so two-thirds of the traffic is headers. Batching ten readings into one datagram (14 + 20 + 8 + 200 = 242 bytes) cuts the header share to about 17%. Layer awareness turns into a design decision.

## 7. Technical demonstration

The demonstrations use the lab's capture file, so you can repeat them exactly. They need Python 3 (any operating system: `python3` on Linux and macOS, `py` or `python` on Windows) and a copy of the lab's `files/` folder.

### 7.1 A text-mode dissector (any OS with Python 3)

The course ships a 100-line dissector, `read_capture.py`, that reads the same file Wireshark does. Run it from the lab's `files/` folder:

```bash
python3 read_capture.py brewbase-menu.pcap
```

Expected output (each line is one frame, read from the outside layer inwards; the long lines are shortened here with `...`):

```text
 1  0.000000s   78B | Eth 52:54:00:c4:01:25 -> 02:c4:01:00:00:01 | IPv4 10.1.0.25 -> 10.1.0.1 TTL 64 | UDP 41873 -> 53  len 36 | DNS query
 2  0.004210s   94B | Eth 02:c4:01:00:00:01 -> 52:54:00:c4:01:25 | IPv4 10.1.0.1 -> 10.1.0.25 TTL 64 | UDP 53 -> 41873  len 52 | DNS response
 3  0.005032s   66B | Eth 52:54:00:c4:01:25 -> 02:c4:01:00:00:01 | IPv4 10.1.0.25 -> 203.0.113.80 TTL 64 | TCP 50312 -> 80 [SYN] len 0
 4  0.028114s   66B | Eth 02:c4:01:00:00:01 -> 52:54:00:c4:01:25 | IPv4 203.0.113.80 -> 10.1.0.25 TTL 52 | TCP 80 -> 50312 [SYN,ACK] len 0
 5  0.028201s   54B | ... | TCP 50312 -> 80 [ACK] len 0
 6  0.028390s  139B | ... | TCP 50312 -> 80 [PSH,ACK] len 85 | HTTP GET /menu HTTP/1.1
 7  0.051377s   54B | ... | TCP 80 -> 50312 [ACK] len 0
 8  0.052040s  273B | ... | TCP 80 -> 50312 [PSH,ACK] len 219 | HTTP HTTP/1.1 200 OK
 9  0.052110s   54B | ... | TCP 50312 -> 80 [ACK] len 0
10  0.052655s   54B | ... | TCP 50312 -> 80 [FIN,ACK] len 0
11  0.075802s   54B | ... | TCP 80 -> 50312 [FIN,ACK] len 0
12  0.075870s   54B | ... | TCP 50312 -> 80 [ACK] len 0
```

**What to notice:**
- Frames 1-2 are UDP to port 53 (DNS); everything else is one TCP connection between port 50312 and port 80.
- Every frame from the laptop goes to the router's MAC `02:c4:01:00:00:01`, even though the IP destination is the web server.
- The server's packets arrive with TTL 52; the router's DNS answer arrives with TTL 64 because the router is on the same LAN.
- The handshake took about 23 ms (frame 3 at 0.005 s, frame 4 at 0.028 s): one **round trip** to the server.
- `len` is the payload carried by the transport layer. Frames 3-5, 7 and 9-12 carry none: they are pure control segments.

### 7.2 Decode an IPv4 header by hand (any OS with Python 3)

A header is nothing more than bytes at fixed positions. These are the 20 bytes of the IPv4 header in frame 6, copied from Wireshark's bytes pane. Start Python (`python3`, or `py` on Windows) and type:

```python
>>> ip_header = bytes.fromhex('45 00 00 7d 3a 04 40 00 40 06 ba 0c 0a 01 00 19 cb 00 71 50')
>>> ip_header[0] >> 4                       # top 4 bits of byte 0: the IP version
4
>>> (ip_header[0] & 0x0F) * 4               # bottom 4 bits: header length in 4-byte words
20
>>> int.from_bytes(ip_header[2:4], 'big')   # total length of the packet in bytes
125
>>> ip_header[8]                            # time to live
64
>>> ip_header[9]                            # protocol number: 6 = TCP, 17 = UDP
6
>>> '.'.join(str(b) for b in ip_header[12:16])
'10.1.0.25'
>>> '.'.join(str(b) for b in ip_header[16:20])
'203.0.113.80'
```

**What to notice:** `0x45` packs two fields into one byte (version 4, header length 5 × 4 = 20 bytes). `0x7d` is 125, which is 20 (IP) + 20 (TCP) + 85 (HTTP): the IP header announces the size of everything it wraps. `0x40` is 64, the TTL. The source address `0a 01 00 19` is simply 10, 1, 0, 25 in hex. Wireshark does exactly this, for thousands of protocols.

**Common errors:** `ValueError: non-hexadecimal number found in fromhex()` means a character other than 0-9, a-f or spaces slipped in (often a colon copied from a MAC address). `IndexError` means the byte string is shorter than you think: count the bytes.

### 7.3 The same capture in Wireshark (Windows, macOS or Linux desktop)

Open `brewbase-menu.pcap` with **File → Open**, select frame 6 and expand each line in the details pane. You should see these lines (field values are what Wireshark 4.x displays; minor wording differs between versions, and this exact screen was not captured for this draft):

```text
Frame 6: 139 bytes on wire (1112 bits), 139 bytes captured (1112 bits)
Ethernet II, Src: 52:54:00:c4:01:25, Dst: 02:c4:01:00:00:01
Internet Protocol Version 4, Src: 10.1.0.25, Dst: 203.0.113.80
Transmission Control Protocol, Src Port: 50312, Dst Port: 80, Seq: 1, Ack: 1, Len: 85
Hypertext Transfer Protocol
    GET /menu HTTP/1.1\r\n
    Host: shop.brewbase.test\r\n
```

Wireshark shows **relative sequence numbers** (Seq: 1) by default to make reading easier; the real 32-bit values are in the segment (C04-L11 explains them). Try three **display filters** in the bar above the packet list and press Enter after each:

| Filter | Shows | Why it is useful |
|---|---|---|
| `dns` | Frames 1-2 | Isolate name lookups |
| `tcp.flags.syn == 1` | Frames 3-4 | Find every connection attempt |
| `http` | Frames 6 and 8 | Jump straight to requests and responses |

Some Wireshark builds label the MAC addresses with a vendor name; ours are *locally administered* addresses that belong to no vendor, so you will see them in plain hex.

## 8. Hands-on lab

The full lab is in [`../labs/LAB01_Dissect_One_Web_Request_In_A_Packet_Capture/README.md`](../labs/LAB01_Dissect_One_Web_Request_In_A_Packet_Capture/README.md). Summary:

- **Objective:** open a provided capture of one HTTP request in Wireshark, label each header with its layer and PDU name, and answer ten questions (source MAC, TTL, ports, HTTP status and more).
- **Environment and cost:** your own computer with Wireshark; free; about 45 minutes. No VM yet.
- **You will:** read the packet list as a story (DNS, handshake, request, response, close), annotate frame 6 layer by layer with byte counts that add up to 139, and fill in an answer sheet.
- **Validation:** `check.sh` grades your answer sheet against facts it reads from the capture itself and prints `PASS` or `FAIL` per question; your annotation table is self-checked against figure C04-D01.

**Browser practice:** the SIM-NET simulation on this lesson's page lets you watch a request leave one host and arrive at another, layer by layer, as headers are added and removed. It needs no installation and is a good warm-up before the lab; the lab remains the real thing, because it uses a real capture format.

## 9. Common mistakes and troubleshooting

| Symptom or claim | What is really going on | What to do |
|---|---|---|
| "The destination MAC in my capture is wrong: it isn't the server's" | For any non-local destination, the frame goes to the default gateway's MAC | Expected. Check that it matches the gateway's MAC (`ip neigh` in C04-L02) |
| "Ping works, so the application's network path is fine" | Ping tests layer 3 only | Test the transport port (C04-L02) and then the application |
| Calling everything a "packet" in an incident report | Frames, packets and segments are handled by different devices | Name the PDU and the field: "the TCP segment was reset", "the frame was dropped" |
| Expecting to see the server's private IP in a client capture | NAT and load balancers change what each side sees | Remember the capture point; compare captures taken at both ends |
| Wireshark shows only `TCP`, not `HTTP`, for port 80 traffic | HTTP dissector disabled, or traffic on an unusual port | Analyze → Enabled Protocols, or Decode As |
| HTTPS capture shows "Application Data" instead of HTTP | TLS encrypts everything above the transport layer | Expected; C04-L15 shows how to inspect TLS legitimately |
| TTL in a reply is 117 and you assume 11 hops | The sender may be Windows, which starts at 128 | Hops = nearest common start value (64, 128 or 255) minus the received TTL: here 11 |
| Confusing a switch port with a TCP port | Same word, different layers | Say "switch port" (physical) or "TCP port 443" (transport) |

## 10. Best practices

- **Locate before you fix.** Before changing anything, state at which layer a problem appears and which evidence proves the layers below it work. C04-L23 turns this into a full method.
- **Name the capture point.** Every capture answers "what passed *this* interface". Write down where it was taken, or two people will draw opposite conclusions from it.
- **Use the right PDU name in writing.** It costs nothing and removes a whole class of misunderstandings in tickets and incident notes.
- **Prefer the standard to a blog post.** When behaviour is disputed, find the RFC or IEEE standard section; blog posts may describe one vendor's quirks.
- **Capture only what you need, and treat captures as sensitive.** A capture of unencrypted traffic contains everything that was sent, including passwords and personal data. Store it like any other secret and delete it when finished.

## 11. Knowledge check

1. **(Multiple choice)** A device forwards traffic based only on destination MAC addresses. Which layer, and which device?
   a) Layer 1, hub b) Layer 2, switch c) Layer 3, router d) Layer 7, load balancer
2. **(Multiple choice)** What is the PDU at the transport layer when the protocol is UDP?
   a) Frame b) Packet c) Segment d) Datagram
3. **(Conceptual)** Explain in two or three sentences why engineers use the OSI model's numbers even though the internet is built on the TCP/IP model.
4. **(Calculation)** An application sends 1,000 bytes over TCP/IPv4 on Ethernet in one segment with no options. How many bytes long is the frame as captured (without the frame check sequence)? What fraction of it is headers?
5. **(Conceptual)** As a packet travels from a laptop to a web server across four routers, which of these change: source MAC, destination IP, TTL, destination port? Explain why.
6. **(Scenario)** A capture on a web server shows requests arriving with TTL 55 from a client known to run Linux. How many routers are between them? Another client's packets arrive with TTL 120. What is the most likely starting value and hop count?
7. **(Ordering)** Put these in the order they happen when you load `https://shop.brewbase.test` for the first time: HTTP GET, TLS handshake, DNS lookup, TCP handshake, ARP for the gateway.
8. **(Practical, capture reading)** In this lesson's capture, which frame numbers form the TCP three-way handshake, and how long did the handshake take?
9. **(Scenario)** A developer says: "The firewall allows port 443, so the API must be receiving our requests." Using layers, explain why that may be false.
10. **(Multiple choice)** Which organisation publishes the Ethernet and Wi-Fi standards?
    a) IETF b) IANA c) IEEE d) ISO
11. **(Practical)** In Wireshark's details pane for frame 8, list the lines in the order shown and the PDU name that each header line belongs to.

Answers with explanations: [`../exercises/L01_answers.md`](../exercises/L01_answers.md)

## 12. Practical assignment

**Write the journey of a Brewbase order.** The till in Brewbase shop 7 (address 10.1.7.21, default gateway 10.1.7.1, DNS resolver 10.1.7.1) sends an order with `POST https://api.brewbase.test/orders`. The API's public address is 203.0.113.10. Between the shop and the API are the shop's router (which also does NAT), about eight internet routers, a firewall and a layer-7 load balancer in front of three `orders-api` servers.

Produce a one-page walk-through (a table is best) that a new colleague could follow.

**Requirements:**
1. At least ten numbered steps from "the till software builds the request" to "the till receives the response", in the correct order, including ARP, DNS, TCP, TLS, HTTP and routing.
2. For each step: the protocol, its TCP/IP layer and OSI layer number, the PDU name, the addresses or ports involved, and the device or software that handles it.
3. A short section stating which fields in the order's packets change at the shop router and which do not, with one sentence of reasoning each.
4. One Mermaid `sequenceDiagram` (or a hand drawing) of the journey with at least five participants.
5. For three of your steps, the Wireshark display filter you would use to find that step in a capture taken on the till.

**Acceptance criteria:**
- Steps are in a working order (ARP and DNS before TCP; TCP before TLS; TLS before HTTP).
- Every PDU name and layer number is correct.
- The destination MAC of the till's frames is identified as the shop router's, not the API's or the load balancer's.
- The change/no-change section mentions MAC addresses, TTL and the NAT rewrite of the source address and port.
- The three filters are valid Wireshark display filters (they turn green in the filter bar).

Hints (open only after a real attempt): [`../exercises/L01_hints.md`](../exercises/L01_hints.md) · Reference solution (open last): [`../exercises/L01_solution.md`](../exercises/L01_solution.md)

## 13. Lesson summary

- A network is hosts and other nodes joined by links, exchanging **packets** according to **protocols**. LANs cover a site, WANs join sites, and the internet joins tens of thousands of independently run **autonomous systems**.
- The **OSI model** (7 layers) gives the vocabulary engineers speak; the **TCP/IP model** (4 layers: link, internet, transport, application) describes how the software is built.
- **Encapsulation** adds a header at each layer on the way down; **decapsulation** removes them on the way up. PDUs: message, **segment** (TCP) or **datagram** (UDP), **packet**, **frame**, bits.
- Each layer has its own address: **MAC** (one link), **IP** (end to end), **port** (one program), **hostname** (for humans, via DNS). MAC addresses change at every router; IP addresses do not, except at NAT.
- Devices are named by the highest layer they read: NIC and switch (2), router (3), firewall (3-4), load balancer (4 or 7).
- The IETF publishes **RFCs** for internet protocols; the IEEE **802** committee standardises Ethernet and Wi-Fi.
- Typing a URL triggers URL parsing, DNS, the gateway decision, ARP, a TCP handshake, TLS (for HTTPS), HTTP and routing at every hop: the map for the rest of this course.
- Wireshark shows a capture as a packet list, a layered details tree (outermost header first) and raw bytes.

## 14. Further learning

Optional. Our lesson is complete without these.

- [Computer Networks: A Systems Approach](https://book.systemsapproach.org/) (Larry Peterson & Bruce Davie, Systems Approach): the free, open textbook; its first chapter discusses layering and architecture in depth.
- [Cloudflare Learning Center](https://www.cloudflare.com/learning/) (Cloudflare): short, clear explainers on the OSI model, DNS and what happens on the way to a website.
- [Wireshark User's Guide](https://www.wireshark.org/docs/wsug_html_chunked/) (Wireshark Foundation): the official guide to the panes, filters and options used in this lesson's lab.
