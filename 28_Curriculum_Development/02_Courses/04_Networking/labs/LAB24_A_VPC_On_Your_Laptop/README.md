# LAB24 — A VPC on your laptop

**Course:** C04 Networking
**Lesson:** C04-L24
**Duration:** 120 minutes
**Platform:** Ubuntu 24.04 VM

## Overview

You will build a working model of a cloud VPC using Linux network namespaces. The model has two availability zones, each with a public and a private subnet, an internet gateway, and a NAT gateway. You will add security-group-equivalent nftables rules and verify that allowed flows work and disallowed flows are blocked.

## Prerequisites

- Ubuntu 24.04 VM with root access.
- Packages: `iproute2`, `nftables`, `netcat-openbsd`, `iputils-ping`.
  ```bash
  sudo apt-get install -y iproute2 nftables netcat-openbsd iputils-ping
  ```

## Topology

```
[internet ns: 203.0.113.0/24]
        |
  [igw ns: 203.0.113.2 / 10.0.1.1 / 10.0.3.1]
        |
  ┌─────────────────────────────────────────┐
  │            VPC 10.0.0.0/16              │
  │  Zone A                   Zone B        │
  │  public: 10.0.1.0/24     public: 10.0.3.0/24  │
  │  NAT-A: 10.0.1.10        NAT-B: 10.0.3.10    │
  │  web1:  10.0.1.20        web2:  10.0.3.20    │
  │                                         │
  │  private: 10.0.2.0/24   private: 10.0.4.0/24  │
  │  app1: 10.0.2.10         app2: 10.0.4.10     │
  │  db1:  10.0.2.20         db2:  10.0.4.20     │
  └─────────────────────────────────────────┘
```

## Task 1 — Build the namespace topology (Zone A)

```bash
# Create namespaces
sudo ip netns add internet
sudo ip netns add igw
sudo ip netns add public-a
sudo ip netns add private-a

# Create veth pairs
sudo ip link add igw-ext   type veth peer name int-eth0
sudo ip link add igw-puba  type veth peer name puba-igw
sudo ip link add puba-priv type veth peer name priva-pub

# Assign to namespaces
sudo ip link set int-eth0  netns internet
sudo ip link set igw-ext   netns igw
sudo ip link set igw-puba  netns igw
sudo ip link set puba-igw  netns public-a
sudo ip link set puba-priv netns public-a
sudo ip link set priva-pub netns private-a

# Configure addresses
sudo ip netns exec internet ip addr add 203.0.113.1/24  dev int-eth0
sudo ip netns exec igw      ip addr add 203.0.113.2/24  dev igw-ext
sudo ip netns exec igw      ip addr add 10.0.1.1/24     dev igw-puba
sudo ip netns exec public-a ip addr add 10.0.1.20/24    dev puba-igw
sudo ip netns exec public-a ip addr add 10.0.2.1/24     dev puba-priv
sudo ip netns exec private-a ip addr add 10.0.2.10/24   dev priva-pub

# Bring up all interfaces
for ns in internet igw public-a private-a; do
  sudo ip netns exec $ns ip link set lo up
done
sudo ip netns exec internet ip link set int-eth0  up
sudo ip netns exec igw      ip link set igw-ext   up
sudo ip netns exec igw      ip link set igw-puba  up
sudo ip netns exec public-a ip link set puba-igw  up
sudo ip netns exec public-a ip link set puba-priv up
sudo ip netns exec private-a ip link set priva-pub up
```

## Task 2 — Enable forwarding and NAT

```bash
# IP forwarding
sudo ip netns exec igw      sysctl -w net.ipv4.ip_forward=1
sudo ip netns exec public-a sysctl -w net.ipv4.ip_forward=1

# IGW masquerade (outbound internet)
sudo ip netns exec igw nft add table ip nat
sudo ip netns exec igw nft add chain ip nat POSTROUTING '{ type nat hook postrouting priority 100; }'
sudo ip netns exec igw nft add rule ip nat POSTROUTING oif igw-ext masquerade

# NAT gateway masquerade (private-a outbound)
sudo ip netns exec public-a nft add table ip nat
sudo ip netns exec public-a nft add chain ip nat POSTROUTING '{ type nat hook postrouting priority 100; }'
sudo ip netns exec public-a nft add rule ip nat POSTROUTING oif puba-igw masquerade
```

