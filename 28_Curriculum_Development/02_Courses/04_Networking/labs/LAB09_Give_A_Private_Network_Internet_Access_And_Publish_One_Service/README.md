# C04-LAB09 Give a private network internet access and publish one service

> Lesson: [C04-L09 NAT, port forwarding and connection tracking](../../lessons/L09_NAT_Port_Forwarding_And_Connection_Tracking.md) · Tier: `local-vm` · Cost: free · About 30 minutes · Status: draft

## Objective

Build a three-namespace topology (client, router, server). Masquerade the client namespace's traffic through the router's uplink so it can reach the "internet" (server namespace). Then publish an internal HTTP server via DNAT so it is reachable from outside. Verify with `curl` and inspect the conntrack table.

## Prerequisites

- C04-L09: NAT, SNAT, DNAT, conntrack.
- Install: `sudo apt-get install -y conntrack nftables`.

## Topology

```
[client]      [router]       [server/"internet"]
10.0.0.2  --- 10.0.0.1  |  10.0.1.1 --- 10.0.1.2
              (SNAT/DNAT on veth-r-s)
```

## Steps

### Step 1: set up namespaces and veth pairs

```bash
sudo ip netns add client
sudo ip netns add router
sudo ip netns add server

sudo ip link add veth-c type veth peer name veth-c-r
sudo ip link add veth-r-s type veth peer name veth-s

sudo ip link set veth-c netns client
sudo ip link set veth-c-r netns router
sudo ip link set veth-r-s netns router
sudo ip link set veth-s netns server

sudo ip netns exec client  ip addr add 10.0.0.2/24 dev veth-c
sudo ip netns exec router  ip addr add 10.0.0.1/24 dev veth-c-r
sudo ip netns exec router  ip addr add 10.0.1.1/24 dev veth-r-s
sudo ip netns exec server  ip addr add 10.0.1.2/24 dev veth-s

for ns in client router server; do sudo ip netns exec $ns ip link set lo up; done
sudo ip netns exec client ip link set veth-c up
sudo ip netns exec router ip link set veth-c-r up
sudo ip netns exec router ip link set veth-r-s up
sudo ip netns exec server ip link set veth-s up

sudo ip netns exec client ip route add default via 10.0.0.1
sudo ip netns exec server ip route add default via 10.0.1.1
sudo ip netns exec router sysctl -w net.ipv4.ip_forward=1
```

### Step 2: add masquerade (SNAT)

```bash
sudo ip netns exec router nft add table ip nat
sudo ip netns exec router nft add chain ip nat POSTROUTING '{ type nat hook postrouting priority 100; }'
sudo ip netns exec router nft add rule ip nat POSTROUTING oif veth-r-s masquerade

# Verify: client can now reach server
sudo ip netns exec client ping -c 3 10.0.1.2
```

### Step 3: start a web server in the server namespace

```bash
sudo ip netns exec server python3 -m http.server 80 &
```

### Step 4: add DNAT port forwarding

```bash
sudo ip netns exec router nft add chain ip nat PREROUTING '{ type nat hook prerouting priority -100; }'
sudo ip netns exec router nft add rule ip nat PREROUTING iif veth-c-r tcp dport 8080 dnat to 10.0.1.2:80

# From client, access the server via the router's internal IP port 8080
sudo ip netns exec client curl http://10.0.0.1:8080/
```

### Step 5: inspect conntrack

```bash
sudo ip netns exec router conntrack -L
```

### Cleanup

```bash
sudo ip netns del client router server
sudo pkill python3 2>/dev/null
```

## Validation

1. `ping` from client to 10.0.1.2 succeeds after masquerade.
2. `curl http://10.0.0.1:8080/` from client namespace returns HTTP 200.
3. `conntrack -L` shows the connection with original and reply tuples.
