# C04-LAB09 NAT and port forwarding

> Lesson: [C04-L09 NAT, port forwarding and connection tracking](../../lessons/L09_NAT_Port_Forwarding_And_Connection_Tracking.md) · Tier: `local` · Cost: free · About 30 minutes · Status: draft

## Objective

Build a three-namespace topology (client, router, server). Configure SNAT (masquerade) so the client can reach the server using the router's IP. Add a DNAT rule to forward port 8080 on the router to port 80 on the server. Verify with `curl` and inspect the conntrack table.

## Prerequisites

- C04-LAB04: network namespaces and routing.
- C04-L09: NAT concepts.
- Install `conntrack-tools` and `nftables`: `sudo apt-get install -y conntrack nftables`.

## Topology

```
[client]      [router]       [server]
10.0.0.2  --- 10.0.0.1  |  10.0.1.1 --- 10.0.1.2
              (SNAT/DNAT)
```

## Steps

### Step 1: set up namespaces and veth pairs

```bash
sudo ip netns add client
sudo ip netns add router
sudo ip netns add server

# client ↔ router
sudo ip link add veth-c type veth peer name veth-c-r
sudo ip link set veth-c netns client
sudo ip link set veth-c-r netns router

# router ↔ server
sudo ip link add veth-r-s type veth peer name veth-s
sudo ip link set veth-s netns server
sudo ip link set veth-r-s netns router

# Assign IPs
sudo ip netns exec client  ip addr add 10.0.0.2/24 dev veth-c
sudo ip netns exec router  ip addr add 10.0.0.1/24 dev veth-c-r
sudo ip netns exec router  ip addr add 10.0.1.1/24 dev veth-r-s
sudo ip netns exec server  ip addr add 10.0.1.2/24 dev veth-s

# Bring interfaces up
for ns in client router server; do
  sudo ip netns exec $ns ip link set lo up
done
sudo ip netns exec client  ip link set veth-c up
sudo ip netns exec router  ip link set veth-c-r up
sudo ip netns exec router  ip link set veth-r-s up
sudo ip netns exec server  ip link set veth-s up

# Default routes
sudo ip netns exec client ip route add default via 10.0.0.1
sudo ip netns exec server ip route add default via 10.0.1.1
```

### Step 2: enable IP forwarding in the router namespace

```bash
sudo ip netns exec router sysctl -w net.ipv4.ip_forward=1
```

### Step 3: without NAT — observe the problem

```bash
# client can reach router
sudo ip netns exec client ping -c 1 10.0.0.1  # OK

# client cannot reach server (no route back)
sudo ip netns exec client ping -c 1 10.0.1.2  # times out
# Server receives the packet but sends reply to 10.0.0.2 which is unreachable from server's default route
```

### Step 4: add SNAT (masquerade) on the router

```bash
sudo ip netns exec router nft add table ip nat
sudo ip netns exec router nft add chain ip nat POSTROUTING '{ type nat hook postrouting priority 100; }'
sudo ip netns exec router nft add rule ip nat POSTROUTING oif veth-r-s masquerade
```

Now retry:
```bash
sudo ip netns exec client ping -c 3 10.0.1.2
# Should succeed: router rewrites source to 10.0.1.1
```

### Step 5: start a simple HTTP server in the server namespace

```bash
sudo ip netns exec server python3 -m http.server 80 &
```

### Step 6: add DNAT port forwarding

Forward port 8080 on the router to port 80 on the server:
```bash
sudo ip netns exec router nft add chain ip nat PREROUTING '{ type nat hook prerouting priority -100; }'
sudo ip netns exec router nft add rule ip nat PREROUTING iif veth-c-r tcp dport 8080 dnat to 10.0.1.2:80
```

Test from client:
```bash
sudo ip netns exec client curl http://10.0.0.1:8080/
# Should return a directory listing from the server namespace
```

### Step 7: inspect the conntrack table

```bash
sudo ip netns exec router conntrack -L
# Shows the SNAT translation entries
```

### Step 8: clean up

```bash
sudo ip netns del client router server
```

## Validation

1. `ping` from client to 10.0.1.2 succeeds after adding masquerade.
2. `curl http://10.0.0.1:8080/` from client namespace returns HTTP 200.
3. `conntrack -L` in the router namespace shows the connection with original and reply tuples.
