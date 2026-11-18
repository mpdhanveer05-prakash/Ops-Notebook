# C04-LAB13 DHCP server, client and reservation

> Lesson: [C04-L13 DHCP and automatic configuration](../../lessons/L13_DHCP_And_Automatic_Configuration.md) · Tier: `local` · Cost: free · About 25 minutes · Status: draft

## Objective

Run a dnsmasq DHCP server in a network namespace. Run dhclient in a client namespace. Watch the DORA exchange with tcpdump. Add a reservation by MAC address and confirm the client always gets the reserved IP.

## Prerequisites

- C04-L13 sections 4.1–4.4.
- `dnsmasq` and `isc-dhcp-client` installed: `sudo apt-get install -y dnsmasq isc-dhcp-client`.

## Steps

### Step 1: set up namespaces and veth

```bash
sudo ip netns add srv
sudo ip netns add client
sudo ip link add veth-srv type veth peer name veth-cli
sudo ip link set veth-srv netns srv
sudo ip link set veth-cli netns client

# Give server a static IP (DHCP server needs one)
sudo ip netns exec srv ip addr add 10.99.10.1/24 dev veth-srv
sudo ip netns exec srv ip link set veth-srv up
sudo ip netns exec srv ip link set lo up
sudo ip netns exec client ip link set veth-cli up
sudo ip netns exec client ip link set lo up
```

### Step 2: write dnsmasq config

```bash
sudo tee /tmp/lab13-dnsmasq.conf <<'EOF'
interface=veth-srv
bind-interfaces
dhcp-range=10.99.10.100,10.99.10.200,255.255.255.0,1h
dhcp-option=3,10.99.10.1
dhcp-option=6,10.99.10.1
log-dhcp
no-daemon
EOF
```

### Step 3: start tcpdump on the server namespace

```bash
sudo ip netns exec srv tcpdump -i veth-srv port 67 or port 68 -n &
```

### Step 4: start dnsmasq in the server namespace

```bash
sudo ip netns exec srv dnsmasq --conf-file=/tmp/lab13-dnsmasq.conf &
```

### Step 5: run dhclient in the client namespace

```bash
sudo ip netns exec client dhclient -v veth-cli
```

You should see the DORA exchange in the tcpdump output. After dhclient completes:

```bash
sudo ip netns exec client ip addr show veth-cli
# Should show an IP in 10.99.10.100-200/24
```

### Step 6: get the client's MAC address

```bash
sudo ip netns exec client ip link show veth-cli | grep link/ether
# Example: link/ether 1a:2b:3c:4d:5e:6f
```

### Step 7: add a reservation for the client

Stop dnsmasq, add a reservation, restart:

```bash
sudo pkill dnsmasq

CLIENT_MAC=$(sudo ip netns exec client ip link show veth-cli | awk '/link\/ether/{print $2}')
sudo tee -a /tmp/lab13-dnsmasq.conf <<EOF
dhcp-host=${CLIENT_MAC},till-01,10.99.10.21
EOF

sudo ip netns exec srv dnsmasq --conf-file=/tmp/lab13-dnsmasq.conf &
```

### Step 8: release and re-acquire

```bash
sudo ip netns exec client dhclient -r veth-cli
sudo ip netns exec client dhclient -v veth-cli

sudo ip netns exec client ip addr show veth-cli
# Should now show 10.99.10.21 (the reserved IP)
```

### Step 9: clean up

```bash
sudo pkill dnsmasq
sudo pkill tcpdump
sudo ip netns del srv client
sudo rm /tmp/lab13-dnsmasq.conf
```

## Validation

1. tcpdump captures all four DORA messages (DISCOVER, OFFER, REQUEST, ACK).
2. Without reservation, client gets an address from the pool (100–200).
3. After adding the reservation, client consistently gets `10.99.10.21`.
