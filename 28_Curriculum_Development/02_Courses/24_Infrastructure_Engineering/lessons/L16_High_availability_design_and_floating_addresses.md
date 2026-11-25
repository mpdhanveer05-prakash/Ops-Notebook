---
id: C24-L16
title: "High-availability design and floating addresses"
course: C24
module: C24-M6
lesson_number: 16
status: draft
validated_on: null
level: advanced
type: hands-on
estimated_minutes: 180
---

## 1. Lesson introduction

A service is highly available when it continues operating despite the failure of one or more components. High availability (HA) for infrastructure services — load balancers, DNS, databases — is built on redundancy, failure detection, and automatic failover. Floating IP addresses (virtual IPs moved between nodes via VRRP or keepalived) are the mechanism that allows clients to reach whichever node is currently active without reconfiguration.

## 2. Prerequisites

- C24-L12: IIS web farms and application delivery
- C24-L10: Enterprise Active Directory design

## 3. Learning objectives

By the end of this lesson you will be able to:

1. Explain the difference between active-active and active-passive HA and choose between them
2. Configure keepalived with VRRP on two Linux servers to provide a floating IP
3. Identify and mitigate split brain in a two-node HA cluster
4. Design HA for three Brewbase services (HAProxy, PostgreSQL, DNS)

## 4. Conceptual explanation

### High availability fundamentals

**Availability** is measured as uptime percentage:
- 99% = 87.6 hours downtime/year
- 99.9% = 8.76 hours/year
- 99.99% = 52.6 minutes/year
- 99.999% = 5.26 minutes/year (five nines)

Each additional nine requires progressively more redundancy and automation. Infrastructure engineering typically targets 99.9% to 99.99% (single-digit hours to minutes of unplanned downtime/year).

**Active-passive:** One node handles all traffic (active); a standby node takes over if the active fails. Failover is triggered automatically. The standby node is idle (wasted capacity) or used for reads/reporting.

**Active-active:** Multiple nodes handle traffic simultaneously. Load is distributed. If one node fails, the remaining nodes absorb the load. Requires that the application can run on multiple nodes simultaneously (stateless or shared state).

### Virtual IP (VIP) / Floating IP

