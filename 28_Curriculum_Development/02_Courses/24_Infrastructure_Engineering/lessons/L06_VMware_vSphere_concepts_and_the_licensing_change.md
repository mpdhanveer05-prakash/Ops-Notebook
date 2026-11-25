---
id: C24-L06
title: "VMware vSphere concepts and the licensing change"
course: C24
module: C24-M2
lesson_number: 6
status: draft
validated_on: null
level: intermediate
type: mixed
estimated_minutes: 150
---

## 1. Lesson introduction

VMware vSphere was the dominant enterprise virtualisation platform for two decades. In 2023 Broadcom acquired VMware; in 2024 the product line was restructured into subscription-only bundles, the perpetual licence model was removed and free ESXi was discontinued. Many enterprises are now planning migrations to Hyper-V, Proxmox VE or public cloud. This lesson covers vSphere architecture, compares it with Hyper-V and Proxmox, and walks through a migration approach.

## 2. Prerequisites

- C24-L03: How hypervisors work
- C24-L04: Hyper-V in operation
- C24-L05: KVM, libvirt and Proxmox VE

## 3. Learning objectives

By the end of this lesson you will be able to:

1. Explain the vSphere architecture: ESXi, vCenter, clusters, datastores, distributed switches, HA, DRS and vMotion
2. Map vSphere features to their Hyper-V and Proxmox VE equivalents
3. Summarise the Broadcom licensing and product changes and their effect on home labs and enterprises
4. Outline a migration plan from vSphere to another platform with its risks and conversion steps

## 4. Conceptual explanation

### vSphere architecture overview

VMware vSphere has two layers:
1. **ESXi**: the bare-metal hypervisor (VMkernel). Runs directly on hardware; manages VMs with no OS underneath.
2. **vCenter Server**: the management platform for one or many ESXi hosts. Required for clusters, HA, DRS and vMotion. Runs as a Linux-based virtual appliance (vCSA).

**Key vSphere objects:**
- **Datacenter**: an administrative container
- **Cluster**: a group of ESXi hosts that share resources (HA, DRS enabled at the cluster level)
- **Host**: an individual ESXi server
- **Resource Pool**: sub-division of a cluster's CPU/RAM with guaranteed or limited shares
- **VM**: a virtual machine
- **Template**: a golden image (like a sysprep template on Hyper-V)

### Datastores

A datastore is vSphere's abstraction for a storage volume that holds VM disk files (VMDKs) and ISOs. Types:
- **VMFS** (Virtual Machine File System): a clustered file system on a block device (SAN LUN or local disk) that multiple ESXi hosts can access simultaneously. Supports concurrent VM operations across hosts (required for vMotion).
- **NFS**: a standard NFS share; multiple hosts mount the same share.
- **vSAN**: a hyperconverged storage layer built from local disks in each ESXi host, pooled via software. No external SAN needed.
- **vSAN ESA** (Express Storage Architecture): vSAN in vSphere 8 optimised for NVMe.

Storage policies define which datastores a VM can use, based on performance and availability tags.

### Networking: standard and distributed switches

**Standard switch (vSS)**: configured per ESXi host. Each host has its own independent vSwitch configuration.

**Distributed switch (vDS)**: configured at the vCenter level and pushed to all hosts in a cluster. Changes apply uniformly; port groups and VLAN assignments are consistent across hosts — required for consistent vMotion networking.

Both support: port groups, VLANs (trunking and access), NIC teaming (active/standby, LACP), and traffic shaping.

### HA (High Availability)

vSphere HA monitors all VMs in a cluster. When an ESXi host fails (stops responding), HA restarts the VMs from that host on surviving hosts. No live migration; the VMs restart (brief downtime).

