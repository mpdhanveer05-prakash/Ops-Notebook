# LAB02: Configure Interfaces and Build a Namespace Network

**Lab ID:** C04-LAB02  
**Lesson:** C04-L02 — The lab network and configuring interfaces on Linux and Windows  
**Duration:** ~60 minutes  
**Environment:** Ubuntu Server 24.04 VM (ubu1) with iproute2 and netplan  
**Cost:** Free

---

## Overview

This lab gives you hands-on practice with the two skills that underpin every later C04 lab:

1. **Reading and changing network settings on Linux** — using `ip`, `ss`, `resolvectl` and `netplan`.
2. **Building a two-node virtual network** — by creating two network namespaces connected with a veth pair.

By the end you will have a minimal "pair" topology — two namespaces, one virtual cable, one ping — built entirely from scratch so you know exactly what the course's `netlab pair` shortcut does.

---

## Prerequisites

- Ubuntu Server 24.04 LTS VM (`ubu1`) with at least 2 vCPU and 4 GB RAM.
- `iproute2` installed: `ip --version` should show version 6.x.
- Snapshot the VM before starting: a misconfigured netplan file can lock you out of the network.
- Installed packages: `sudo apt-get install -y iproute2 iputils-ping netcat-openbsd tcpdump`

---

## Part 1: Inspect and Configure Interfaces (Temporary)

### 1.1 Inspect the current interfaces

```bash
ip -br link         # brief list of interfaces and states
ip -br addr         # brief list with addresses
ip route            # routing table
ip route show default  # just the default route
resolvectl status   # DNS resolver
ss -tulnp           # listening sockets
```

Write down:
- The name of the second Ethernet interface (not `lo`, not the NAT adapter).
- The IP address currently assigned to it (may be a DHCP address or nothing).
- The default gateway address.

### 1.2 Assign a temporary address

Replace `enp0s8` with your second interface name:

```bash
sudo ip addr add 10.100.0.10/24 dev enp0s8
sudo ip -br addr show dev enp0s8   # confirm
```

This address will disappear on reboot or if `ip addr flush dev enp0s8` is run.

### 1.3 Add and remove a temporary route

```bash
sudo ip route add 192.0.2.0/24 via 10.100.0.1
ip route
sudo ip route del 192.0.2.0/24   # remove it again
```

---

## Part 2: Persistent Configuration with Netplan

### 2.1 Write the netplan file

Create `/etc/netplan/60-lab.yaml`:

```bash
sudo tee /etc/netplan/60-lab.yaml > /dev/null <<'EOF'
network:
  version: 2
  ethernets:
    enp0s8:
      dhcp4: false
      addresses:
        - 10.100.0.10/24
EOF
```

Replace `enp0s8` with your actual second interface name.

### 2.2 Validate and apply

```bash
sudo netplan generate   # validates YAML; exits silently on success
sudo netplan apply
ip -br addr show dev enp0s8   # confirm address is present
```

### 2.3 Verify persistence

Simulate a reboot by flushing the runtime state and re-applying netplan:

```bash
sudo ip addr flush dev enp0s8
ip -br addr show dev enp0s8   # address gone
sudo netplan apply
ip -br addr show dev enp0s8   # address back
```

---

## Part 3: Network Namespaces and veth Pairs

### 3.1 Create two namespaces

```bash
sudo ip netns add h1
sudo ip netns add h2
ip netns list   # verify: h1 and h2
```

### 3.2 Create a veth pair

```bash
sudo ip link add veth-h1 type veth peer name veth-h2
ip -br link | grep veth   # both ends in host namespace, state DOWN
```

### 3.3 Move each end into its namespace

```bash
sudo ip link set veth-h1 netns h1
sudo ip link set veth-h2 netns h2
ip -br link | grep veth   # both ends have disappeared from the host
```

### 3.4 Bring up and address the interfaces

```bash
# Inside h1
sudo ip -n h1 link set veth-h1 up
sudo ip -n h1 addr add 10.100.1.1/30 dev veth-h1
sudo ip -n h1 link set lo up

# Inside h2
sudo ip -n h2 link set veth-h2 up
sudo ip -n h2 addr add 10.100.1.2/30 dev veth-h2
sudo ip -n h2 link set lo up
```

### 3.5 Verify connectivity

```bash
# Ping from h1 to h2
sudo ip netns exec h1 ping -c3 10.100.1.2

# Ping from h2 to h1
sudo ip netns exec h2 ping -c3 10.100.1.1
```

Both pings should succeed with sub-millisecond latency.

---

## Validation

The check script verifies:

```bash
bash check.sh
```

Manual verification steps (if running the check script is not possible):

```bash
# 1. Both namespaces exist
ip netns list | grep -E 'h1|h2'

# 2. Each namespace has the correct address
sudo ip -n h1 addr show | grep '10.100.1.1/30'
sudo ip -n h2 addr show | grep '10.100.1.2/30'

# 3. Cross-namespace ping works
sudo ip netns exec h1 ping -c1 -W1 10.100.1.2 && echo "PASS h1->h2" || echo "FAIL h1->h2"
sudo ip netns exec h2 ping -c1 -W1 10.100.1.1 && echo "PASS h2->h1" || echo "FAIL h2->h1"

# 4. Netplan file is valid
sudo netplan generate && echo "PASS netplan syntax" || echo "FAIL netplan syntax"

# 5. The second interface has 10.100.0.10/24
ip -br addr show dev enp0s8 | grep -q '10.100.0.10/24' && echo "PASS enp0s8 addr" || echo "FAIL enp0s8 addr"
```

---

## Cleanup

```bash
# Remove namespaces (also removes the veth interfaces inside them)
sudo ip netns del h1
sudo ip netns del h2

# Remove netplan file and reset the interface
sudo rm -f /etc/netplan/60-lab.yaml
sudo netplan apply
```

---

## Hints and Solution

- Hints: [`../../../exercises/L02_hints.md`](../../../exercises/L02_hints.md)
- Reference solution: [`../../../exercises/L02_solution.md`](../../../exercises/L02_solution.md)
- Full answers to the knowledge check: [`../../../exercises/L02_answers.md`](../../../exercises/L02_answers.md)
