# L17 Knowledge Check — Answers

## Question 1
**Correct answer: B**
A VPN encapsulates the original packet inside a new outer packet (so the VPN server is the destination, not the original target) and encrypts the original packet's payload. The outer packet looks like normal internet traffic; the inner packet is hidden and protected.

## Question 2
**Correct answer: C**
Site-to-site topology is designed for connecting two permanent network locations. Each location has a VPN gateway; the tunnel stays up permanently. Remote access is for individual clients; mesh is for flat peer-to-peer connectivity.

## Question 3
**Correct answer: C**
WireGuard uses the Noise protocol framework with Curve25519 for Elliptic Curve Diffie-Hellman key exchange. This is a modern, fast, well-audited choice. RSA and legacy DH groups are found in IPsec and OpenVPN; AES is an encryption cipher, not a key exchange algorithm.

## Question 4
**Correct answer: C**
`AllowedIPs` serves a dual purpose. On the client side it is a routing decision — traffic to these IPs is sent through the tunnel. On the server side it is an access-control decision — packets arriving from this peer are only accepted if their source IP is within `AllowedIPs`. This prevents IP spoofing through the tunnel.

## Question 5
**Correct answer: C**
WireGuard is a "silent" protocol — the server does not send anything until it has received a valid packet from the peer. The client behind NAT initiates the connection; the server records the source IP:port from the first valid packet and uses that as the client's endpoint. NAT traversal works because the client's NAT router keeps the mapping open after the outgoing packet.

## Question 6
**Correct answer: B**
The fundamental difference is granularity of access. A traditional VPN puts you "inside" the network; once connected, you can typically reach any host on that network. Zero-trust overlays authenticate every connection individually using cryptographic identities (device keys) and enforce per-destination access policies.

## Question 7
**Correct answer: A**
IPsec with IKEv2 is the IETF standard and is what cloud providers (AWS, Azure, GCP) implement for their VPN gateway products. WireGuard and OpenVPN are not supported as VPN termination options on major cloud provider VPN gateways. L2TP is an older layer-2 tunnelling protocol usually paired with IPsec.

## Question 8
**Correct answer: C**
A stale handshake combined with a failing ping most likely means the peer has changed its IP address (roaming, DHCP change, restart) or the UDP port is now blocked. WireGuard will re-establish a handshake automatically when the peer sends a packet. If the peer's endpoint in the config is static and the peer is now at a different IP, the config needs updating. If the port is blocked, the firewall rules need investigation.
