# C04-LAB10 The data centre cannot be reached from Shop 2

> Lesson: [C04-L10 Firewalls and packet filtering](../../lessons/L10_Firewalls_And_Packet_Filtering.md) · Tier: `local-vm` · Cost: free · About 30 minutes · Status: draft

## Objective

A broken network scenario: Shop 2 cannot reach the data centre. Three faults have been introduced — a missing return route, a disabled IP forwarding setting, and a firewall rule — that together prevent connectivity. Find and fix all three.

## Scenario

Brewbase's monitoring alerts: Shop 2 tills cannot POST to the orders API in the data centre. SSH to the shop router from head office also fails. The on-call engineer must diagnose and fix without rebooting any device.

## Setup (for the instructor / automated environment)

```bash
# This setup script creates the broken environment.
# Run it, then give the student access to the "shop-router" namespace.

sudo ip netns add shop2
sudo ip netns add datacenter
sudo ip netns add shop-router

sudo ip link add veth-s2 type veth peer name veth-s2-r
sudo ip link add veth-dc type veth peer name veth-dc-r

sudo ip link set veth-s2 netns shop2
sudo ip link set veth-s2-r netns shop-router
sudo ip link set veth-dc netns datacenter
sudo ip link set veth-dc-r netns shop-router

sudo ip netns exec shop2       ip addr add 10.2.0.5/24 dev veth-s2
sudo ip netns exec shop-router ip addr add 10.2.0.1/24 dev veth-s2-r
sudo ip netns exec shop-router ip addr add 10.1.0.1/24 dev veth-dc-r
sudo ip netns exec datacenter  ip addr add 10.1.0.10/24 dev veth-dc

for ns in shop2 shop-router datacenter; do sudo ip netns exec $ns ip link set lo up; done
sudo ip netns exec shop2       ip link set veth-s2 up
sudo ip netns exec shop-router ip link set veth-s2-r up
sudo ip netns exec shop-router ip link set veth-dc-r up
sudo ip netns exec datacenter  ip link set veth-dc up

sudo ip netns exec shop2 ip route add default via 10.2.0.1

# FAULT 1: no return route in datacenter
# (intentionally not adding: sudo ip netns exec datacenter ip route add 10.2.0.0/24 via 10.1.0.1)

# FAULT 2: IP forwarding disabled on router
sudo ip netns exec shop-router sysctl -w net.ipv4.ip_forward=0

# FAULT 3: firewall on datacenter drops everything
sudo ip netns exec datacenter nft add table inet filter
sudo ip netns exec datacenter nft add chain inet filter input '{ type filter hook input priority 0; policy drop; }'
# (intentionally not adding accept rules)
```

## Diagnosis steps (for the student)

Work through these in order using the layered troubleshooting method from C04-L23:

```bash
# 1. Can shop2 ping the router?
sudo ip netns exec shop2 ping -c 2 10.2.0.1

# 2. Can shop2 reach the datacenter at all?
sudo ip netns exec shop2 ping -c 2 10.1.0.10

# 3. Does the router forward packets?
sudo ip netns exec shop-router sysctl net.ipv4.ip_forward

# 4. Does the datacenter have a route back to shop2?
sudo ip netns exec datacenter ip route show

# 5. Does the datacenter firewall allow traffic?
sudo ip netns exec datacenter nft list ruleset
```

## Fix

```bash
# Fix 1: enable IP forwarding on the router
sudo ip netns exec shop-router sysctl -w net.ipv4.ip_forward=1

# Fix 2: add return route in datacenter
sudo ip netns exec datacenter ip route add 10.2.0.0/24 via 10.1.0.1

# Fix 3: add firewall rules to allow HTTPS and established traffic
sudo ip netns exec datacenter nft add rule inet filter input ct state established,related accept
sudo ip netns exec datacenter nft add rule inet filter input tcp dport 443 accept
sudo ip netns exec datacenter nft add rule inet filter input iif lo accept
```

## Validation

```bash
sudo ip netns exec shop2 ping -c 3 10.1.0.10
# 3 packets transmitted, 3 received
```

## Cleanup

```bash
sudo ip netns del shop2 shop-router datacenter
```
