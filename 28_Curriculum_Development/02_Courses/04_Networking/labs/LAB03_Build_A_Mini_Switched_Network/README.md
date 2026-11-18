# C04-LAB03 Build a mini switched network

> Lesson: [C04-L03 Ethernet, MAC addresses, switching and ARP](../../lessons/L03_Ethernet_MAC_Addresses_Switching_And_ARP.md) · Tier: `local` · Cost: free · About 20 minutes · Status: draft

## Objective

Create two Linux network namespaces connected through a Linux bridge (acting as a software switch). Flush ARP caches, capture the ARP exchange with `tcpdump`, and confirm that the bridge MAC table updates after each ping.

## Environment and cost

The course VM (`ubu1`) running Ubuntu 24.04. Requires `iproute2` (pre-installed) and `bridge-utils` (`sudo apt-get install -y bridge-utils`). Free; no internet access required.

## Prerequisites

- C04-L03 sections 4.3–4.5 (MAC addresses, switch operation, ARP).
- C04-L02: how to open a terminal on the course VM.

## Tools

| Tool | Command | Notes |
|---|---|---|
| iproute2 | `ip`, `bridge` | Pre-installed on Ubuntu 24.04 |
| bridge-utils | `brctl` | `sudo apt-get install -y bridge-utils` |
| tcpdump | `tcpdump` | `sudo apt-get install -y tcpdump` |

## Steps

### Step 1: create the bridge and namespaces

```bash
# Create a bridge (software switch)
sudo ip link add br0 type bridge
sudo ip link set br0 up

# Create two network namespaces (isolated hosts)
sudo ip netns add host1
sudo ip netns add host2

# Create veth pairs and connect to bridge
sudo ip link add veth1 type veth peer name veth1-br
sudo ip link add veth2 type veth peer name veth2-br

sudo ip link set veth1 netns host1
sudo ip link set veth2 netns host2
sudo ip link set veth1-br master br0
sudo ip link set veth2-br master br0

sudo ip link set veth1-br up
sudo ip link set veth2-br up

# Assign IPs inside each namespace
sudo ip netns exec host1 ip link set veth1 up
sudo ip netns exec host2 ip link set veth2 up
sudo ip netns exec host1 ip addr add 10.99.0.1/24 dev veth1
sudo ip netns exec host2 ip addr add 10.99.0.2/24 dev veth2
```

### Step 2: check the bridge MAC table (empty)

```bash
bridge fdb show dev br0
```

You should see only permanent entries (the bridge's own MACs) — no dynamically learned entries yet.

### Step 3: start a tcpdump on the bridge

```bash
sudo tcpdump -i br0 arp -n &
```

### Step 4: ping from host1 to host2

```bash
sudo ip netns exec host1 ping -c 1 10.99.0.2
```

Expected tcpdump output:
```
ARP, Request who-has 10.99.0.2 tell 10.99.0.1, length 28
ARP, Reply 10.99.0.2 is-at <MAC-of-veth2>, length 28
```

### Step 5: check the MAC table again

```bash
bridge fdb show dev br0
```

Both `veth1` and `veth2` MAC addresses should now appear as dynamically learned entries (without `permanent`).

### Step 6: check ARP caches inside namespaces

```bash
sudo ip netns exec host1 ip neigh show
# 10.99.0.2 dev veth1 lladdr <MAC> REACHABLE
sudo ip netns exec host2 ip neigh show
# 10.99.0.1 dev veth2 lladdr <MAC> REACHABLE
```

### Step 7: flush and repeat

```bash
# Flush ARP in host1
sudo ip netns exec host1 ip neigh flush all

# Stop old tcpdump, start fresh
sudo pkill tcpdump
sudo tcpdump -i br0 arp -n &

# Ping again — ARP re-runs
sudo ip netns exec host1 ping -c 1 10.99.0.2
```

Confirm you see ARP again (cache was empty).

## Validation

1. `bridge fdb show dev br0` shows dynamically learned MACs for `veth1-br` and `veth2-br`.
2. `ip neigh show` inside each namespace shows the other namespace's IP→MAC mapping.
3. tcpdump captured ARP request and reply on each fresh ping after a flush.

## Cleanup

```bash
sudo ip netns del host1
sudo ip netns del host2
sudo ip link del br0
sudo pkill tcpdump 2>/dev/null
```

## Troubleshooting

| Symptom | Fix |
|---|---|
| `RTNETLINK answers: File exists` | Interface already exists; run cleanup first |
| ping fails after setup | Check both veth ends are `up` with `ip link show`; check IPs with `ip addr show` inside each netns |
| No ARP in tcpdump | Check you are capturing on `br0` not `eth0`; verify bridge has both veth-br ports as members |
