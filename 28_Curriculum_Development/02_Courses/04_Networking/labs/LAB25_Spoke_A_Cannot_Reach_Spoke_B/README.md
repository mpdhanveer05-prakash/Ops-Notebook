# LAB25 — Spoke A cannot reach Spoke B

**Course:** C04 Networking  **Lesson:** C04-L25 Connecting networks  
**Estimated time:** 120 minutes  **Environment:** Ubuntu Server 24.04 VM (network namespaces)  **Root required:** Yes

## Goal

Diagnose and fix a broken hub-and-spoke topology in which two spoke networks cannot communicate through the hub. You will use Linux network namespaces to model a simplified version of a cloud VPC peering arrangement, then trace and repair the fault.

## Prerequisites

- C04-L07 (routing), C04-L09 (NAT), C04-L23 (troubleshooting method)
- This lesson (peering, hub-and-spoke, private endpoints)
- Root or sudo access on the netlab VM

## Lab topology

```
   Spoke A (10.10.1.0/24)
       └─ veth-a ──┐
                   Hub (10.10.0.0/24)
       ┌─ veth-b ──┘
   Spoke B (10.10.2.0/24)
```

The hub namespace has two interfaces facing each spoke. Routing should allow `10.10.1.x ↔ 10.10.2.x` via the hub. In the broken start state, Spoke A cannot reach Spoke B.

## Setup (broken state)

```bash
# Run as root on the netlab VM
sudo bash ~/netlab/labs/lab25/setup_broken.sh
```

This script creates three network namespaces (hub, spoke-a, spoke-b), connects them with veth pairs, and injects the fault.

## Parts

### Part 1 — Understand the topology (15 min)

1. List all namespaces: `ip netns list`
2. For each namespace, run `ip netns exec <ns> ip addr` and `ip netns exec <ns> ip route`
3. Draw the topology on paper: interfaces, addresses, existing routes.

### Part 2 — Reproduce and locate the fault (30 min)

4. From spoke-a, ping the hub: `ip netns exec spoke-a ping -c 2 10.10.0.1`
5. From spoke-a, ping spoke-b: `ip netns exec spoke-a ping -c 2 10.10.2.1`
6. Use `traceroute` or repeated pings with TTL to identify where packets stop.
7. Check IP forwarding: `ip netns exec hub cat /proc/sys/net/ipv4/ip_forward`
8. Inspect iptables in the hub: `ip netns exec hub iptables -L -n -v`

### Part 3 — Fix the fault (30 min)

9. Apply the minimum set of changes to restore full spoke-to-spoke reachability.
10. Document each change and explain why it was necessary.

### Part 4 — Add a simulated private endpoint (15 min)

11. Add a loopback address `10.100.0.5/32` in the hub namespace (simulates a private endpoint).
12. Confirm Spoke A and Spoke B can both reach `10.100.0.5`.

### Part 5 — Validation

```bash
ip netns exec spoke-a ping -c 3 10.10.2.1    # Spoke A → Spoke B
ip netns exec spoke-b ping -c 3 10.10.1.1    # Spoke B → Spoke A
ip netns exec spoke-a ping -c 3 10.100.0.5   # Spoke A → private endpoint
ip netns exec spoke-b ping -c 3 10.100.0.5   # Spoke B → private endpoint
```

All four pings must succeed.

## Cleanup

```bash
sudo ip netns del spoke-a
sudo ip netns del spoke-b
sudo ip netns del hub
```

## Review checklist

- [ ] Listed all namespaces and mapped the topology before diagnosing
- [ ] Identified the specific fault (forwarding disabled / missing route / firewall rule)
- [ ] Applied the minimum fix — did not disable all iptables
- [ ] Verified all four ping targets
- [ ] Explained the analogy to cloud VPC peering / private endpoints
