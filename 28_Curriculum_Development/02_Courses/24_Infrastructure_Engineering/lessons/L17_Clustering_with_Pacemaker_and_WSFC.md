---
id: C24-L17
title: "Clustering with Pacemaker and Windows Server Failover Clustering"
course: C24
module: C24-M6
lesson_number: 17
status: draft
validated_on: null
level: advanced
type: hands-on
estimated_minutes: 180
---

## 1. Lesson introduction

keepalived provides simple active-passive failover via VRRP. For services that require fencing, resource orchestration, and dependency ordering, a full cluster manager is needed. This lesson covers Pacemaker (Linux) and Windows Server Failover Clustering (WSFC) — the enterprise cluster managers for each platform — and uses them to cluster an NFS server on Linux and a file server on Windows.

## 2. Prerequisites

- C24-L16: High availability design and floating addresses
- C24-L09: Networked storage, iSCSI, NFS, SMB and object stores

## 3. Learning objectives

By the end of this lesson you will be able to:

1. Install and configure a two-node Pacemaker + Corosync cluster on Rocky Linux
2. Add cluster resources (VIP, service) with ordering and colocation constraints
3. Configure STONITH fencing to prevent split brain
4. Create a Windows Server Failover Cluster and add a File Server role

## 4. Conceptual explanation

### Pacemaker + Corosync architecture

**Corosync** handles cluster communication: nodes send heartbeats on a dedicated cluster network. If a node stops responding for `token_timeout` milliseconds, corosync declares it dead.

**Pacemaker** is the resource manager: it starts, stops, monitors, and relocates resources (services, VIPs, storage mounts) based on the cluster state reported by corosync.

The two work together: corosync provides the cluster transport layer; Pacemaker provides the resource management layer.

**pcs (Pacemaker/Corosync configuration system)** is the CLI tool for managing both.

```bash
# Install on Rocky Linux 9
dnf install pacemaker corosync pcs fence-agents-all
systemctl enable --now pcsd  # pcsd is the pcs daemon

# Set the hacluster user password (used for cluster communication authentication)
passwd hacluster  # on both nodes

# Authenticate nodes with each other
pcs host auth brew-nfs01 brew-nfs02 -u hacluster -p <hacluster-password>

# Create the cluster
pcs cluster setup brewbase-nfs-cluster brew-nfs01 brew-nfs02 --start --enable

# Verify cluster status
pcs status
# Cluster name: brewbase-nfs-cluster
# Cluster Summary:
#   * Stack: corosync
#   * Current DC: brew-nfs01 (version 2.1.6-1.el9) - partition with quorum
#   * 2 nodes configured
#   * 2 resources configured
# Node List:
#   * Online: [ brew-nfs01 brew-nfs02 ]
```

### Cluster quorum

A two-node cluster has quorum when both nodes are online. If one node fails:
- One node remains: 1 of 2 → majority is 2; quorum is lost
- Without quorum, Pacemaker will not start resources (to prevent split brain)

For a two-node cluster, enable `two_node` quorum policy:

```bash
pcs quorum update two_node=1
# This allows one of two nodes to maintain quorum when the other fails
# CAUTION: this enables a node to run resources alone, which risks split brain
# ALWAYS pair with STONITH when using two_node quorum
```

**QDevice:** A lightweight third entity (not a full cluster node) that participates in quorum decisions. Preferred over `two_node`:

```bash
# Install QDevice on a separate VM (brew-qdevice, Rocky Linux)
dnf install corosync-qdevice

# From the cluster (brew-nfs01)
pcs quorum device add model net algorithm lms host brew-qdevice
pcs quorum status
```

### STONITH (fencing)

STONITH (Shoot The Other Node In The Head) is the mechanism Pacemaker uses to ensure a failed or unresponsive node is definitely powered off before resources are started on another node. Without STONITH, split brain can corrupt shared storage.

```bash
# Configure STONITH via IPMI (iDRAC/iLO/IPMI)
# Replace IPs and credentials with your actual IPMI details
pcs stonith create brew-nfs01-ipmi fence_ipmilan \
    ipaddr=10.0.254.11 login=admin passwd=AdminPass \
    pcmk_host_list=brew-nfs01 \
    op monitor interval=60s

pcs stonith create brew-nfs02-ipmi fence_ipmilan \
    ipaddr=10.0.254.12 login=admin passwd=AdminPass \
    pcmk_host_list=brew-nfs02 \
    op monitor interval=60s

# Verify STONITH is enabled
pcs stonith config
pcs property show stonith-enabled
# stonith-enabled: true (default)

# Test STONITH (THIS WILL POWER OFF brew-nfs02!)
# pcs stonith fence brew-nfs02
```

**For lab environments without IPMI:** Disable STONITH (never in production):

```bash
pcs property set stonith-enabled=false
```