A floating IP (also called a virtual IP or VIP) is an IP address that is not permanently assigned to a single server. Instead, it moves between servers:
- When the active node is healthy, it holds the VIP (ARP responds to the VIP with the active node's MAC address)
- When the active node fails, the standby node takes the VIP (announces a new ARP entry)
- Clients use the VIP as their target; they do not need to change configuration when failover occurs

Clients may briefly experience a connection reset during failover (ARP cache update takes ~1-2 seconds), but new connections immediately go to the new active node.

### VRRP and keepalived

**VRRP (Virtual Router Redundancy Protocol)** is an open standard (RFC 5798) for sharing a VIP between routers. keepalived is a Linux daemon that implements VRRP plus health checking.

**How VRRP works:**
1. Nodes are assigned a priority (1–254; higher = preferred master)
2. The master node sends VRRP advertisements (multicast) every `advert_int` seconds
3. If a backup node does not receive an advertisement within `(3 × advert_int + skew_time)`, it assumes the master has failed and promotes itself
4. Promotion: the new master sends a gratuitous ARP for the VIP, updating all clients' ARP caches

```
# /etc/keepalived/keepalived.conf — MASTER node (brew-proxy01)

global_defs {
    router_id brew-proxy01
    script_user root
    enable_script_security
}

vrrp_script check_haproxy {
    script "/usr/bin/kill -0 $(cat /var/run/haproxy.pid)"
    interval 2
    weight -20          # subtract 20 from priority if script fails
    fall 2              # script must fail 2 times before triggering weight change
    rise 1
}

vrrp_instance VI_1 {
    state MASTER
    interface eth0
    virtual_router_id 51          # must match on master and backup; unique per VIP
    priority 110                  # master has higher priority than backup
    advert_int 1
    authentication {
        auth_type PASS
        auth_pass BrewbaseVRRP2026!  # must match on master and backup
    }
    virtual_ipaddress {
        10.0.1.20/24 dev eth0     # the floating VIP
    }
    track_script {
        check_haproxy
    }
}
```

```
# /etc/keepalived/keepalived.conf — BACKUP node (brew-proxy02)

vrrp_instance VI_1 {
    state BACKUP
    interface eth0
    virtual_router_id 51
    priority 100                  # lower than master
    advert_int 1
    authentication {
        auth_type PASS
        auth_pass BrewbaseVRRP2026!
    }
    virtual_ipaddress {
        10.0.1.20/24 dev eth0
    }
    track_script {
        check_haproxy
    }
}
```

**Health-check script integration:** The `vrrp_script` block defines a check script. If the script exits non-zero, keepalived subtracts the `weight` from the node's priority. If the backup's priority becomes higher than the master's, the backup takes over the VIP — even if the master's network is up. This allows application-level failover (e.g., fail over if HAProxy is not running) rather than only network-level failover.

```bash
# Install and start keepalived
dnf install keepalived
systemctl enable --now keepalived

# Verify VIP is held on brew-proxy01 (master)
ip addr show eth0 | grep 10.0.1.20
# inet 10.0.1.20/24 scope global secondary eth0

# Check VRRP state
journalctl -u keepalived | grep -E "MASTER|BACKUP|Becoming"
# VRRP_Instance(VI_1) Becoming MASTER STATE
```

**Testing failover:**
```bash
# On brew-proxy01 (master): stop keepalived to simulate failure
systemctl stop keepalived

# On brew-proxy02: within 3 seconds, should become master
ip addr show eth0 | grep 10.0.1.20
# inet 10.0.1.20/24 scope global secondary eth0

# Client test: continuously ping VIP during failover
ping -i 0.2 10.0.1.20
# (should see at most 1-2 missed pings during failover)
```

### Split brain

Split brain occurs when two nodes in an HA pair both believe they are the master and both hold the VIP. This causes:
- Two servers responding to the same IP address (ARP conflict)
- Two servers writing to the same shared storage (data corruption for databases)
- Clients reaching either node unpredictably

**Causes:**
- Network partition between the two nodes (they cannot see each other's VRRP advertisements)
- keepalived crash on one node while the application is still running

**Mitigations:**
- **Quorum:** Require a third node (or external quorum device) to agree before a node can become master. With two nodes, a network partition means neither can achieve quorum; the standby stays standby rather than promoting.
- **STONITH (Shoot The Other Node In The Head):** When a node suspects split brain, it fences the other node by powering it off via IPMI/iDRAC. Data corruption is prevented at the cost of a double-failure scenario being handled by power cycling rather than split-brain coexistence.
- **For keepalived specifically:** Use `nopreempt` to prevent the master from reclaiming the VIP after recovery if the backup has taken over (reduces VIP flapping). Use fencing scripts for database HA (Pacemaker is more appropriate than keepalived for database failover).

### HA design for three Brewbase services

**HAProxy HA:** Two HAProxy instances with keepalived VIP. Active-passive. The VIP floats to whichever HAProxy is running. HAProxy config is identical on both nodes (keep in sync via Ansible or configuration management).

**PostgreSQL HA:** Active-passive with Patroni (Postgres HA cluster manager) or streaming replication + repmgr. The primary holds the VIP; on primary failure, the replica is promoted and takes the VIP. keepalived alone is insufficient for database failover because VRRP does not understand PostgreSQL replication lag.

**DNS HA:** Active Directory DNS is multi-master (all domain controllers are authoritative). Clients configure multiple DNS servers; resolution continues if one DC is down. No VIP needed.

## 5. Architecture and working principles

```mermaid
graph TD
    CLIENT["Clients\n(all services)"]
    VIP["VIP: 10.0.1.20\n(keepalived VRRP)"]
    PROXY01["brew-proxy01\nHAProxy MASTER\npriority 110"]
    PROXY02["brew-proxy02\nHAProxy BACKUP\npriority 100"]
    HEALTH["Health check\nkill -0 haproxy.pid\nevery 2s"]

    CLIENT --> VIP
    VIP -->|"active"| PROXY01
    VIP -.->|"standby (failover)"| PROXY02
    HEALTH --> PROXY01
    HEALTH --> PROXY02

    style VIP fill:#e65100,color:#fff
    style PROXY01 fill:#1565c0,color:#fff
    style PROXY02 fill:#546e7a,color:#fff
```

## 6. Real-world engineering examples

**The split-brain that corrupted a week of data:** Two database nodes lost network connectivity between them for 90 minutes (a misconfigured firewall rule). Both nodes thought they were the master and started accepting writes. When the network was restored, the two datasets had diverged. Merging them required 3 days of manual reconciliation. Fix: use Patroni for PostgreSQL HA (it uses distributed consensus via etcd to elect a single primary and prevent split brain); use STONITH for any shared-disk cluster.

**The keepalived that wouldn't preempt:** A team set `state MASTER` on `brew-proxy01` but forgot to disable `nopreempt`. After a planned maintenance window where `brew-proxy02` held the VIP, `brew-proxy01` came back up and immediately reclaimed the VIP. This caused a 2-second service interruption for no reason (the backup was healthy). Fix: set `nopreempt` on the master; only let manual intervention reclaim the VIP, or accept preemption only when the master has held BACKUP state for more than `preempt_delay` seconds.

**The VRRP authentication mismatch:** A team changed the VRRP password on one node and forgot the other. Both nodes' keepalived started logging authentication failures and both nodes promoted themselves to MASTER simultaneously (split brain). Fix: change VRRP passwords using Ansible to ensure both nodes are updated atomically; verify with `tcpdump -n -i eth0 proto 112` (VRRP protocol 112) that both nodes are sending/receiving advertisements.

## 7. Technical demonstration

```bash
# Full keepalived setup and test

# Install on both nodes
dnf install keepalived -y

# Deploy configs (use Ansible in practice)
scp keepalived-master.conf brew-proxy01:/etc/keepalived/keepalived.conf
scp keepalived-backup.conf brew-proxy02:/etc/keepalived/keepalived.conf

# Start
ssh brew-proxy01 systemctl enable --now keepalived
ssh brew-proxy02 systemctl enable --now keepalived

# Verify VIP ownership
ssh brew-proxy01 "ip addr show | grep 10.0.1.20"  # should show VIP
ssh brew-proxy02 "ip addr show | grep 10.0.1.20"  # should not

# Test failover: stop keepalived on master
ssh brew-proxy01 systemctl stop keepalived

# After 3 seconds: VIP should move to backup
sleep 3
ssh brew-proxy02 "ip addr show | grep 10.0.1.20"  # should now show VIP

# Test application health-based failover: stop HAProxy on master
ssh brew-proxy01 systemctl start keepalived  # restore master
sleep 3
ssh brew-proxy01 systemctl stop haproxy      # stop HAProxy but not keepalived
sleep 3
ssh brew-proxy02 "ip addr show | grep 10.0.1.20"  # VIP moved due to weight penalty

# VRRP packet capture
tcpdump -n -i eth0 proto 112 -c 10
```

## 8. Hands-on lab

**Lab C24-LAB16: Deploy keepalived HA for HAProxy**

Deploy keepalived on two Rocky Linux VMs with the VIP `10.0.1.20`. Both run HAProxy serving a simple health-check response. Configure the VRRP health check to monitor the HAProxy process. Test three scenarios: VRRP node failure, HAProxy process failure, and network partition (block VRRP between nodes without blocking the data network).

**Success criteria:**
- VIP is on brew-proxy01 when both nodes are healthy
- VIP moves to brew-proxy02 within 5 seconds when keepalived is stopped on brew-proxy01
- VIP moves to brew-proxy02 when HAProxy is stopped on brew-proxy01 (application health check triggers failover)
- During network partition: only ONE node holds the VIP (no split brain) — document how you achieved this

## 9. Common mistakes and troubleshooting

| Mistake | Consequence | Fix |
|---|---|---|
| Same `virtual_router_id` on different VIPs on the same network | VRRP advertisements from different instances interfere | Each VIP must have a unique `virtual_router_id` (1–255) |
| VRRP advertisement blocked by firewall | Backup node never sees master advertisements; promotes itself immediately | Allow VRRP (IP protocol 112, multicast 224.0.0.18) between HA nodes |
| Health check script exits 0 always (incorrect logic) | HAProxy failure is not detected; VIP stays on the broken node | Test the health check script manually with HAProxy stopped; it must exit non-zero |
| Preemption without `preempt_delay` | VIP flaps on master recovery causing service interruption | Set `preempt_delay 30` to wait 30 seconds after master recovery before reclaiming VIP |

## 10. Best practices

1. **Use keepalived health checks for application-level failover** — network-only VRRP misses the case where the network is up but HAProxy has crashed; always add a `vrrp_script` that checks the application process or HTTP endpoint.
2. **Test failover regularly** — run a keepalived failover test quarterly; a failover mechanism that has never been tested may fail silently.
3. **Use Patroni or repmgr for database HA, not raw keepalived** — database HA requires replication-aware failover logic; a raw VRRP failover to a replica that is not fully caught up results in data loss or split brain.
4. **Log VRRP state transitions** — keepalived's state changes are critical events; ensure they appear in a central log system and trigger alerts.
5. **Keep HA configuration identical on both nodes** — drift between master and backup configuration causes failover to restore to a different state than expected; use configuration management (Ansible) to enforce consistency.

## 11. Knowledge check

1. A floating IP (VIP) in a keepalived HA pair works by:
   a) Using DNS with a very short TTL to point to whichever node is active
   b) Assigning the IP address to whichever node is currently the VRRP master, enforced by gratuitous ARP announcements; when a node becomes master, it broadcasts a gratuitous ARP (`ARP reply: 10.0.1.20 is at aa:bb:cc:dd:ee:ff`) to update all devices' ARP caches; existing connections break briefly (until the client reconnects to the new master), but new connections immediately go to the correct node; DNS does not need to change
   c) Using the same IP on both nodes simultaneously with load balancing between them
   d) Routing all traffic through a third node that proxies to the active node