## Task 3 — Add routes

```bash
# private-a default route via NAT gateway in public-a
sudo ip netns exec private-a ip route add default via 10.0.2.1

# public-a default route via IGW
sudo ip netns exec public-a ip route add default via 10.0.1.1

# IGW default route via internet
sudo ip netns exec igw ip route add default via 203.0.113.1

# internet namespace needs a route back to the VPC
sudo ip netns exec internet ip route add 10.0.0.0/8 via 203.0.113.2
```

## Task 4 — Verify connectivity

```bash
# web1 (public) can ping internet
sudo ip netns exec public-a ping -c3 203.0.113.1

# app1 (private) can reach internet via NAT
sudo ip netns exec private-a ping -c3 203.0.113.1

# Check source address is masqueraded (should NOT be 10.0.2.10)
sudo ip netns exec internet tcpdump -i int-eth0 -nn -c5 icmp &
sudo ip netns exec private-a ping -c3 203.0.113.1
```

## Task 5 — Add security group rules (nftables)

Cloud security groups are stateful per-instance firewalls. Model them on the private-a namespace:

```bash
# Start with a clean nftables config in private-a
sudo ip netns exec private-a nft add table ip filter
sudo ip netns exec private-a nft add chain ip filter INPUT '{ type filter hook input priority 0; policy drop; }'
sudo ip netns exec private-a nft add chain ip filter FORWARD '{ type filter hook forward priority 0; policy drop; }'
sudo ip netns exec private-a nft add chain ip filter OUTPUT '{ type filter hook output priority 0; policy accept; }'

# Allow established/related (stateful)
sudo ip netns exec private-a nft add rule ip filter INPUT ct state established,related accept

# Allow port 3000 from web tier (10.0.1.0/24 models the "web security group")
sudo ip netns exec private-a nft add rule ip filter INPUT ip saddr 10.0.1.0/24 tcp dport 3000 accept

# Allow port 5432 from app tier (10.0.2.10 models the "app security group")
# In this model app and db are in the same namespace; use a loopback rule
sudo ip netns exec private-a nft add rule ip filter INPUT iif lo accept
```

## Task 6 — Verify security group rules

```bash
# Should succeed: web tier connects to port 3000 on app server
sudo ip netns exec public-a nc -z -w2 10.0.2.10 3000 && echo "ALLOWED" || echo "BLOCKED"

# Should be blocked: web tier attempts port 5432 (database port)
sudo ip netns exec public-a nc -z -w2 10.0.2.10 5432 && echo "ALLOWED" || echo "BLOCKED"

# Should be blocked: internet attempts port 3000 directly on app server
sudo ip netns exec internet nc -z -w2 10.0.2.10 3000 2>/dev/null && echo "ALLOWED" || echo "BLOCKED"
```

Expected output: ALLOWED, BLOCKED, BLOCKED (the third test may hang until timeout because the packet cannot even route to 10.0.2.10 from internet — that is correct).

## Task 7 — Add Zone B (stretch goal)

Repeat Tasks 1-5 for Zone B: namespaces `public-b` and `private-b`, addresses in `10.0.3.0/24` and `10.0.4.0/24`. Add the Zone B public subnet address (`10.0.3.1/24`) to the IGW namespace.

Verify that `private-b` can reach the internet via its own NAT gateway in `public-b`.

## Verification checklist

- [ ] `public-a` can ping `203.0.113.1` (internet)
- [ ] `private-a` can ping `203.0.113.1` (via NAT)
- [ ] `private-a` ping to internet shows masqueraded source IP in tcpdump
- [ ] Port 3000 from `public-a` to `private-a` is ALLOWED
- [ ] Port 5432 from `public-a` to `private-a` is BLOCKED
- [ ] (stretch) Zone B reachable via its own NAT gateway

## Cleanup

```bash
for ns in internet igw public-a private-a public-b private-b; do
  sudo ip netns del $ns 2>/dev/null || true
done
```
