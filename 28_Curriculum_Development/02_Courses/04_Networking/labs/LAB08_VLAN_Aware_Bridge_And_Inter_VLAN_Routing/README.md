# C04-LAB08 VLAN-aware bridge and inter-VLAN routing

> Lesson: [C04-L08 VLANs, trunks and inter-VLAN routing](../../lessons/L08_VLANs_Trunks_And_Inter_VLAN_Routing.md) · Tier: `local` · Cost: free · About 30 minutes · Status: draft

## Objective

Build a VLAN-aware Linux bridge with two access ports (VLAN 10 and VLAN 20) and one trunk port. Connect three namespaces (till in VLAN 10, server in VLAN 20, router on trunk). Confirm VLAN isolation, then enable inter-VLAN routing through the router namespace.

## Steps

### Step 1: create a VLAN-aware bridge

```bash
sudo ip link add br0 type bridge
sudo ip link set br0 type bridge vlan_filtering 1
sudo ip link set br0 up
```

### Step 2: create namespaces

```bash
sudo ip netns add till
sudo ip netns add server
sudo ip netns add router
```

### Step 3: connect veth pairs

```bash
# till ↔ bridge (access VLAN 10)
sudo ip link add veth-till type veth peer name veth-till-br
sudo ip link set veth-till netns till
sudo ip link set veth-till-br master br0
sudo ip link set veth-till-br up

# server ↔ bridge (access VLAN 20)
sudo ip link add veth-server type veth peer name veth-server-br
sudo ip link set veth-server netns server
sudo ip link set veth-server-br master br0
sudo ip link set veth-server-br up

# router ↔ bridge (trunk VLANs 10,20)
sudo ip link add veth-router type veth peer name veth-router-br
sudo ip link set veth-router netns router
sudo ip link set veth-router-br master br0
sudo ip link set veth-router-br up
```

### Step 4: configure VLAN membership

```bash
# till port: access VLAN 10
sudo bridge vlan add vid 10 dev veth-till-br pvid untagged
sudo bridge vlan del vid 1 dev veth-till-br

# server port: access VLAN 20
sudo bridge vlan add vid 20 dev veth-server-br pvid untagged
sudo bridge vlan del vid 1 dev veth-server-br

# router port: trunk VLANs 10 and 20 (tagged)
sudo bridge vlan add vid 10 dev veth-router-br
sudo bridge vlan add vid 20 dev veth-router-br
sudo bridge vlan del vid 1 dev veth-router-br

bridge vlan show
```

### Step 5: assign IPs to end hosts

```bash
sudo ip netns exec till ip link set veth-till up
sudo ip netns exec server ip link set veth-server up
sudo ip netns exec till ip addr add 10.10.10.5/24 dev veth-till
sudo ip netns exec server ip addr add 10.10.20.5/24 dev veth-server
```

### Step 6: confirm VLAN isolation (ping should fail)

```bash
sudo ip netns exec till ping -c 2 10.10.20.5
# Expected: Network is unreachable (no route)
```

### Step 7: configure router-on-a-stick in the router namespace

```bash
# Create VLAN sub-interfaces on the trunk
sudo ip netns exec router ip link add link veth-router name veth-router.10 type vlan id 10
sudo ip netns exec router ip link add link veth-router name veth-router.20 type vlan id 20
sudo ip netns exec router ip link set veth-router up
sudo ip netns exec router ip link set veth-router.10 up
sudo ip netns exec router ip link set veth-router.20 up
sudo ip netns exec router ip addr add 10.10.10.1/24 dev veth-router.10
sudo ip netns exec router ip addr add 10.10.20.1/24 dev veth-router.20
# Enable IP forwarding in the router namespace
sudo ip netns exec router sysctl -w net.ipv4.ip_forward=1
```

### Step 8: add default routes in end hosts

```bash
sudo ip netns exec till ip route add default via 10.10.10.1
sudo ip netns exec server ip route add default via 10.10.20.1
```

### Step 9: verify inter-VLAN routing

```bash
sudo ip netns exec till ping -c 3 10.10.20.5
# Expected: 3 packets transmitted, 3 received
```

## Cleanup

```bash
sudo ip netns del till server router
sudo ip link del br0
```