Configuration:
- **Admission control**: reserves capacity for HA failover (e.g., one host's worth of resources)
- **Restart priority**: critical VMs restart before low-priority ones
- **Heartbeat datastores**: secondary heartbeat path via shared datastore (not just the network)
- **Response time**: default 12 seconds to declare a host failed; tunable

### DRS (Distributed Resource Scheduler)

DRS monitors CPU and memory utilisation across a cluster and vMotions VMs between hosts to balance load. Operates in three modes:
- **Manual**: recommends vMotions; administrator approves
- **Partially automated**: places VMs automatically on power-on; vMotion recommendations require approval
- **Fully automated**: vMotions automatically to maintain balance

DRS also manages power (DPM): powers off lightly loaded hosts and vMotions VMs onto fewer hosts during quiet periods.

### vMotion

vMotion is VMware's live migration technology (equivalent to Hyper-V Live Migration). Moves a running VM from one ESXi host to another with zero downtime from the guest's perspective.

**vMotion requirements:**
- Shared storage (VMFS or NFS datastore accessible from both hosts)
- Compatible CPU features (or use Enhanced vMotion Compatibility — EVC — to mask features)
- Dedicated vMotion VMkernel port (minimum 1 GbE; 10 GbE recommended for large VMs)
- vCenter (vMotion requires vCenter; ESXi alone cannot vMotion)

**Storage vMotion**: migrates a VM's disk files between datastores while the VM runs — no live migration of the host, just the storage. Useful for evacuating a datastore before decommission.

### Feature equivalence table

| vSphere | Hyper-V | Proxmox VE |
|---|---|---|
| ESXi (hypervisor) | Hyper-V role | Proxmox VE (KVM) |
| vCenter | SCVMM / Windows Admin Center | Proxmox web UI / API |
| vMotion (live migration) | Hyper-V Live Migration | KVM live migration (virsh migrate) |
| Storage vMotion | Hyper-V Storage Migration | Proxmox storage migration |
| HA (host fail restart) | Failover Clustering | Proxmox HA with fencing |
| DRS (auto-balancing) | — (Cluster Aware Updating only) | — (manual or third-party) |
| VMFS datastore | Cluster Shared Volumes (CSV) | Shared storage in Proxmox cluster |
| vSAN | Storage Spaces Direct (S2D) | Ceph (Proxmox integration) |
| Distributed switch | Hyper-V extensible switch (Cisco ACI plug-in) | Linux bridge / OVS in Proxmox |
| vSphere HA admission control | — | Proxmox HA resource limits |
| Snapshot | Checkpoint | Snapshot (via qm/pct) |
| OVF template | Hyper-V Export | Proxmox template (.tar.gz) |

**Note on DRS:** Neither Hyper-V nor Proxmox has an equivalent to vSphere DRS (automated VM balancing across hosts). This is a genuine capability gap; administrators must balance manually or use third-party tools.

### Broadcom licensing changes (2023–2024)

**Before (VMware era):**
- Perpetual licences for vSphere (per-socket or per-CPU)
- Free ESXi Hypervisor (no vCenter, limited API, single host)
- vSphere Essentials (for SMB, perpetual, limited to 3 hosts)
- Workstation and Fusion (perpetual purchase)

**After (Broadcom era, effective 2024):**
- All commercial products are subscription-only bundles (VMware Cloud Foundation, VMware vSphere Foundation)
- Standalone vSphere perpetual licences no longer sold
- Free ESXi was initially discontinued entirely
- **ESXi 8.0 U3e** (released 2024) restored a limited free version: 8-core/8-vCPU cap per VM; no vCenter; no API; no vMotion; suitable only for home labs, not production
- VMware Workstation Pro and VMware Fusion Pro: now free downloads for personal use via the Broadcom developer portal (requires registration; subject to change)

**Impact on enterprises:**
- Licence costs for existing installations increasing 3–5× under subscription bundles
- Many organisations running vSphere Essentials or standalone ESXi must either pay significantly more or migrate
- VMware Hands-on Labs remain free and are the recommended way to explore vSphere without a lab setup

**Impact on home labs:**
- Free ESXi (8.0 U3e, limited) returned; Workstation Pro free for personal use
- Proxmox VE is the main alternative; KVM/libvirt for Linux-only labs

### Migration from vSphere to another platform

A migration has four steps:

**1. Inventory and assessment**
```bash
# Export VM list from vCenter via PowerCLI
Get-VM | Select-Object Name, GuestId, NumCpu, MemoryGB, PowerState | Export-Csv vms.csv
```

**2. Convert disk format**
VMware VMDKs must be converted to VHDX (Hyper-V) or qcow2 (KVM). Both can be done with `qemu-img`:
```bash
# Convert VMDK to qcow2 (for KVM/Proxmox)
qemu-img convert -f vmdk -O qcow2 vm-disk-flat.vmdk vm-disk.qcow2

# Convert VMDK to VHDX (for Hyper-V)
qemu-img convert -f vmdk -O vhdx vm-disk-flat.vmdk vm-disk.vhdx
```

**Note:** Use the `-flat.vmdk` file (the data file), not the descriptor `.vmdk`.

**3. Driver installation (before or after conversion)**
VMware VMs have VMware Tools and VMware SCSI/NIC drivers. These do not exist on KVM or Hyper-V. For Linux guests:
- Install virtio drivers before migration (while still running on VMware): `dnf install virtio-win` or add the virtio kernel modules
- For Windows guests: inject Hyper-V Integration Services or Red Hat VirtIO drivers into the VMDK before converting (using `virtio-win-preinstall.ps1` or Hyper-V's driver injection tool)

**4. Test and validate**
- Boot the converted VM; verify network, storage and applications
- Run application health checks; compare performance baseline
- Migrate non-critical VMs first (canary); then production in waves

**Key risks:**
| Risk | Mitigation |
|---|---|
| VMware Tools left in guest | Uninstall VMware Tools before or immediately after migration; they conflict with virtio drivers |
| CPU features mismatch | Enable EVC on vSphere source and use processor compatibility mode on Hyper-V destination |
| Application licensing tied to VM UUID | Re-register licences after migration |
| Snapshot chains not merged | Merge all snapshots before export; `qemu-img convert` can flatten chains |

## 5. Architecture and working principles

```mermaid
graph TD
    VCENTER["vCenter Server (appliance)\n(cluster management, HA, DRS)"]
    ESXi1["ESXi Host 1\n(brew-esxi01)"]
    ESXi2["ESXi Host 2\n(brew-esxi02)"]
    SHARED["Shared Datastore\n(VMFS on SAN or NFS)"]
    VM1["VM: orders-api"]
    VM2["VM: inventory-api"]

    VCENTER --> ESXi1 & ESXi2
    ESXi1 --> VM1 & SHARED
    ESXi2 --> VM2 & SHARED
    VM1 -.vMotion.-> VM2

    style VCENTER fill:#1565c0,color:#fff
    style SHARED fill:#34a853,color:#fff
```

## 6. Real-world engineering examples

**The Broadcom renewal that triggered a migration project:** A UK logistics company received their first post-Broadcom vSphere renewal quote in early 2025: 4× their previous annual cost for the subscription bundle. The company had 180 VMs across 12 ESXi hosts running vSphere Essentials. The migration project ran for 8 months: inventory assessment (Month 1), Proxmox POC (Months 2–3), pilot migration of 20 non-critical VMs (Month 4), production migration in waves (Months 5–7), decommission and final validation (Month 8). Total savings over 5 years: £340,000. Total migration cost: £80,000 in engineering time.

**The VMware Tools conflict on KVM:** A team migrated 15 Linux VMs from VMware to KVM by converting the VMDKs without uninstalling VMware Tools first. All VMs booted but had severe network performance issues: 10 Mbps instead of 1 Gbps. The VMware NIC driver (vmxnet3) was still loaded and conflicting with the virtio-net driver. Fix: boot each VM in single-user mode, remove vmxnet3, install virtio, regenerate initramfs.

**The vCenter that became a SPOF:** A company ran a 2-host vSphere cluster with vCenter on one of the hosts. When that host failed, vCenter went down, and HA could not restart any VMs (HA requires vCenter to initiate restarts). The other host sat idle. Fix: deploy vCenter on an external platform (a Proxmox VM acting as the vCenter host), so vCenter is not affected by an ESXi failure.

## 7. Technical demonstration

```bash
# vSphere lab: use the free VMware Hands-on Labs
# URL: https://labs.hol.vmware.com
# No registration required for public HOL access;
# free registration gives access to more labs and saves progress

# In the HOL environment, explore with PowerCLI:
# (PowerCLI is pre-installed in the HOL Windows VMs)

# Connect to vCenter
Connect-VIServer -Server vcsa.corp.local -User administrator@vsphere.local -Password VMware1!

# List VMs and their host
Get-VM | Select-Object Name, PowerState, @{N='Host';E={$_.VMHost.Name}}

# Check HA configuration
Get-Cluster | Select-Object Name, HAEnabled, DrsEnabled, DrsAutomationLevel

# View current DRS recommendations
Get-DrsRecommendation | Select-Object VirtualMachine, SourceHost, DestinationHost, Reason

# Perform vMotion to a specific host
Move-VM -VM "web-01" -Destination (Get-VMHost "esxi-02.corp.local")

# Convert a VMDK (outside the HOL, on a Linux host)
# Step 1: Export VM from vCenter as OVF (using the web client Export OVF Template)
# Step 2: Identify the flat VMDK
ls *.vmdk  # find the *-flat.vmdk file

# Step 3: Convert to qcow2
qemu-img info web-01-disk.vmdk  # check disk format
qemu-img convert -p -f vmdk -O qcow2 web-01-disk-flat.vmdk web-01.qcow2

# Step 4: Verify
qemu-img info web-01.qcow2
```

## 8. Hands-on lab

**Lab C24-LAB06: Explore vSphere in a hosted lab and plan a migration** (browser lab)

1. In a free VMware Hands-on Lab: inspect a cluster's HA configuration, observe DRS recommendations, and perform a vMotion between two ESXi hosts.
2. On the lab host: convert an exported OVF/VMDK appliance disk to qcow2 with `qemu-img` and boot it on KVM.
3. Write a one-page migration plan for Brewbase's 30 VMs from vSphere to Proxmox VE, covering: inventory assessment, driver preparation, conversion approach, migration waves and rollback plan.

**Success criteria:**
- Screenshots (or notes) from HOL showing: cluster HA settings, a vMotion operation, and datastore usage
- Converted qcow2 disk boots successfully as a KVM VM
- Migration plan covers all four steps (inventory, convert, driver, test) with explicit handling of VMware Tools removal

## 9. Common mistakes and troubleshooting

| Mistake | Consequence | Fix |
|---|---|---|
| Converting the VMDK descriptor file instead of the flat VMDK | `qemu-img convert` fails or produces a corrupt image | Use the `-flat.vmdk` file; check with `qemu-img info` |
| Leaving VMware Tools installed in migrated Linux VMs | VMware NIC/disk drivers conflict with virtio; network performance degraded | Uninstall VMware Tools before or immediately after migration; install virtio drivers |
| Using ESXi alone (no vCenter) for HA | HA requires vCenter; a host failure causes VMs to stay down | vCenter is mandatory for HA and DRS; factor this cost into the platform decision |
| Not merging snapshot chains before export | Export includes all delta disks; conversion produces incorrect disk | Merge all snapshots in vCenter before exporting: VM → Snapshots → Delete All Snapshots |

## 10. Best practices

1. **Inventory before migration** — export VM list with PowerCLI; record GuestOS, tools version, driver types and open VMware support tickets; surprises cost time.
2. **Convert non-critical VMs first** — build confidence and find driver issues before touching production.
3. **Uninstall VMware Tools before converting** — cleaner migration; no driver conflicts; easier to debug on the new platform.
4. **Plan for vCenter licensing separately** — if keeping vSphere, vCenter is now subscription-only and must be budgeted.
5. **VMware Hands-on Labs for vSphere practice** — no cost, no setup, full cluster features; the right tool for learning vSphere without a lab licence.

## 11. Knowledge check

1. vSphere DRS in Fully Automated mode does what that neither Hyper-V nor Proxmox VE offers natively?
   a) It automatically backs up VMs
   b) It continuously monitors CPU and memory utilisation across all hosts in a cluster and automatically vMotions VMs to maintain load balance — without administrator intervention; this is a genuine feature gap in the open-source hypervisor ecosystem; Hyper-V and Proxmox have no equivalent (live load balancing is available in Proxmox only through third-party products or manual operations)
   c) It automatically installs OS patches on VMs
   d) It manages VM templates and deploys new VMs automatically

