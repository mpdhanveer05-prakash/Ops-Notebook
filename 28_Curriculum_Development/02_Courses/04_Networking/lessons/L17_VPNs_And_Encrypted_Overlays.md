---
id: C04-L17
title: "VPNs and encrypted overlays"
course: C04
module: C04-M5
type: mixed
level: intermediate
duration: 90
lab_id: C04-LAB17
status: draft
last_reviewed: 2026-11-18
validated_on: null
---

# VPNs and encrypted overlays

## 1. Lesson introduction

The Brewbase engineering team has four developers who work from home, three cloud environments (staging, production, QA) and a small office with a local PostgreSQL replica. None of these can connect to each other by default: home networks have private IPs behind NAT, the cloud environments are in private subnets, and the office network is behind a business router.

The operations team has three problems to solve:
1. Developers need to reach private cloud services as though they were on the same network.
2. The office and the cloud need to exchange data securely without routing everything through the developers' laptops.
3. The QA engineer needs to run automated tests that reach all three cloud environments simultaneously.

All three problems have the same answer: a **VPN** (Virtual Private Network) or an encrypted overlay network. This lesson explains what these are, how they work, what the differences are between IPsec, OpenVPN and WireGuard, and when to use each.

## 2. Prerequisites

- **C04-L11 TCP and UDP:** you need to understand UDP, TCP and the concept of encapsulation.
- **C04-L15 TLS, certificates and HTTPS:** symmetric encryption, key exchange, digital signatures.
- **C04-L16 SSH as a secure transport:** public-key authentication — WireGuard uses a similar key model.
- Familiarity with IP routing basics (C04-L07).

## 3. Learning objectives

After this lesson you will be able to:

1. **Explain** what a VPN does at the network layer: encapsulation, tunnelling and encryption.
2. **Distinguish** between site-to-site, remote-access and mesh VPN topologies.
3. **Compare** IPsec, OpenVPN and WireGuard by complexity, performance and use case.
4. **Configure** a WireGuard peer-to-peer tunnel between two machines.
5. **Explain** what a zero-trust overlay network is and how tools like Tailscale differ from traditional VPNs.

## 4. Conceptual explanation

### 4.1 What a VPN does

A VPN creates a virtual network interface on your machine. Packets sent to that interface are **encapsulated** (wrapped inside another packet) and **encrypted** before being sent across the real network. At the other end they are decrypted and unwrapped, and the original packet emerges as though it arrived directly.

From the perspective of the application sending traffic, it looks like the destination is on a local network. The VPN is transparent to everything above IP.

**Analogy:** Imagine sending a confidential letter. You put it in a sealed envelope (encryption), then put that envelope inside a standard postal envelope with the recipient's address (encapsulation). The postal system delivers the outer envelope; the recipient opens it and finds the inner letter. Nobody who handles the outer envelope can read the inner one.

### 4.2 Three VPN topologies

| Topology | Use case | Example |
|----------|----------|---------|
| **Site-to-site** | Connect two offices or a data centre to a cloud VPC permanently | Office to AWS VPC; two data centres |
| **Remote access** | Individuals connect to a corporate network from anywhere | Developer connecting from home to Brewbase staging |
| **Mesh / overlay** | Every node connects to every other node directly; no central gateway | WireGuard mesh; Tailscale network |

**Site-to-site:** a VPN gateway at each site maintains a permanent encrypted tunnel. Traffic from one site flows through the tunnel to reach the other. Neither site needs to know the other's internal topology.

**Remote access:** a central VPN server accepts connections from individual clients. Each client gets a virtual IP address in the VPN's address space and can reach private resources behind the server. Classic examples: Cisco AnyConnect, OpenVPN Access Server, WireGuard.

**Mesh:** every node has a key pair. Each node can open a direct encrypted channel to any other node. There is no central gateway; a lightweight coordination server distributes public keys. If two nodes cannot connect directly (both behind NAT), traffic relays through a server. Tailscale is built on WireGuard and uses this model.

