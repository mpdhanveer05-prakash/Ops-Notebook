# L17 Practical Assignment — Hints

<details>
<summary>Hint 1 — Installing WireGuard</summary>

```bash
sudo apt-get update && sudo apt-get install -y wireguard
```

Confirm:
```bash
wg --version
```
</details>

<details>
<summary>Hint 2 — Key generation (both machines)</summary>

```bash
wg genkey | tee private.key | wg pubkey > public.key
chmod 600 private.key
cat public.key  # share this with the other machine
```
</details>

<details>
<summary>Hint 3 — Configuration file location and permissions</summary>

WireGuard configs live in `/etc/wireguard/`. The filename sets the interface name:

```bash
sudo nano /etc/wireguard/wg0.conf
sudo chmod 600 /etc/wireguard/wg0.conf
```
</details>

<details>
<summary>Hint 4 — Bringing up the interface</summary>

```bash
sudo wg-quick up wg0
# Check it is up:
ip addr show wg0
sudo wg show
```

To bring it down:
```bash
sudo wg-quick down wg0
```
</details>

<details>
<summary>Hint 5 — IP forwarding on the server (if needed)</summary>

If you want to route traffic beyond the server to other hosts:
```bash
sudo sysctl -w net.ipv4.ip_forward=1
# Persist across reboots:
echo 'net.ipv4.ip_forward=1' | sudo tee -a /etc/sysctl.conf
```
</details>

<details>
<summary>Hint 6 — iperf3 install and usage</summary>

```bash
sudo apt-get install -y iperf3
# Server side:
iperf3 -s
# Client side:
iperf3 -c 10.200.0.1
```
</details>