2. The Broadcom acquisition's most significant change for enterprises with existing vSphere perpetual licences was:
   a) The acquisition doubled ESXi performance
   b) Perpetual licences can still be used but new purchases are subscription-only bundles; for enterprises renewing support, the subscription bundle pricing (VMware Cloud Foundation or VMware vSphere Foundation) is significantly higher than the previous perpetual licence + support cost — many enterprises reported 3–5× cost increases at first renewal, triggering migrations
   c) VMware vCenter was open-sourced
   d) ESXi 8.0 U3e is free for all use

3. `qemu-img convert -f vmdk -O qcow2` converts a VMDK to qcow2 by:
   a) Running the VM on KVM briefly to migrate its data
   b) Reading the VMDK's raw sector data and writing it to a new qcow2 file — including resolving any VMDK extent map to produce a flat image; thin-provisioned VMDKs result in a sparse qcow2 (only written blocks are stored); if the VMDK has snapshots, the flat VMDK already contains the merged data (use the `-flat.vmdk` file); the qcow2 is equivalent in content to the original VMDK but uses QEMU's native format
   c) Downloading a VMDK from vCenter and re-uploading to KVM
   d) Converting only the VM's metadata, not the disk data

4. vSphere HA differs from Pacemaker-based clustering in that:
   a) vSphere HA can achieve zero-downtime failover
   b) vSphere HA fails over entire VMs (restarts them on surviving hosts after the original host fails) — it is infrastructure-level protection that works for any VM regardless of the application running inside; Pacemaker is application-level clustering that monitors services and can fail over faster but requires explicit resource configuration per service; HA has downtime (VM restart, typically 1–3 minutes); Pacemaker can achieve sub-second failover for configured services
   c) Pacemaker requires shared storage; HA does not
   d) vSphere HA does not require vCenter