### 4.3 Key terms

| Term | Meaning |
|------|---------|
| **Tunnel** | A virtual point-to-point link that carries encapsulated packets |
| **Encapsulation** | Wrapping one packet inside another; the outer packet carries it across the internet |
| **Virtual interface** | A network interface (e.g. `wg0`, `tun0`) that exists only in software and is managed by the VPN |
| **Overlay network** | A virtual network built on top of an existing one; addresses in the overlay are independent of the underlying network |
| **IPsec** | A suite of IETF protocols for encrypting and authenticating IP traffic at the network layer |
| **WireGuard** | A modern VPN protocol using Curve25519 key exchange and ChaCha20 encryption; in the Linux kernel since 5.6 |
| **OpenVPN** | An older but widely-used TLS-based VPN; runs entirely in userspace |
| **Tailscale** | A commercial zero-trust overlay built on WireGuard with a managed control plane |
| **NAT traversal** | Techniques (STUN/TURN, hole punching) to make two machines behind NAT reach each other directly |

### 4.4 IPsec

IPsec (Internet Protocol Security) is a suite of protocols that operate at the IP layer:

- **AH (Authentication Header):** authenticates the packet but does not encrypt it.
- **ESP (Encapsulating Security Payload):** encrypts and authenticates the payload. This is what you use in practice.
- **IKE (Internet Key Exchange):** negotiates keys and security associations. Modern deployments use IKEv2.

IPsec can operate in two modes:
- **Transport mode:** protects only the payload; original IP headers are unchanged. Used for host-to-host protection.
- **Tunnel mode:** wraps the entire original IP packet in a new one. Used for site-to-site VPNs.

IPsec is the standard for site-to-site connectivity between routers, cloud providers and on-premises equipment. AWS VPN, Azure VPN Gateway and GCP VPN all support IPsec. Its complexity (IKEv2 negotiation, security association databases) makes it hard to configure manually but it is the most interoperable option.

### 4.5 OpenVPN

OpenVPN runs in userspace and uses TLS for key exchange and encryption. It supports both TCP and UDP transports. Configuration is flexible but verbose — a typical production config file is 50+ lines.

OpenVPN has been the standard remote-access VPN for a decade. Its main limitation is performance: running in userspace means every packet crosses the kernel-userspace boundary twice.

### 4.6 WireGuard

WireGuard is a newer VPN protocol added to the Linux kernel in version 5.6 (2020). It is simpler, faster and uses modern cryptography:

- **Key exchange:** Noise protocol framework with Curve25519 ECDH.
- **Encryption:** ChaCha20-Poly1305.
- **Authentication:** public-key — same model as SSH. Each peer has a key pair.

WireGuard configuration is minimal: each peer has a public key, an allowed set of IP addresses, and optionally an endpoint. There is no negotiation protocol; connections just work when both peers have each other's keys.

**WireGuard is stateless by design.** It does not send keepalives unless configured to. If a client's IP changes (mobile roaming), the tunnel re-establishes automatically.

### 4.7 Zero-trust overlays (Tailscale, Netbird)

Traditional VPNs grant access to an entire network once you are connected. Zero-trust overlays change this: every connection is authenticated and authorised individually, regardless of which network the client is on.

Tailscale wraps WireGuard with:
- A central coordination server (the Tailscale control plane) that handles key distribution and NAT traversal.
- ACLs that say which device may reach which other device or service.
- A `100.64.0.0/10` address space (Tailscale calls this "Tailnet") shared across all devices in an account.

From a networking perspective, a Tailscale device has a virtual interface (`tailscale0`) with a stable IP in the `100.64.x.x` range. Packets to other Tailscale devices travel as direct WireGuard UDP packets when possible, or through Tailscale's DERP relay servers when NAT prevents a direct path.

## 5. Architecture and working principles

