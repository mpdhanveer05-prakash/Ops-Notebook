---
id: C24-L18
title: "Disaster recovery engineering"
course: C24
module: C24-M6
lesson_number: 18
status: draft
validated_on: null
level: advanced
type: hands-on
estimated_minutes: 180
---

## 1. Lesson introduction

A disaster is a failure event that overwhelms local HA mechanisms — a data centre fire, a building flood, a region-wide power outage. Disaster recovery (DR) is the plan and infrastructure to restore services at an alternate site when the primary site is unrecoverable. This lesson covers DR strategies, Hyper-V Replica and Proxmox replication for VM-level DR, and the most important practice that separates real DR capability from a plan on paper: the DR exercise.

## 2. Prerequisites

- C24-L16: High availability design and floating addresses
- C24-L04: Hyper-V in operation
- C24-L05: KVM, libvirt and Proxmox VE

## 3. Learning objectives

By the end of this lesson you will be able to:

1. Define RTO, RPO, and MTTR, and distinguish between warm standby, cold standby, and pilot light DR strategies
2. Configure Hyper-V Replica between two sites for VM-level replication
3. Configure Proxmox storage replication between two nodes
4. Plan and conduct a DR exercise for the Brewbase estate

## 4. Conceptual explanation

### DR strategies

**Cold standby (backup and restore):** No running infrastructure at the DR site. DR is activated by spinning up infrastructure from scratch and restoring backups. Cheapest; highest RTO (days to weeks). Appropriate for internal systems with low business impact.

**Pilot light:** Minimal infrastructure running at the DR site — typically the data tier only (databases replicated). On DR activation, additional compute is provisioned and the application layer is started. RTO of hours. Appropriate for applications where data is the critical asset.

**Warm standby:** A reduced-capacity replica of the production environment runs at the DR site and is kept synchronised via replication. On DR activation, the standby is scaled up to full capacity. RTO of minutes to hours. The most common enterprise DR posture.

**Hot standby (active-active):** Full capacity at both sites simultaneously, serving live traffic. Near-zero RTO (seconds). Highest cost. Appropriate for mission-critical services (payment processing, real-time trading).

For Brewbase:
- Orders API: **warm standby** at DC2 (RPO = 15 min, RTO = 2 hours)
- Website: **warm standby** at DC2 (RPO = 1 hour, RTO = 4 hours)
- Internal tools: **cold standby** (backup + restore)

### RTO, RPO, MTTR

| Metric | Meaning | Measured by |
|---|---|---|
| RPO | Maximum data loss (time) | Replication interval or backup frequency |
| RTO | Maximum recovery time | Time from disaster declaration to service restoration |
| MTTR | Mean time to recover (average across all incidents, not worst case) | Average measured recovery time over history |

### Hyper-V Replica

Hyper-V Replica replicates VMs from a primary host to a replica host asynchronously. The replica host maintains a copy of the VM that is 30 seconds to 15 minutes behind the primary (configurable replication interval).

```powershell
# Step 1: Enable Hyper-V Replica on the REPLICA host (brew-hvhost02 at DC2)
# In Hyper-V Manager → Hyper-V Settings → Replication Configuration
# Or PowerShell:
Set-VMReplicationServer -ReplicationEnabled $true `
    -AllowedAuthenticationType Kerberos `
    -KerberosAuthorizationPort 80 `
    -DefaultStorageLocation "D:\HyperV-Replicas"

# If using HTTPS (certificate authentication):
Set-VMReplicationServer -ReplicationEnabled $true `
    -AllowedAuthenticationType Certificate `
    -CertificateAuthorizationPort 443 `
    -DefaultStorageLocation "D:\HyperV-Replicas"

# Step 2: Configure replication for a VM on the PRIMARY host (brew-hvhost01 at DC1)
Enable-VMReplication -VMName "brew-orders01" `
    -ReplicaServerName "brew-hvhost02.brewbase.local" `
    -ReplicaServerPort 80 `
    -AuthenticationType Kerberos `
    -ReplicationFrequencySec 30 `
    -RecoveryHistory 2  # number of additional recovery points (0-24)