**Answers:** 1-b, 2-b, 3-b, 4-b

## 12. Practical assignment

1. Using the VMware Hands-on Labs (or a vSphere evaluation environment), perform a vMotion migration of a VM between hosts, then perform a Storage vMotion to move its disk to a different datastore. Record the commands (PowerCLI) and time taken for each operation.
2. Write a migration runbook for migrating a Brewbase Windows Server VM (IIS web server, Windows Server 2025) from VMware vSphere to Proxmox VE. Include: pre-migration steps (snapshot state, VMware Tools), disk conversion command, Windows driver injection steps, post-migration verification checks, and rollback procedure.
3. Research vSAN vs Ceph (Proxmox integration). Both are hyperconverged storage. What are the minimum node and disk requirements for each? How do they handle a disk failure? What is the cost difference? Write a comparison table with a recommendation for a 3-node Proxmox cluster replacing a 3-node vSAN cluster.

## 13. Lesson summary

VMware vSphere (ESXi + vCenter) dominated enterprise virtualisation for two decades, with features like HA, DRS and vMotion not fully replicated in open-source alternatives. The 2023–2024 Broadcom restructuring — subscription-only pricing, free ESXi discontinued then partially restored with limits — has driven many enterprises to evaluate Proxmox VE, Hyper-V or cloud migration. Migration from vSphere requires disk format conversion (VMDK → qcow2 or VHDX), driver preparation (remove VMware Tools, install virtio or Hyper-V Integration Services) and careful snapshot management. DRS (auto-load-balancing) remains a genuine vSphere advantage over Proxmox and Hyper-V. VMware Hands-on Labs provide free browser-based access to full vSphere features for learning and assessment.

## 14. Further learning

- [VMware Hands-on Labs](https://labs.hol.vmware.com) — free browser-based vSphere lab access
- [PowerCLI documentation](https://developer.vmware.com/powercli) — vSphere automation
- [qemu-img manual](https://qemu-project.gitlab.io/qemu/tools/qemu-img.html)
- [Proxmox VE migration guide](https://pve.proxmox.com/wiki/Migrate_to_Proxmox_VE)