```mermaid
%% C04-D19 Site-to-site VPN encapsulation
flowchart LR
    subgraph SITE["Site-to-Site IPsec VPN"]
        OFF([Office\n192.168.1.0/24]) -->|"Encrypted IPsec tunnel"| GW([VPN gateway\npublic IP]) 
        GW -->|"Internet"| GW2([VPN gateway\npublic IP])
        GW2 --> DC([Data centre\n10.0.0.0/8])
    end

    subgraph REMOTE["Remote Access VPN (WireGuard)"]
        LAP([Laptop\n100.64.0.2]) -->|"WireGuard UDP tunnel"| SRV([WireGuard server\npublic IP])
        SRV -->|"Routes to"| PRIV([Private cloud\n10.10.0.0/16])
        LAP -.->|"Sees as local subnet"| PRIV
    end

    subgraph MESH["Zero-Trust Mesh (Tailscale/WireGuard)"]
        N1([Node A\n100.64.1.1]) -->|"Direct P2P WireGuard"| N2([Node B\n100.64.1.2])
        N1 -->|"Direct P2P WireGuard"| N3([Node C\n100.64.1.3])
        N2 -->|"Via relay DERP"| N3
        COORD([Coordination\nserver]) -. "Key distribution" .-> N1
    end
```

*Figure C04-D19: Three VPN topologies. Top: site-to-site IPsec with gateways at each end. Middle: WireGuard remote-access VPN with a central server. Bottom: a mesh overlay where nodes connect directly when possible and fall back to relay servers.*

**Flow explanation:**
1. **Site-to-site:** both offices have a VPN gateway with a public IP. When traffic from `192.168.1.0/24` needs to reach `10.0.0.0/8`, the gateway encapsulates it in an IPsec/ESP packet addressed to the remote gateway. The remote gateway decapsulates and delivers.
2. **Remote access:** the developer's laptop runs a WireGuard client. The client sends encrypted UDP packets to the WireGuard server's public IP. The server decapsulates and routes the traffic to the private cloud subnet.
3. **Mesh:** each node has the public keys of other nodes and their allowed IP ranges. Direct UDP connections are established. If NAT prevents directness, a relay is used. A coordination server distributes public keys but never sees the data.

## 6. Real-world engineering examples

**Scenario 1 — Developer access to Brewbase staging:**
The staging environment runs in a private cloud VPC (10.10.0.0/16). Developers install a WireGuard client on their laptops. The VPN server in the VPC routes traffic from connected clients to the private subnet. A developer can now run `curl http://10.10.1.50:3000/api/health` from her laptop as though she were inside the VPC.

**Scenario 2 — Office to cloud database sync:**
The Brewbase office has a PostgreSQL read replica for local analytics. An IPsec site-to-site tunnel between the office router and the cloud VPN gateway means the replica can reach the production PostgreSQL instance at `10.0.1.10:5432` without the traffic crossing the public internet.

**Scenario 3 — Mesh for distributed testing:**
The Brewbase QA engineer needs her laptop, three cloud VMs and a CI runner to all see each other. She sets up Tailscale on all five. Each gets a `100.64.x.x` address. She writes test scripts using these stable addresses. The underlying topology (home NAT, different cloud regions) is invisible to the tests.

## 7. Technical demonstration

### 7.1 Install WireGuard

On Ubuntu 24.04:
```bash
sudo apt-get install -y wireguard
```

WireGuard is now part of the kernel; this installs the `wg` and `wg-quick` userspace tools.

### 7.2 Generate a key pair

```bash
wg genkey | tee /tmp/wg-private.key | wg pubkey > /tmp/wg-public.key
cat /tmp/wg-private.key
cat /tmp/wg-public.key
```

Each node needs its own key pair. The public key is shared with peers; the private key never leaves the machine.

### 7.3 Minimal WireGuard configuration

**Server (`/etc/wireguard/wg0.conf`):**
```ini
[Interface]
Address = 10.200.0.1/24
ListenPort = 51820
PrivateKey = <server-private-key>

[Peer]
PublicKey = <client-public-key>
AllowedIPs = 10.200.0.2/32
```