# Step 3: Initial replication (copy the VM to the replica host)
Start-VMInitialReplication -VMName "brew-orders01"
# This transfers the full VHDX to the replica host — may take hours for large VMs
# Monitor progress:
Get-VMReplication -VMName "brew-orders01"

# Check replication health
Get-VMReplication | Select-Object VMName, State, Health, LastReplicationTime
# VMName          State       Health  LastReplicationTime
# brew-orders01   Replicating Normal  11/25/2026 02:30:01
```

**Failover procedure:**

```powershell
# PLANNED FAILOVER (graceful; switches primary and replica roles)
# Run on the PRIMARY host
Start-VMFailover -VMName "brew-orders01" -Prepare
# Then on the REPLICA host:
Start-VMFailover -VMName "brew-orders01"
# Start the VM on the replica host
Start-VM -VMName "brew-orders01"

# UNPLANNED FAILOVER (primary site is down; run on REPLICA host)
Start-VMFailover -VMName "brew-orders01"
Start-VM -VMName "brew-orders01"
# (The VM starts from the latest replication point)

# Verify the VM started
Get-VM -VMName "brew-orders01" -ComputerName brew-hvhost02 | Select-Object Name, State

# After failover: change DNS to point to DC2 IP addresses
# (Or use a DNS alias record that is updated as part of the DR runbook)
```

**Replication health monitoring:**

```powershell
# PowerShell: check all VMs with replication enabled
Get-VMReplication | Where-Object {$_.Health -ne "Normal"} |
    Select-Object VMName, State, Health, LastReplicationTime, LastReplicationError

# Alert if any replication is overdue (last replication > 15 minutes ago)
$threshold = (Get-Date).AddMinutes(-15)
Get-VMReplication | Where-Object {
    $_.State -eq "Replicating" -and $_.LastReplicationTime -lt $threshold
} | ForEach-Object {
    Write-Warning "REPLICATION OVERDUE: $($_.VMName) last replicated $($_.LastReplicationTime)"
}
```

### Proxmox storage replication

Proxmox replication uses ZFS send/receive to replicate VM disks to a remote Proxmox node. It is integrated into the Proxmox cluster but can also work between standalone nodes.

```bash
# Proxmox Web UI: Datacenter > Replication > Add
# Or via CLI:

# Add a replication job for VM 101 to target node pve02
# Schedule: every 15 minutes, target: pve02, disable on job failure
pvesm add dir backup --path /backups  # ensure target storage exists

# CLI replication configuration
# (In Proxmox, storage replication is typically configured via the Web UI
#  or the pvesr command)

# Check replication status
pvesr list
# VMID  Enabled  Schedule  Target  Job-ID  Next  State
# 101   1        */15      pve02   101-0   ...   OK

# Trigger an immediate replication sync
pvesr run 101-0

# View replication job details
pvesr show 101-0

# Manual ZFS snapshot (what Proxmox replication does under the hood)
zfs snapshot rpool/data/vm-101-disk-0@replication
zfs send rpool/data/vm-101-disk-0@replication | \
    ssh root@pve02 "zfs receive rpool/data/vm-101-disk-0"
```

**DR failover with Proxmox replication:**

```bash
# On pve02 (DR site): start the replicated VM
# Note: the VM config file is NOT replicated automatically; keep a copy on pve02
# or restore it from backup

# Check if the disk snapshot exists on pve02
ssh pve02 "zfs list rpool/data/vm-101-disk-0 2>/dev/null"