### Adding cluster resources

A Pacemaker resource is any service, IP address, or filesystem that the cluster manages.

```bash
# Add a floating IP resource
pcs resource create nfs-vip IPaddr2 ip=10.0.2.100 cidr_netmask=24 \
    op monitor interval=10s

# Add an NFS server resource
pcs resource create nfs-server nfsserver nfs_shared_infodir=/var/lib/nfs/rpc_pipefs \
    op monitor interval=30s

# Add an NFS filesystem export resource
pcs resource create nfs-export exportfs \
    clientspec="10.0.1.0/24" \
    directory=/exports/brewbase-share \
    options="rw,sync,no_subtree_check,root_squash" \
    op monitor interval=30s

# Colocation constraint: nfs-server must run on the same node as nfs-vip
pcs constraint colocation add nfs-server with nfs-vip score=INFINITY

# Ordering constraint: start nfs-vip BEFORE nfs-server
pcs constraint order nfs-vip then nfs-server

# View all resources
pcs resource status
# * nfs-vip    (ocf::heartbeat:IPaddr2):   Started brew-nfs01
# * nfs-server (ocf::heartbeat:nfsserver): Started brew-nfs01

# Move all resources to the other node
pcs node standby brew-nfs01  # moves resources to brew-nfs02
pcs node unstandby brew-nfs01
```

### Windows Server Failover Clustering (WSFC)

WSFC is the Windows equivalent of Pacemaker. It is used for SQL Server Always On Availability Groups, Scale-Out File Server (SOFS), and other Windows services.

```powershell
# Install Failover Clustering feature on both nodes
Install-WindowsFeature Failover-Clustering -IncludeManagementTools

# Validate cluster prerequisites (run before creating cluster)
Test-Cluster -Node brew-fs01, brew-fs02 -Include "Inventory","Network","Storage"
# This runs the full cluster validation wizard and produces a report
# Warnings are acceptable; errors must be resolved before proceeding

# Create the cluster
New-Cluster -Name BREWBASE-FSCLUSTER -Node brew-fs01, brew-fs02 `
    -StaticAddress 10.0.1.90 `  # cluster management IP
    -NoStorage                   # storage added separately

# Check cluster status
Get-Cluster
Get-ClusterNode

# Configure quorum (disk witness is best; file share witness for lab)
Set-ClusterQuorum -Cluster BREWBASE-FSCLUSTER `
    -FileShareWitness "\\brew-dc01\fsw-brewbase-fscluster"

# Add a clustered disk (must be on shared storage, e.g. iSCSI LUN)
Get-ClusterAvailableDisk | Add-ClusterDisk

# Add File Server role
Add-ClusterFileServerRole `
    -Name "BREWBASE-FS" `
    -StaticAddress 10.0.1.91 `     # file server VIP
    -Storage "Cluster Disk 1"

# Verify
Get-ClusterGroup
# Name           OwnerNode    State
# Cluster Group  brew-fs01    Online
# BREWBASE-FS    brew-fs01    Online

# Move the File Server role to the other node
Move-ClusterGroup -Name "BREWBASE-FS" -Node brew-fs02

# Test failover
Stop-ClusterNode -Name brew-fs01 -Wait
Get-ClusterGroup  # BREWBASE-FS should now be on brew-fs02
Start-ClusterNode -Name brew-fs01
```

### Cluster networking requirements

Both Pacemaker and WSFC require dedicated cluster interconnect networks (separate from the data network):
- **Corosync:** Cluster heartbeat network; multicast or unicast; must have sub-10ms latency; must NOT be blocked by firewalls
- **WSFC:** Cluster interconnect (private); iSCSI network (storage); client network (public)

Firewall rules for Pacemaker/Corosync:
```bash
firewall-cmd --add-service=high-availability --permanent
firewall-cmd --reload
# Opens: 2224/tcp (pcsd), 2224/udp (corosync multicast), 5403/tcp (qnetd)
```

Firewall rules for WSFC:
```powershell
# Windows Firewall: cluster communication
netsh advfirewall firewall set rule group="Failover Clusters" new enable=yes
```

## 5. Architecture and working principles

```mermaid
graph TD
    COROSYNC["Corosync\nheartbeat + quorum\n(cluster private net)"]
    PACEMAKER["Pacemaker\nresource manager"]
    STONITH["STONITH\nIPMI fencing\n(hardware power control)"]
    NFS01["brew-nfs01\nRocky Linux"]
    NFS02["brew-nfs02\nRocky Linux"]
    VIP["nfs-vip\n10.0.2.100"]
    NFS_SVC["nfs-server resource"]

    NFS01 <-->|"heartbeat"| COROSYNC
    NFS02 <-->|"heartbeat"| COROSYNC
    COROSYNC --> PACEMAKER
    PACEMAKER -->|"manages"| VIP
    PACEMAKER -->|"manages"| NFS_SVC
    STONITH -->|"fences on failure"| NFS01
    STONITH -->|"fences on failure"| NFS02

    style STONITH fill:#c62828,color:#fff
    style VIP fill:#e65100,color:#fff
```