**Client:**
```ini
[Interface]
Address = 10.200.0.2/32
PrivateKey = <client-private-key>

[Peer]
PublicKey = <server-public-key>
Endpoint = <server-public-ip>:51820
AllowedIPs = 10.200.0.0/24
PersistentKeepalive = 25
```

### 7.4 Bring up the tunnel

```bash
# On server
sudo wg-quick up wg0

# Check status
sudo wg show

# On client
sudo wg-quick up wg0

# Test
ping 10.200.0.1
```

Expected `wg show` output on the server after a client connects:
```text
interface: wg0
  public key: <server-public-key>
  private key: (hidden)
  listening port: 51820

peer: <client-public-key>
  endpoint: <client-ip>:49231
  allowed ips: 10.200.0.2/32
  latest handshake: 5 seconds ago
  transfer: 1.23 KiB received, 456 B sent
```

## 8. Hands-on lab

**Lab C04-LAB17 — WireGuard peer-to-peer tunnel**

See `labs/LAB17_WireGuard_Peer_To_Peer_Tunnel/README.md` for the full lab guide.

**Summary of tasks:**
1. Install WireGuard on two machines (or use two network namespaces on one machine).
2. Generate key pairs for both peers.
3. Write configuration files and bring up the `wg0` interface.
4. Verify connectivity: `ping` and `iperf3` across the tunnel.
5. Add a firewall rule that blocks direct connections between the two machines but allows the WireGuard UDP port — confirm that traffic still flows through the tunnel.
6. Examine `wg show` output and explain each field.

## 9. Common mistakes and troubleshooting

| Symptom | Cause | Fix |
|---------|-------|-----|
| `ping` across tunnel fails | Firewall blocking WireGuard UDP port (51820) | `sudo ufw allow 51820/udp` on the server |
| Tunnel comes up but no traffic | AllowedIPs misconfigured — not covering the destination | Check both sides have matching AllowedIPs ranges |
| `wg show` shows no handshake | Endpoint IP wrong, or port unreachable | Verify with `nc -u -z <ip> 51820` or `tcpdump port 51820` |
| Routing loop | Default route pointed at wg0 and no split tunnel | Use specific AllowedIPs instead of `0.0.0.0/0` unless you intend full-tunnel |
| Cannot reach LAN behind server | IP forwarding not enabled on server | `sudo sysctl -w net.ipv4.ip_forward=1` |

## 10. Best practices

1. **Store private keys securely.** Use file permissions `600`; never log or export them.
2. **Use split tunnelling.** Only route traffic that needs the VPN through the tunnel; allow direct internet access for everything else.
3. **Set `PersistentKeepalive` on mobile clients.** Mobile devices lose the connection when the network changes; keepalives help re-establish quickly.
4. **Enable IP forwarding on routers.** A WireGuard server acting as a gateway needs `net.ipv4.ip_forward=1` in `/etc/sysctl.conf`.
5. **Use `wg-quick` or `systemd-networkd` to manage interfaces** rather than raw `ip` commands; they handle routing and DNS automatically.
6. **Rotate keys periodically.** WireGuard supports preshared keys (an extra layer) for post-quantum resistance.
7. **Monitor tunnel health.** Check `latest handshake` in `wg show`; a handshake older than a few minutes means connectivity has been lost.
8. **Document your AllowedIPs.** The `AllowedIPs` list is both a routing table and an access-control list; keep it explicit.

## 11. Knowledge check

1. What does a VPN do to a packet before sending it across the internet?
   - a) Compresses it
   - b) *Encapsulates it inside another packet and encrypts the payload*
   - c) Fragments it into smaller packets
   - d) Strips the IP header and replaces it with a MAC address

2. Which VPN topology is best for connecting two permanent office locations?
   - a) Remote access
   - b) Mesh
   - c) *Site-to-site*
   - d) Reverse proxy

