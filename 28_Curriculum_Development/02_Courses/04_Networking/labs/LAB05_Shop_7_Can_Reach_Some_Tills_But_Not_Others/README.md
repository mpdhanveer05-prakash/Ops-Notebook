# LAB05 — Shop 7 can reach some tills but not others

**Course:** C04 Networking  **Lesson:** C04-L05 Designing an address plan with VLSM  
**Estimated time:** 60 minutes  **Environment:** Ubuntu Server 24.04 VM (netlab)  **Root required:** Yes

## Goal

Diagnose why tills in Shop 7 can reach some subnets but not others. The fault traces back to an error in the VLSM address plan — a subnet boundary was misaligned, causing a prefix overlap that blocks part of the shop's traffic.

## Prerequisites

- Completed C04-L02 (lab network set up with netlab)
- C04-L04 (IPv4 addresses, masks, CIDR)
- This lesson (VLSM concepts)

## Lab topology

```
       10.0.0.0/16 allocated block
       ├─ 10.0.1.0/24    HQ LAN (200 hosts)
       ├─ 10.0.2.0/25    Datacentre (100 hosts)
       ├─ 10.0.2.128/26  Shop cluster A (50 hosts per shop × shops 1–6)
       ├─ 10.0.3.0/26    Shop cluster B (50 hosts — Shop 7)   ← BROKEN
       └─ 10.0.3.64/30   Point-to-point WAN links
```

Shop 7 is on `10.0.3.0/26`. Its traffic reaches HQ and the datacentre but cannot reach Shops 1–6 (cluster A). Your job is to find the overlap, correct the plan, and re-address Shop 7.

## Parts

### Part 1 — Reproduce the fault (15 min)

1. SSH into the netlab VM.
2. Use `ip route` and `ping` to confirm: Shop 7 can reach HQ (`10.0.1.1`) but cannot reach a Shop cluster A address (`10.0.2.129`).
3. Capture the route lookup with `ip route get 10.0.2.129` from the Shop 7 namespace.

### Part 2 — Identify the VLSM error (15 min)

4. Write out the full VLSM allocation table on paper or in a text file.
5. Find the overlapping prefix. Explain which two subnets conflict and why the overlap causes reachability to fail.
6. Use `python3 -c "import ipaddress; ..."` to confirm the overlap programmatically.

### Part 3 — Correct the plan and re-address (20 min)

7. Redesign the shop address blocks so there is no overlap.
   - Requirement: each shop still needs ≥ 50 usable host addresses.
8. Reconfigure the Shop 7 namespace: assign the new prefix, update the route.
9. Re-run the `ping` and `ip route get` commands to verify full reachability.

### Part 4 — Validation

```bash
# From Shop 7 namespace:
ping -c 3 10.0.1.1          # HQ — must succeed
ping -c 3 10.0.2.129        # Shop cluster A host — must now succeed
ip route get 10.0.2.129     # Must show dev eth0 or the correct interface
```

## Cleanup

```bash
# Reset netlab to its original topology
cd ~/netlab && sudo ./cleanup.sh
```

## Review checklist

- [ ] Identified the overlapping subnets and explained why they conflict
- [ ] Rewrote the VLSM allocation table with no overlaps
- [ ] Verified reachability to all subnets after re-addressing Shop 7
- [ ] No addresses from the `10.0.0.0/16` block were wasted unnecessarily