## 6. Real-world engineering examples

**The Pacemaker cluster that refused to start resources after STONITH was disabled:** A team deployed a two-node Pacemaker cluster in a lab (no IPMI available). They set `stonith-enabled=false` but forgot to also disable `no-quorum-policy=ignore`. With `two_node=1` quorum and no STONITH, Pacemaker refused to start resources on a single surviving node because it could not guarantee the other node was fenced. Fix: in a lab without STONITH, set `pcs property set no-quorum-policy=ignore` in addition to `stonith-enabled=false`.

**The WSFC validation that passed but the cluster still failed:** A team ran `Test-Cluster` with no errors and created the cluster. Within 24 hours, the cluster experienced repeated unexpected failovers. Root cause: the iSCSI network was on the same VLAN as the cluster interconnect, and high iSCSI I/O was causing corosync heartbeat drops. WSFC interpreted these as node failures and triggered failover. Fix: separate the iSCSI network, cluster interconnect, and client network onto distinct VLANs with dedicated NICs.

**The file server role that wouldn't move:** A `Move-ClusterGroup` command hung for 10 minutes. The File Server role had open file handles from a user's workstation. WSFC waited for the connections to drain before moving the role. Fix: either wait for the drain or force-move with `-Wait 0` and disconnect the clients.

## 7. Technical demonstration

```bash
# Full Pacemaker cluster status check
pcs status --full
# Shows: nodes, resources, constraints, properties, failures

# Check resource failure history
pcs resource failcount show nfs-server

# Clear failure counts after investigating
pcs resource cleanup nfs-server

# Verify corosync ring (network communication)
corosync-cfgtool -s
# Printing ring status.
# Local node ID 1
# RING ID 0
#         id      = 10.0.254.21
#         status  = ring 0 active with no faults

# Check quorum
corosync-quorumtool -s
# Quorum information
# ------------------
# Date:             Mon Nov 25 2026
# Quorum provider:  corosync_votequorum
# Nodes:            2
# Node ID:          1
# Ring ID:          1/8
# Quorate:          Yes
# Votequorum information
# ----------------------
# Expected votes:   3
# Highest expected: 3
# Total votes:      3
# Quorum:           2
# Flags:            2Node Quorate WaitForAll
```

## 8. Hands-on lab

**Lab C24-LAB17: Deploy a Pacemaker NFS cluster**

Create a two-node Pacemaker cluster on `brew-nfs01` and `brew-nfs02` with a QDevice on `brew-qdevice`. Add a floating IP, an NFS server resource, and a filesystem export resource with colocation and ordering constraints. Test failover by putting `brew-nfs01` in standby and verifying that NFS clients on `brew-orders01` continue accessing the share.

**Success criteria:**
- `pcs status` shows both nodes Online and all resources Started
- `corosync-quorumtool -s` shows Quorate: Yes even when one node is in standby
- NFS share remains accessible during node standby (at most 2-3 seconds interruption)
- `pcs constraint show` lists the colocation and ordering constraints

## 9. Common mistakes and troubleshooting

| Mistake | Consequence | Fix |
|---|---|---|
| Two_node quorum without STONITH | Split brain: both nodes run resources after network partition | Always enable STONITH when using two_node quorum; use QDevice if STONITH is unavailable |
| Cluster interconnect on same NIC as data traffic | High data traffic causes heartbeat drops → false failovers | Dedicated NIC for corosync heartbeat, separate from client traffic |
| WSFC nodes not in same AD site | Cluster communication is routed across WAN links; high latency causes failovers | WSFC nodes must be in the same LAN or low-latency network; not suitable across WAN |
| Adding a resource without colocation constraint | IP resource and service resource can land on different nodes | Always add colocation INFINITY and ordering constraints for IP+service pairs |

## 10. Best practices

1. **Use QDevice rather than two_node quorum** — a QDevice is a lightweight third participant that enables genuine majority quorum without requiring a full third cluster node.
2. **Always test STONITH before going to production** — run `pcs stonith fence <node>` in a maintenance window to verify fencing works; a Pacemaker cluster where STONITH has never been tested is not fully HA.
3. **Separate cluster interconnect from data networks** — corosync heartbeats must not be dropped by data traffic spikes; use a dedicated NIC or at minimum a separate VLAN with QoS.
4. **Run `Test-Cluster` before creating a WSFC cluster** — WSFC validation catches network, storage, and driver issues that will cause failures after the cluster is created; fix all errors before proceeding.
5. **Monitor `pcs status` as a Prometheus metric** — parse the Pacemaker cluster status in a Prometheus scraper; alert on any resource in failed state or any node offline.