3. WireGuard uses which key exchange algorithm?
   - a) RSA-2048
   - b) DH group 14
   - c) *Curve25519 (Noise protocol framework)*
   - d) AES-256

4. In a WireGuard configuration, what does `AllowedIPs` control?
   - a) Which DNS servers the peer uses
   - b) Which ports are allowed through the firewall
   - c) *Which destination IP ranges are routed through the tunnel to this peer, and which source IPs this peer is allowed to send*
   - d) Which users are allowed to bring up the interface

5. A WireGuard client is behind NAT with no public IP. How can it receive incoming packets from the server?
   - a) It cannot — WireGuard requires a public IP on both ends
   - b) The server uses STUN to find the client's NAT address
   - c) *The client initiates the connection; the server records the client's public IP from the arriving packet and sends traffic back to it*
   - d) The client uses a different port (443) to bypass NAT

6. What is the main architectural difference between a traditional VPN and a zero-trust overlay like Tailscale?
   - a) Zero-trust uses TCP instead of UDP
   - b) *Traditional VPNs grant network-wide access once connected; zero-trust overlays authenticate and authorise every individual connection*
   - c) Zero-trust overlays do not use encryption
   - d) Traditional VPNs are always faster

7. Which protocol is the IETF standard for site-to-site VPNs between routers and cloud providers?
   - a) *IPsec with IKEv2*
   - b) WireGuard
   - c) OpenVPN
   - d) L2TP

8. You run `sudo wg show` and see `latest handshake: 3 minutes, 41 seconds ago`. The ping to the peer is now failing. What should you check first?
   - a) Regenerate the key pair
   - b) Reboot both machines
   - c) *Check whether the peer's endpoint IP has changed and whether the WireGuard UDP port is reachable*
   - d) Increase the MTU on the WireGuard interface

## 12. Practical assignment

**Task:** Connect the Brewbase staging environment to a developer laptop.

Simulate the scenario with two machines (or two network namespaces):
1. Machine A represents the cloud VPN gateway (the "server"). It has a public IP (or loopback for the lab).
2. Machine B represents the developer's laptop (the "client").

Steps:
1. Install WireGuard on both machines.
2. Generate key pairs; exchange public keys.
3. Configure `wg0` on both machines with the topology from section 7.3.
4. Bring up both tunnels.
5. From Machine B, ping Machine A's tunnel address (`10.200.0.1`).
6. Run `iperf3 -s` on Machine A and `iperf3 -c 10.200.0.1` on Machine B; record the throughput.
7. Add a second peer entry to Machine A's config for a third "machine" (you can use a different IP alias). Document the config change needed.

**Acceptance criteria:**
- `ping 10.200.0.1` from Machine B succeeds.
- `iperf3` reports throughput.
- `sudo wg show` on both machines shows a recent handshake and traffic transferred.
- You can explain what each line in the config does.

## 13. Lesson summary

A VPN creates a virtual encrypted tunnel between machines, making distant networks appear local. Three common topologies serve different needs: site-to-site for permanent office-to-cloud connections, remote access for individual developers, and mesh for flat any-to-any connectivity.

WireGuard has become the preferred implementation for new deployments: it uses modern cryptography (Curve25519, ChaCha20), is in the Linux kernel, and is configured with just a handful of lines. IPsec remains the standard for compatibility with cloud provider VPN gateways. OpenVPN is widely used but being replaced by WireGuard for performance reasons.

Zero-trust overlays (Tailscale, Netbird) build on WireGuard to solve the key distribution and NAT-traversal problems, adding per-connection access control rather than network-level trust.

## 14. Further learning

- **WireGuard whitepaper:** `wireguard.com/papers/wireguard.pdf` — the original technical paper; readable and precise.
- **IPsec in Action (Linux Foundation):** covers IKEv2 and site-to-site configuration with strongSwan.
- **Tailscale documentation:** `tailscale.com/kb/` — practical guides for the most common overlay use cases.
- **RFC 4301:** the IPsec architecture document, for authoritative protocol-level detail.
