# C04-LAB13 New tills in Shop 9 get no address

> Lesson: [C04-L13 DHCP and automatic configuration](../../lessons/L13_DHCP_And_Automatic_Configuration.md) · Tier: `local-vm` · Cost: free · About 25 minutes · Status: draft

## Objective

Three faults prevent the new Shop 9 tills from getting DHCP addresses: a misconfigured DHCP range (overlaps with existing reservations), a rogue DHCP server on the wrong VLAN, and an exhausted lease pool. Find and fix all three.

## Scenario

Brewbase opens Shop 9. Five new tills are plugged in but all show `169.254.x.x` addresses. Existing tills in the shop are unaffected. The network engineer must diagnose why new tills cannot get addresses.

## Faults introduced

1. The DHCP pool range is misconfigured: `10.9.0.1,10.9.0.5` (only 5 addresses for 10 devices, all reserved by existing tills).
2. A second dnsmasq (rogue DHCP) is running on VLAN 20 answering with wrong gateway/DNS.
3. The main DHCP server has `dhcp-lease-max=3` set, limiting concurrent leases.

## Setup

```bash
# Normal DHCP server (broken config)
sudo tee /tmp/lab13-broken.conf <<'EOF'
interface=veth-srv
bind-interfaces
dhcp-range=10.9.0.1,10.9.0.5,255.255.255.0,1h
dhcp-lease-max=3
no-daemon
EOF
```

## Diagnosis steps

```bash
# 1. Check if tills are receiving DHCP offers at all
sudo ip netns exec till tcpdump -i veth-till port 67 or port 68 -n -c 10

# 2. Check the DHCP server's lease file
sudo ip netns exec srv cat /var/lib/misc/dnsmasq.leases

# 3. Check for multiple DHCP servers
sudo tcpdump -i br0 port 67 -n | grep "DHCP OFFER"

# 4. Check server configuration
cat /tmp/lab13-broken.conf | grep dhcp
```

## Fix

```bash
# Fix 1: expand pool and remove lease limit
sed -i 's/dhcp-range=10.9.0.1,10.9.0.5/dhcp-range=10.9.0.100,10.9.0.200/' /tmp/lab13-broken.conf
sed -i '/dhcp-lease-max/d' /tmp/lab13-broken.conf

# Fix 2: stop rogue DHCP server
# sudo pkill -f "dnsmasq.*vlan20"

# Restart DHCP server
sudo pkill dnsmasq
sudo ip netns exec srv dnsmasq --conf-file=/tmp/lab13-broken.conf &
```

## Validation

```bash
sudo ip netns exec till dhclient -v veth-till
ip addr show veth-till | grep inet
# Should show an address in 10.9.0.100-200/24
```

## Cleanup

```bash
sudo pkill dnsmasq
sudo rm -f /tmp/lab13-broken.conf
```
