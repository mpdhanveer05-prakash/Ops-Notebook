# L07 reference solution: three-subnet routed topology

## Complete build script

```bash
#!/usr/bin/env bash
set -euo pipefail

# --- Create namespaces ---
sudo ip netns add h1
sudo ip netns add r1
sudo ip netns add r2
sudo ip netns add h3

# --- Create veth pairs ---
sudo ip link add h1-eth0 type veth peer name r1-eth1
sudo ip link set h1-eth0 netns h1
sudo ip link set r1-eth1 netns r1

sudo ip link add r1-eth0 type veth peer name r2-eth0
sudo ip link set r1-eth0 netns r1
sudo ip link set r2-eth0 netns r2

sudo ip link add r2-eth1 type veth peer name h3-eth0
sudo ip link set r2-eth1 netns r2
sudo ip link set h3-eth0 netns h3

# --- Assign addresses ---
sudo ip -n h1 addr add 10.7.1.10/24 dev h1-eth0
sudo ip -n r1 addr add 10.7.1.1/24  dev r1-eth1
sudo ip -n r1 addr add 10.7.12.1/30 dev r1-eth0
sudo ip -n r2 addr add 10.7.12.2/30 dev r2-eth0
sudo ip -n r2 addr add 10.7.3.1/24  dev r2-eth1
sudo ip -n h3 addr add 10.7.3.10/24 dev h3-eth0

# --- Bring all interfaces up ---
for ns in h1 r1 r2 h3; do
  sudo ip -n "$ns" link set lo up
done
sudo ip -n h1 link set h1-eth0 up
sudo ip -n r1 link set r1-eth1 up
sudo ip -n r1 link set r1-eth0 up
sudo ip -n r2 link set r2-eth0 up
sudo ip -n r2 link set r2-eth1 up
sudo ip -n h3 link set h3-eth0 up

# --- Enable IP forwarding on routers ---
sudo ip netns exec r1 sysctl -w net.ipv4.ip_forward=1
sudo ip netns exec r2 sysctl -w net.ipv4.ip_forward=1

# --- Add static routes ---
sudo ip -n h1 route add default via 10.7.1.1
sudo ip -n r1 route add 10.7.3.0/24 via 10.7.12.2
sudo ip -n r2 route add default via 10.7.12.1
sudo ip -n h3 route add default via 10.7.3.1
```

## Verification

```bash
# Show routing tables
sudo ip -n r1 route
# Expected:
# 10.7.1.0/24  dev r1-eth1  proto kernel  scope link  src 10.7.1.1
# 10.7.12.0/30 dev r1-eth0  proto kernel  scope link  src 10.7.12.1
# 10.7.3.0/24  via 10.7.12.2 dev r1-eth0

sudo ip -n r2 route
# Expected:
# 10.7.3.0/24  dev r2-eth1  proto kernel  scope link  src 10.7.3.1
# 10.7.12.0/30 dev r2-eth0  proto kernel  scope link  src 10.7.12.2
# default      via 10.7.12.1 dev r2-eth0

# Verify routing lookups
sudo ip -n r1 route get 10.7.3.10
# Expected: 10.7.3.10 via 10.7.12.2 dev r1-eth0 src 10.7.12.1

# Test end-to-end
sudo ip netns exec h1 ping -c 3 10.7.3.10
sudo ip netns exec h3 ping -c 3 10.7.1.10

# Trace the path
sudo ip netns exec h1 traceroute -n 10.7.3.10
# Expected:
#  1  10.7.1.1   < 1 ms
#  2  10.7.12.2  < 1 ms
#  3  10.7.3.10  < 1 ms
```

## Explanation of key design choices

**Why /30 for the transit link?** The link between r1 and r2 is point-to-point: only two addresses are needed. A /30 gives exactly two usable addresses (.1 and .2) and signals to anyone reading the address plan that this is a router-to-router link, not a user subnet.

**Why does r2 use a default route instead of a specific route?** r2 connects to only one upstream router (r1) and r1 connects to only one upstream path. A default route means "send everything I don't know locally to r1", which is correct and simpler. If r2 needed to reach many different networks via different paths, specific routes would be needed.

**Why are the return routes as important as the forward routes?** IP conversations are bidirectional. A ping sends a request and expects a reply. The request uses the forward path; the reply uses a completely independent return path, looked up hop by hop. If any router on the return path has no matching route, the reply is silently dropped and the sender sees a timeout.