# Start the VM on pve02 (VM config must already exist)
ssh pve02 "qm start 101"
```

### DR exercise planning

A DR exercise is a planned, controlled test of the DR plan. Categories:

**Tabletop exercise:** Stakeholders walk through the DR plan in a meeting room. No actual failover. Identifies gaps in the plan without service impact. Run quarterly.

**Failover exercise:** Actual failover of non-production or low-impact services to the DR site. Validates the technical procedure. Run annually at minimum.

**Full DR exercise:** Complete failover of all services to the DR site, including production traffic. Validates RTO and RPO under realistic conditions. Run annually for critical services; requires business stakeholder approval.

**DR exercise runbook (excerpt):**

```markdown
## Brewbase DR Exercise Runbook — DC1 Total Loss Scenario

### Pre-exercise checklist
- [ ] Confirm replication health for all VMs (Get-VMReplication — all Normal)
- [ ] Confirm DC2 capacity can serve full production load
- [ ] Notify stakeholders (email: "Planned DR exercise, potential 15-min interruption")
- [ ] Confirm backup completed last night
- [ ] Have rollback plan ready (re-enable replication from DC2 → DC1)

### Failover sequence (order matters)
1. Fail over brew-dc02 (AD secondary DC at DC2 — already a secondary; no action needed)
2. Fail over brew-db01 (PostgreSQL — trigger patroni failover to DC2 replica)
3. Fail over brew-orders01 (Hyper-V Replica — Start-VMFailover)
4. Fail over brew-web01, brew-web02 (Hyper-V Replica)
5. Update DNS: change A records for orders.brewbase.local, app.brewbase.local to DC2 IPs
6. Fail over brew-proxy01 (HAProxy — Hyper-V Replica or restart on DC2)

### Validation checklist
- [ ] orders.brewbase.local resolves to DC2 IP from external DNS tester
- [ ] Place a test order on the website; confirm it appears in the database on DC2
- [ ] Run automated smoke test suite against DC2 endpoints
- [ ] Measure RTO: time from "disaster declared" to "smoke tests passed"

### Failback procedure
- [ ] Re-enable replication DC2 → DC1 (reverse direction)
- [ ] Wait for DC1 to be fully synchronised
- [ ] Planned failover back to DC1 (reverse the sequence above)
- [ ] Verify replication resumes DC1 → DC2
```

## 5. Architecture and working principles

```mermaid
graph TD
    DC1["DC1 — Primary site\nbrew-hvhost01\nbrew-orders01, brew-web01/02"]
    DC2["DC2 — DR site\nbrew-hvhost02\n(replicated VMs, offline)"]
    REP["Hyper-V Replica\n30s replication\n(async)"]
    DNS_UPD["DNS update\n(manual or scripted\nduring DR exercise)"]
    CLIENTS["External clients"]

    DC1 -->|"async replication"| REP
    REP --> DC2
    DNS_UPD -->|"point records to DC2"| CLIENTS
    CLIENTS -->|"normal"| DC1
    CLIENTS -.->|"after failover"| DC2

    style DC2 fill:#546e7a,color:#fff
    style REP fill:#1565c0,color:#fff
```

## 6. Real-world engineering examples

**The DR plan that required a dependency that didn't exist at DC2:** A retailer's DR plan listed "start the application server" as step 7. When they executed the plan, they discovered the application required a licence server that existed only at DC1. The licence server was not in the DR plan. DR failed. Fix: document all dependencies in the runbook; run a tabletop exercise that walks through each step asking "what does this require and does that requirement exist at DC2?"

**The replication that stopped 3 days before the disaster:** Hyper-V Replica had been failing for 72 hours due to a certificate expiry on the replica host. No one was monitoring replication health. When DC1 was lost (flooding), the most recent replica was 3 days old. Fix: monitor `Get-VMReplication` health in Prometheus or at minimum send a daily email/Slack report of replication status.

**The DR exercise that took twice the planned RTO:** A team planned a 2-hour RTO. The DR exercise took 4 hours. Root causes: (1) the DNS change required manual sign-off from a network engineer who was not contacted in advance; (2) the HAProxy config file on the DR replica was 2 versions old because the config synchronisation job had been failing; (3) the smoke test script had a hardcoded DC1 IP. Fix: automate DNS updates as part of the failover runbook; use Ansible to synchronise HAProxy config; replace hardcoded IPs with DNS names in test scripts.

## 7. Technical demonstration

```powershell
# Full Hyper-V Replica status check and failover simulation

