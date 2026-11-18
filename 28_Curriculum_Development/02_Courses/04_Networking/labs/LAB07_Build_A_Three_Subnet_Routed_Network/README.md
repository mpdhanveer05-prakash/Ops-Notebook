# LAB07 Build a three-subnet routed network

**Course:** C04 Networking  
**Lesson:** C04-L07 Routing and the path a packet takes  
**Lab ID:** C04-LAB07  
**Duration:** ~75 minutes  
**VM:** `ubu1` Ubuntu Server 24.04 LTS  
**Cost:** Free

---

## Objective

Build a four-namespace topology that connects three separate subnets through two Linux routers, verify end-to-end connectivity, and use traceroute to confirm the path a packet takes.

```
h1 (10.7.1.10/24) -- [10.7.1.0/24] -- r1 -- [10.7.12.0/30] -- r2 -- [10.7.3.0/24] -- h3 (10.7.3.10/24)
```

---

## Prerequisites

- Completed C04-L02 (network namespaces, `ip netns`, `ip -n`)
- Completed C04-L05 (VLSM, prefix notation)
- `ubu1` VM running and accessible

---

## Setup

Run as root or with sudo. The setup script creates the topology structure without routes:

```bash
sudo bash setup.sh
```

This creates four namespaces (`h1`, `r1`, `r2`, `h3`), three veth pairs, assigns all IP addresses, and brings interfaces up. IP forwarding is **not** enabled and no routes are added — that is your task.

---

## Tasks

### Task 1: Enable IP forwarding on the routers

r1 and r2 must forward packets between their interfaces. Enable it:

```bash
sudo ip netns exec r1 sysctl -w net.ipv4.ip_forward=1
sudo ip netns exec r2 sysctl -w net.ipv4.ip_forward=1
```

Verify:
```bash
sudo ip netns exec r1 sysctl net.ipv4.ip_forward
# Expected: net.ipv4.ip_forward = 1
```

### Task 2: Add static routes

Add the minimum routes needed for h1 to reach h3 and for h3 to reach h1. You will need:

- A default route on h1
- A route to 10.7.3.0/24 on r1
- A return route on r2
- A default route on h3

Refer to section 5.3 of L07 for the full list.

### Task 3: Verify with ip route get

Before pinging, confirm each router's lookup:

```bash
sudo ip -n r1 route get 10.7.3.10
sudo ip -n r2 route get 10.7.1.10
```

### Task 4: Test end-to-end connectivity

```bash
sudo ip netns exec h1 ping -c 3 10.7.3.10
sudo ip netns exec h3 ping -c 3 10.7.1.10
```

Both should succeed. Note the TTL in the ping replies (should be 62: 64 − 2 hops).

### Task 5: Traceroute

```bash
sudo ip netns exec h1 traceroute -n 10.7.3.10
```

Expected output:
```text
traceroute to 10.7.3.10 (10.7.3.10), 30 hops max, 60 byte packets
 1  10.7.1.1   0.xxx ms  ...
 2  10.7.12.2  0.xxx ms  ...
 3  10.7.3.10  0.xxx ms  ...
```

**Question:** why does hop 2 show 10.7.12.2 and not 10.7.3.1?

### Task 6 (Stretch): Break the return route

```bash
sudo ip -n r2 route del default
sudo ip netns exec h1 ping -c 3 10.7.3.10
```

What do you observe? Run `tcpdump` on h3 to confirm requests are arriving. Restore the route when done.

### Task 7 (Stretch): Replace static routes with OSPF

Install FRRouting and configure OSPF between r1 and r2 so that static routes on the routers are replaced by dynamically learned ones. Refer to the FRRouting documentation (`vtysh`).

---

## Validation

```bash
sudo bash check.sh
```

The check script verifies: namespaces exist, forwarding is enabled, adjacent-link pings work, h1 ↔ h3 reachability, and TTL = 62.

---

## Cleanup

```bash
sudo bash cleanup.sh
```

Removes all four namespaces (and the veth pairs they contain).

---

## Hints and solutions

- Hints: `../../exercises/L07_hints.md`
- Answers: `../../exercises/L07_answers.md`
- Reference solution: `../../exercises/L07_solution.md`
- Or run `sudo bash solution.sh` after `setup.sh` to see a working configuration.
