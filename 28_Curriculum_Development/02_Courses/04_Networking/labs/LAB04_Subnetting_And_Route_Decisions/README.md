# C04-LAB04 Subnetting and route decisions

> Lesson: [C04-L04 IPv4 addresses, masks and CIDR](../../lessons/L04_IPv4_Addresses_Masks_And_CIDR.md) · Tier: `local` · Cost: free · About 20 minutes · Status: draft

## Objective

Given the Brewbase address plan `10.10.0.0/22`, divide it into four /24 subnets, verify calculations with `ipcalc`, and confirm that two hosts in different /24s cannot ping each other without a router (using network namespaces).

## Environment

The course VM (Ubuntu 24.04). Requires `ipcalc` (`sudo apt-get install -y ipcalc`).

## Steps

### Step 1: calculate the subnets

Without tools, divide `10.10.0.0/22` into four /24 blocks. Write down:
- Network address
- Broadcast address
- First and last usable host

Then verify:
```bash
ipcalc 10.10.0.0/22
ipcalc 10.10.0.0/24
ipcalc 10.10.1.0/24
ipcalc 10.10.2.0/24
ipcalc 10.10.3.0/24
```

### Step 2: show that cross-subnet traffic requires a gateway

```bash
# Create two namespaces, one in each of two /24s
sudo ip netns add web
sudo ip netns add api

# Create veth pairs (direct link, no bridge/router)
sudo ip link add veth-web type veth peer name veth-api

# Put one end in each namespace
sudo ip link set veth-web netns web
sudo ip link set veth-api netns api

# Assign IPs from DIFFERENT /24s
sudo ip netns exec web ip addr add 10.10.0.5/24 dev veth-web
sudo ip netns exec api ip addr add 10.10.1.5/24 dev veth-api
sudo ip netns exec web ip link set veth-web up
sudo ip netns exec api ip link set veth-api up
```

### Step 3: attempt to ping across subnets

```bash
sudo ip netns exec web ping -c 2 10.10.1.5
# Expected: Network unreachable (no route to 10.10.1.0/24)
```

The ping fails because each namespace only knows about its own /24, and there is no route (and no router) to the other.

### Step 4: check the routing tables

```bash
sudo ip netns exec web ip route show
# 10.10.0.0/24 dev veth-web proto kernel scope link src 10.10.0.5
# (no route to 10.10.1.0/24 — that is why the ping fails)
```

### Step 5: clean up

```bash
sudo ip netns del web
sudo ip netns del api
```

## Validation

1. `ipcalc` output matches your hand-calculated subnets.
2. `ping` from web namespace to API namespace fails with "Network is unreachable."
3. `ip route show` inside each namespace shows only one /24 route.

## Stretch goal

Add a third namespace to act as a router. Give it one interface in each /24, enable IP forwarding, and add routes in the web and api namespaces pointing to the router. Then verify that the ping succeeds.