2. Split brain in a two-node HA cluster means:
   a) The two nodes have different software versions installed
   b) Both nodes simultaneously believe they are the master and both hold the floating IP; this happens when the nodes cannot communicate with each other (network partition) but can still reach clients; for load balancers this causes unpredictable client routing; for database clusters this causes divergent write streams and data corruption; the standard mitigation is quorum (a third node or external quorum device) or STONITH (fencing the other node before taking over)
   c) The backup node's storage is out of sync with the master
   d) The VRRP authentication passwords do not match

3. A `vrrp_script` with `weight -20` in a keepalived configuration:
   a) Reduces the node's network bandwidth by 20 Mbps when triggered
   b) Subtracts 20 from the node's VRRP priority when the script exits non-zero; if the master's effective priority (priority minus weight penalty) drops below the backup's priority, the backup becomes the new master; this enables application-level failover: if HAProxy crashes (script exits 1), the master's priority drops from 110 to 90, the backup's priority of 100 becomes higher, and VRRP promotion occurs even though the network is working
   c) Sets the script execution timeout to 20 seconds
   d) Requires the script to fail 20 consecutive times before triggering

4. The difference between active-active and active-passive HA for HAProxy is:
   a) Active-active requires more expensive hardware
   b) In active-active, both HAProxy nodes simultaneously accept and process client traffic (load is shared; either node failing means the surviving node handles all traffic, so it must be sized for 100% load); in active-passive, one node handles all traffic while the other is idle standby (wasted capacity in normal operation, but simpler failover logic); active-active requires that sessions can be served by either node (stateless, or shared state via Redis/database), while active-passive has no such requirement
   c) Active-passive provides higher throughput than active-active
   d) Active-active uses VRRP while active-passive uses DNS failover

