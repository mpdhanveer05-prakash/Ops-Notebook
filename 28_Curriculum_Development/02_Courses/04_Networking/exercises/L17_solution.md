# L17 Practical Assignment — Reference Solution

## Full configuration

### Machine A (server)

```bash
# Generate keys
wg genkey | sudo tee /etc/wireguard/server.key | wg pubkey | sudo tee /etc/wireguard/server.pub
sudo chmod 600 /etc/wireguard/server.key

# /etc/wireguard/wg0.conf
sudo tee /etc/wireguard/wg0.conf <<'EOF'
[Interface]
Address = 10.200.0.1/24
ListenPort = 51820
PrivateKey = <contents of /etc/wireguard/server.key>

[Peer]
# Machine B
PublicKey = <Machine B public key>
AllowedIPs = 10.200.0.2/32
EOF

sudo chmod 600 /etc/wireguard/wg0.conf
sudo wg-quick up wg0
```

### Machine B (client)

```bash
wg genkey | sudo tee /etc/wireguard/client.key | wg pubkey | sudo tee /etc/wireguard/client.pub
sudo chmod 600 /etc/wireguard/client.key

sudo tee /etc/wireguard/wg0.conf <<'EOF'
[Interface]
Address = 10.200.0.2/32
PrivateKey = <contents of /etc/wireguard/client.key>

[Peer]
PublicKey = <Machine A public key>
Endpoint = <Machine A IP>:51820
AllowedIPs = 10.200.0.0/24
PersistentKeepalive = 25
EOF

sudo chmod 600 /etc/wireguard/wg0.conf
sudo wg-quick up wg0
```

## Testing

```bash
# From Machine B:
ping -c 4 10.200.0.1

# iperf3:
# Machine A:
iperf3 -s
# Machine B:
iperf3 -c 10.200.0.1
```

## Adding a third peer

On Machine A's `wg0.conf`, add:

```ini
[Peer]
# Machine C
PublicKey = <Machine C public key>
AllowedIPs = 10.200.0.3/32
```

Apply without taking the tunnel down:
```bash
sudo wg addconf wg0 <(wg-quick strip /etc/wireguard/wg0.conf)
# Or simply:
sudo wg-quick down wg0 && sudo wg-quick up wg0
```

## Marking notes

| Criterion | Check |
|-----------|-------|
| Tunnel addresses ping | `ping -c 4 10.200.0.1` from Machine B succeeds |
| iperf3 runs | Throughput reported (should be near line speed minus encryption overhead) |
| `wg show` shows handshake | `latest handshake:` within last few minutes |
| Config documented | Student can explain each line |
| Third peer entry added | Config has second `[Peer]` block |
