# LAB17 — WireGuard Peer-to-Peer Tunnel

**Course:** C04 Networking  
**Lesson:** C04-L17  
**Duration:** 60 minutes  
**Platform:** Two Ubuntu 24.04 VMs, or two network namespaces on one machine

## Overview

You will build a WireGuard VPN tunnel between two machines, verify traffic flows through it, and test that the tunnel is encrypted. The setup mirrors how a Brewbase developer would connect a laptop to a private staging environment.

## Setup options

**Option A — Two VMs:** Use `ubu1` and a second VM (create one following the C04-L02 lab).

**Option B — Two network namespaces on one machine (advanced):**
```bash
sudo ip netns add peer-a
sudo ip netns add peer-b
```
This option is included in the advanced section at the end.

## Tasks

### Task 1 — Install WireGuard

On **both machines**:
```bash
sudo apt-get update && sudo apt-get install -y wireguard iperf3
```

Verify:
```bash
wg --version
```

### Task 2 — Generate key pairs

On **Machine A (server)**:
```bash
wg genkey | sudo tee /etc/wireguard/server.key | wg pubkey | sudo tee /etc/wireguard/server.pub
sudo chmod 600 /etc/wireguard/server.key
cat /etc/wireguard/server.pub
```
Save the public key — you will add it to Machine B's config.

On **Machine B (client)**:
```bash
wg genkey | sudo tee /etc/wireguard/client.key | wg pubkey | sudo tee /etc/wireguard/client.pub
sudo chmod 600 /etc/wireguard/client.key
cat /etc/wireguard/client.pub
```
Save the public key — you will add it to Machine A's config.

### Task 3 — Write configuration files

On **Machine A** (`/etc/wireguard/wg0.conf`):
```ini
[Interface]
Address = 10.200.0.1/24
ListenPort = 51820
PrivateKey = <contents of /etc/wireguard/server.key>

[Peer]
PublicKey = <Machine B public key>
AllowedIPs = 10.200.0.2/32
```

On **Machine B** (`/etc/wireguard/wg0.conf`):
```ini
[Interface]
Address = 10.200.0.2/32
PrivateKey = <contents of /etc/wireguard/client.key>

[Peer]
PublicKey = <Machine A public key>
Endpoint = <Machine A IP>:51820
AllowedIPs = 10.200.0.0/24
PersistentKeepalive = 25
```

Secure the files:
```bash
sudo chmod 600 /etc/wireguard/wg0.conf
```

### Task 4 — Bring up the tunnel

On **both machines**:
```bash
sudo wg-quick up wg0
```

Check the interface:
```bash
ip addr show wg0
sudo wg show
```

### Task 5 — Test connectivity

From Machine B:
```bash
ping -c 4 10.200.0.1
```

Expected: 4 packets transmitted, 4 received.

Run iperf3:
```bash
# On Machine A:
iperf3 -s &

# On Machine B:
iperf3 -c 10.200.0.1 -t 5
```

Record the throughput. Note that it will be lower than direct network speed due to encryption overhead.

### Task 6 — Inspect the tunnel

On Machine A, run a capture:
```bash
sudo tcpdump -i <public-interface> -n udp port 51820 -c 20 &
```

From Machine B, send a ping:
```bash
ping -c 5 10.200.0.1
```

Stop the capture. What do you see? The packets are UDP; the payload is binary (encrypted WireGuard data).

Now check the WireGuard show output:
```bash
sudo wg show
```

What is the `latest handshake` timestamp? What does `transfer` show?

### Task 7 — Make it persistent (optional)

Enable WireGuard to start on boot:
```bash
sudo systemctl enable wg-quick@wg0
sudo systemctl start wg-quick@wg0
```

## Verification checklist

- [ ] `ping -c 4 10.200.0.1` from Machine B succeeds
- [ ] `iperf3` reports throughput
- [ ] `sudo wg show` shows a recent handshake
- [ ] `tcpdump` on the public interface shows UDP port 51820 (not plaintext TCP/ICMP)

## Cleanup

```bash
sudo wg-quick down wg0
sudo systemctl disable wg-quick@wg0 2>/dev/null || true
```

## Advanced — network namespaces (Option B)

If you only have one machine, simulate two peers with network namespaces:

```bash
# Create namespaces
sudo ip netns add peer-a
sudo ip netns add peer-b

# Create a veth pair
sudo ip link add veth-a type veth peer name veth-b
sudo ip link set veth-a netns peer-a
sudo ip link set veth-b netns peer-b

# Assign IPs to the veth links
sudo ip netns exec peer-a ip addr add 192.168.100.1/30 dev veth-a
sudo ip netns exec peer-b ip addr add 192.168.100.2/30 dev veth-b
sudo ip netns exec peer-a ip link set veth-a up
sudo ip netns exec peer-b ip link set veth-b up

# From here, run the WireGuard steps inside each namespace:
# sudo ip netns exec peer-a wg-quick up /path/to/peer-a-wg0.conf
# sudo ip netns exec peer-b wg-quick up /path/to/peer-b-wg0.conf
```