**Answers:** 1-b, 2-b, 3-b, 4-b

## 12. Practical assignment

1. Write an Ansible role that deploys keepalived on two nodes with a configurable VIP, priority, interface, and health-check command. The role should: install keepalived, template `keepalived.conf` from variables, start and enable the service, and run a smoke test (verify that the VIP is held on the master node using the `ip addr` command and fail the play if it is not).
2. Research ECMP (Equal-Cost Multi-Path) routing as an alternative to VRRP for load balancer HA. How does ECMP work at the network layer? What is Anycast and how does it differ from a floating IP? What are the operational trade-offs between ECMP/BGP-based HA and keepalived/VRRP? In what environments would you choose ECMP over VRRP?
3. Design a PostgreSQL HA solution for Brewbase using Patroni + etcd (3-node etcd cluster for quorum). Draw a diagram showing: primary PostgreSQL node, one replica, three etcd nodes (can be co-located with PostgreSQL or separate), keepalived VIP for the primary. Describe what happens when: (a) the primary PostgreSQL crashes, (b) the primary's network is partitioned from the etcd cluster, (c) one etcd node fails.

## 13. Lesson summary

High availability relies on redundancy, automatic failure detection, and failover. Floating IPs (VIPs) implemented with keepalived and VRRP allow clients to reach whichever node is currently active without reconfiguration. keepalived's `vrrp_script` enables application-level failover — the VIP moves if the application process fails, not only if the network fails. Split brain (both nodes believing they are master) is the most dangerous HA failure; it is prevented by quorum or STONITH. Active-passive HA is simpler than active-active but wastes standby capacity; both require careful sizing of the surviving node for full-load scenarios. Database HA requires replication-aware tooling (Patroni) rather than raw VRRP.

## 14. Further learning

- [keepalived documentation](https://keepalived.readthedocs.io/)
- [VRRP RFC 5798](https://datatracker.ietf.org/doc/html/rfc5798)
- [Patroni PostgreSQL HA](https://patroni.readthedocs.io/)
- [Linux HA project (Pacemaker)](https://clusterlabs.org/)