## 11. Knowledge check

1. Corosync and Pacemaker have distinct roles in a Linux cluster:
   a) Corosync manages resources; Pacemaker handles network communication
   b) Corosync provides the cluster transport layer: it manages node membership, sends heartbeats, and maintains quorum; Pacemaker provides the resource management layer: it starts, stops, monitors, and relocates cluster resources (VIPs, services, filesystems) based on the cluster state that Corosync reports; they work together and are both required for a functional Pacemaker cluster
   c) Corosync is the CLI tool; Pacemaker is the daemon
   d) Corosync is used for storage fencing; Pacemaker manages network routing

2. STONITH in Pacemaker serves to:
   a) Monitor the health of cluster resources
   b) Ensure that a failed or unresponsive node is definitely powered off (via IPMI, iDRAC, or a power distribution unit) before resources are started on another node; without STONITH, Pacemaker cannot safely migrate resources because the failed node might still be alive and writing to shared storage, causing data corruption; STONITH transforms "node is unreachable" into "node is definitely offline"
   c) Synchronise data between cluster nodes
   d) Generate automatic failure reports for cluster events

3. A WSFC cluster requires a quorum witness because:
   a) The witness provides additional storage for the cluster
   b) WSFC uses majority quorum: a cluster with 2 nodes has 2 votes, and majority is 2; if one node fails, the surviving node has 1 vote and cannot achieve majority (1 of 2 = 50%, not > 50%), so the cluster stops; a quorum witness (disk witness or file share witness) adds a third vote, making majority 2 of 3; a single node failure (1 node offline) still leaves 2 votes (node + witness), which is a majority; the cluster continues
   c) The witness synchronises cluster databases between nodes
   d) The witness provides STONITH fencing capability

4. The `pcs constraint colocation add nfs-server with nfs-vip score=INFINITY` command:
   a) Requires nfs-server to start before nfs-vip
   b) Requires that nfs-server and nfs-vip always run on the same node; score=INFINITY means this constraint can never be violated; without this, Pacemaker might start nfs-vip on node A and nfs-server on node B, making the NFS service unreachable via the VIP; colocation INFINITY is required any time a resource pair must co-reside
   c) Prevents nfs-server and nfs-vip from running on the same node
   d) Increases the priority of nfs-server to infinity

**Answers:** 1-b, 2-b, 3-b, 4-b

## 12. Practical assignment

1. Write an Ansible playbook that deploys a Pacemaker cluster from scratch on two Rocky Linux nodes: install packages, set the hacluster password, authenticate nodes, create the cluster, enable STONITH (configure a fence_ipmilan resource with variables for each node's IPMI IP), and add a VIP resource and a systemd service resource with colocation and ordering constraints. Make the playbook idempotent (use `pcs cluster status` to skip cluster creation if it already exists).
2. Research SQL Server Always On Availability Groups (AG) on WSFC. How does an AG differ from a traditional WSFC File Server role? What is the AG listener (equivalent to the VIP)? What happens to the AG when the primary replica node fails? What are the network and storage requirements for SQL Server AG? When would you use SQL Server AG versus PostgreSQL streaming replication for Brewbase?
3. Research the difference between active-passive and active-active NFS clustering. The Pacemaker NFS setup in this lesson is active-passive (only one node serves NFS at a time). What is CTDB (Clustered Trivial Database) and how does it enable active-active NFS and SMB (Samba) with a single namespace across multiple nodes? What are the operational trade-offs?

## 13. Lesson summary

Pacemaker (Linux) and WSFC (Windows) are enterprise cluster managers that provide resource orchestration with dependency ordering (constraints), health monitoring, and automatic failover. Corosync handles cluster communication and quorum; Pacemaker manages resource placement. STONITH prevents split brain by ensuring a failed node is powered off before resources are migrated — it is mandatory in production. Two-node clusters require a QDevice or witness to maintain quorum after a single node failure. Colocation and ordering constraints ensure that IP resources and service resources always co-reside and start in the correct order. WSFC requires validation with `Test-Cluster` and a quorum witness; SQL Server Always On Availability Groups build on WSFC for database HA.

## 14. Further learning

- [Pacemaker documentation (ClusterLabs)](https://clusterlabs.org/pacemaker/doc/)
- [RHEL 9 High Availability documentation](https://access.redhat.com/documentation/en-us/red_hat_enterprise_linux/9/html/configuring_and_managing_high_availability_clusters/)
- [Windows Server Failover Clustering](https://learn.microsoft.com/en-us/windows-server/failover-clustering/failover-clustering-overview)
- [SQL Server Always On Availability Groups](https://learn.microsoft.com/en-us/sql/database-engine/availability-groups/windows/overview-of-always-on-availability-groups-sql-server)