# Check all replications
Get-VMReplication -ComputerName brew-hvhost01 | 
    Format-Table VMName, State, Health, ReplicationMode, LastReplicationTime -AutoSize

# Simulate: planned failover (run on primary)
# (In a real exercise: notify stakeholders, then proceed)
Start-VMFailover -VMName "brew-orders01" -Prepare
# This disables replication and prepares the VM for failover

# On replica host: start the VM
Start-VMFailover -VMName "brew-orders01" -ComputerName brew-hvhost02
Start-VM -VMName "brew-orders01" -ComputerName brew-hvhost02

# Measure failover time
$start = Get-Date
Start-VMFailover -VMName "brew-orders01" -ComputerName brew-hvhost02
$end = Get-Date
"Failover completed in $([int]($end - $start).TotalSeconds) seconds"
```

## 8. Hands-on lab

**Lab C24-LAB18: Configure and test Hyper-V Replica**

Configure Hyper-V Replica for `brew-orders01` from `brew-hvhost01` (DC1) to `brew-hvhost02` (DC2). Complete the initial replication. Run a planned failover test: start the VM on the replica host, verify it boots and the application is accessible, then fail back to the primary. Document the RTO (time from "failover initiated" to "VM accessible at DC2").

**Success criteria:**
- `Get-VMReplication` shows State: Replicating, Health: Normal
- Planned failover completes without errors
- VM starts on brew-hvhost02 and responds to ping within 60 seconds of Start-VM
- Measured RTO documented in `dr-exercise-results.md`

## 9. Common mistakes and troubleshooting

| Mistake | Consequence | Fix |
|---|---|---|
| Not monitoring replication health | Replication silently fails; disaster occurs against stale replica | Monitor `Get-VMReplication` health daily; alert on Health != Normal or LastReplicationTime > 30 minutes |
| DR runbook not tested | Unknown dependencies or stale config cause DR exercise to fail | Run tabletop annually; run full DR exercise annually; update runbook after each exercise |
| DNS TTL not lowered before DR exercise | DNS changes take hours to propagate globally after failover | Lower DNS TTL to 60 seconds 48 hours before a planned DR exercise; restore after |
| Reverse replication not configured | Failback requires full re-synchronisation (hours for large VMs) | Configure reverse replication as part of the initial DR setup; test failback in exercises |

## 10. Best practices

1. **Treat the DR exercise as a production deployment** — have a rollback plan, notify stakeholders, monitor for impact during the exercise.
2. **Automate DNS failover** — a DNS change that requires human approval has an RTO measured in hours; for a 2-hour RTO, DNS failover must be scripted and require only one approval.
3. **Replicate configuration as well as data** — VM disk replication does not replicate HAProxy config, DNS zone records, or application configuration; use Ansible or a Git repository to maintain configuration that can be applied to the DR site.
4. **Measure and graph RTO at every exercise** — data growth and infrastructure changes affect RTO; measuring each exercise creates a trend; a rising RTO graph is an early warning before you exceed your SLA.
5. **Keep the DR runbook in a location accessible without DC1** — a runbook stored only in DC1's internal wiki is unavailable when DC1 is the disaster.

## 11. Knowledge check

1. Warm standby differs from cold standby DR in that:
   a) Warm standby uses warmer hardware
   b) In warm standby, a reduced-capacity replica of the environment runs at the DR site and is continuously synchronised via replication; activation (DR failover) requires scaling up capacity and updating routing, but data is current; cold standby has no running infrastructure at the DR site — activation requires provisioning infrastructure from scratch and restoring backups, with RTO measured in days rather than hours; warm standby costs more but provides dramatically shorter RTO
   c) Warm standby is used only for databases
   d) Warm standby requires the same capacity at both sites as hot standby

2. Hyper-V Replica's `RecoveryHistory` parameter controls:
   a) How many days of backups are kept
   b) The number of additional recovery points retained beyond the latest replicated state; with RecoveryHistory=2, Hyper-V keeps the current state plus 2 older snapshots (taken on the configured interval), allowing recovery to a point before the most recent replication, which is useful if data corruption or ransomware was replicated to the DR site along with the production data; more recovery history consumes more storage on the replica host
   c) How long the initial replication takes
   d) The frequency of replication health reports

3. The most common reason a DR exercise RTO exceeds the planned target is:
   a) The replication software has bugs
   b) Undocumented dependencies or stale configuration discovered during execution: a service that requires a licence server not present at DR, a configuration file that was last synchronised months ago, hardcoded IP addresses in scripts, a DNS change requiring an approval chain not included in the runbook, or a person-dependent step where the required person is unavailable; these can be found and fixed only through regular DR exercise execution and runbook updates
   c) The DR site has slower hardware than production
   d) Network bandwidth between sites is insufficient for the failover

4. Proxmox storage replication uses ZFS send/receive under the hood, which means:
   a) It only works with virtual disks stored on a ZFS pool; VMs on LVM or directory storage cannot be replicated; the replication sends ZFS snapshots incrementally (only the changes since the last snapshot are sent), making ongoing replication traffic much smaller than the full disk size; this also means the first replication (the initial send of the full snapshot) is the most time-consuming and storage-intensive
   b) It can replicate any storage type
   c) It requires a Proxmox Backup Server
   d) It is slower than Hyper-V Replica for the same workload

**Answers:** 1-b, 2-b, 3-b, 4-b

## 12. Practical assignment

1. Write a PowerShell DR automation script for Brewbase: given a list of VM names and a target Hyper-V host (at DC2), the script should: check that all VMs have healthy replication, perform a planned failover for each VM in the correct dependency order (database first, then application, then web), start each VM and wait for it to respond to a TCP port check (port 5432 for the database, 80 for the web servers), update a DNS record (using `Set-DnsServerResourceRecord`) for each service to the DC2 IP, and report the total RTO (time from start to all services responding).
2. Research VCSA (vCenter Server Appliance) Site Recovery Manager (SRM) as a commercial DR orchestration tool. How does SRM compare to manual Hyper-V Replica failover? What is a Protection Group and a Recovery Plan in SRM? What additional automation does SRM provide (network mapping, IP customisation, test mode)? Is SRM appropriate for Brewbase's budget?
3. Design a DR exercise schedule for Brewbase over a 12-month period. Include: monthly tabletop exercises for the operations team, quarterly non-production failover tests for the orders system, and one annual full DR exercise. For each exercise type, specify: who must participate, what systems are included, what success criteria are measured, how results are documented, and how the runbook is updated.

## 13. Lesson summary

DR strategies range from cold standby (backup + restore, highest RTO) to hot standby (active-active, near-zero RTO); warm standby (replicated standby, hours RTO) is the most common enterprise posture. Hyper-V Replica provides async VM replication with configurable intervals (30s–15min) and recovery history; failover is a PowerShell command. Proxmox storage replication uses ZFS incremental snapshots for VM disk replication between nodes. The DR exercise is what transforms a DR plan into a proven capability; undocumented dependencies, stale configuration, and manual approval chains are discovered only through execution. DNS failover automation and configuration synchronisation are the most common RTO failures in DR exercises.

## 14. Further learning

- [Hyper-V Replica documentation](https://learn.microsoft.com/en-us/windows-server/virtualization/hyper-v/manage/set-up-hyper-v-replica)
- [Proxmox storage replication documentation](https://pve.proxmox.com/wiki/Storage_Replication)
- [NIST SP 800-34 Contingency Planning Guide](https://csrc.nist.gov/publications/detail/sp/800-34/rev-1/final)
- [Disaster Recovery Testing Best Practices (Veeam)](https://www.veeam.com/blog/how-to-test-your-disaster-recovery-plan.html)
