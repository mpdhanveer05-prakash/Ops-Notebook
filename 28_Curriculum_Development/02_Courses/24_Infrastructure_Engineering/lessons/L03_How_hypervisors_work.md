---
id: C24-L03
title: "How hypervisors work"
course: C24
module: C24-M2
lesson_number: 3
status: draft
validated_on: null
level: intermediate
type: concept
estimated_minutes: 120
---

## 1. Lesson introduction

A hypervisor creates the illusion that multiple independent computers exist on a single piece of hardware. This lesson explains how that illusion is maintained — hardware-assisted virtualisation, memory translation, synthetic devices, overcommit and live migration — and compares the architectures of Hyper-V, KVM and VMware ESXi. Understanding the internals explains why hypervisors behave as they do under load and why snapshots are not backups.

## 2. Prerequisites

- C24-L02: Designing and building the lab estate
- C01-L04: Virtualisation concepts (refresher)
- C12-L01: Containers vs VMs (distinction)

## 3. Learning objectives

By the end of this lesson you will be able to:

1. Explain hardware-assisted CPU and memory virtualisation (VT-x/AMD-V, EPT/NPT) and paravirtualised devices
2. Compare type 1 and type 2 hypervisors and the architectures of Hyper-V, KVM and ESXi
3. Explain memory overcommit, ballooning, CPU ready time and NUMA and their performance effects
4. Explain why snapshots and checkpoints are not backups and when live migration is possible

## 4. Conceptual explanation

### CPU virtualisation: privilege rings and hardware assistance

Traditional x86 CPUs have four privilege rings (0–3). The OS kernel runs in ring 0 (highest privilege); user applications in ring 3. A hypervisor running ring 0 code faces a problem: the guest OS also expects ring 0, but two ring-0 entities on one CPU is impossible.

**Trap-and-emulate (pre-hardware assistance):** The hypervisor ran in ring 0; the guest OS ran in ring 1. When the guest OS executed a privileged instruction, the CPU trapped to the hypervisor (ring 0), which emulated the effect and returned. This was slow and failed on some x86 instructions that behaved differently in ring 1 than ring 0.

**Hardware assistance (Intel VT-x, AMD-V):** Intel and AMD added a new, deeper privilege level: VMX root mode (the hypervisor) and VMX non-root mode (the guest). Guest ring 0 code runs in VMX non-root mode and can execute most privileged instructions natively at hardware speed. Only a small set of instructions — those that would affect the real hardware — cause a VM exit to the hypervisor. This eliminated the performance penalty and fixed the broken-instructions problem.

The key data structure is the **VMCS** (Virtual Machine Control Structure): a region of memory that the CPU uses to save/restore guest state on each VM entry/exit. Each vCPU has its own VMCS.

### Memory virtualisation: second-level address translation

A guest OS manages its own virtual-to-physical address translation (page tables). But the guest's "physical" addresses are really virtual addresses on the host — the host has its own physical memory layout.

**Without hardware assistance:** The hypervisor maintained shadow page tables that mapped guest virtual addresses directly to host physical addresses. Any guest page-table update triggered a page fault to the hypervisor, which updated the shadow tables. Expensive.

**With hardware assistance (Intel EPT / AMD NPT):** The CPU performs two levels of address translation in hardware:
1. Guest virtual → guest physical (using the guest's page tables)
2. Guest physical → host physical (using the Extended Page Tables maintained by the hypervisor)

Both translations happen at hardware speed with no hypervisor involvement for most accesses. The hypervisor only intervenes when EPT entries are missing or need updating.

### Paravirtualised devices (virtio)

Emulated devices (e.g., Intel e1000 NIC, IDE disk) simulate real hardware in software — the guest's driver sends commands as if to a real device; the hypervisor intercepts them. This is correct but slow.

**Paravirtualisation** replaces emulated devices with a simplified protocol both sides understand:
- **virtio-net**: a simple ring-buffer protocol for network frames; much lower overhead than emulating a full NIC
- **virtio-blk / virtio-scsi**: a simplified disk protocol
- **virtio-balloon**: a memory balloon protocol (described below)

On Linux, virtio drivers are in-kernel from 2.6.24. On Windows, virtio drivers are installed separately (Red Hat provides them for KVM VMs; Hyper-V provides its own "synthetic" drivers via Integration Services).

**Synthetic devices (Hyper-V):** Hyper-V uses its own protocol (VMBus) rather than virtio. Hyper-V Integration Services in the guest install the synthetic NIC and disk drivers. These are equivalent in concept to virtio — a simplified protocol between guest and hypervisor — but Hyper-V specific.

### Type 1 vs type 2 hypervisors

| Property | Type 1 (bare-metal) | Type 2 (hosted) |
|---|---|---|
| Runs on | Directly on hardware | On top of a host OS |
| Examples | VMware ESXi, Hyper-V, Xen | VirtualBox, VMware Workstation, QEMU (without KVM) |
| Performance | Near-native (hardware access direct) | Lower (host OS adds a layer) |
| Use case | Production servers | Developer workstations, nested labs |

**KVM is a type 1 hypervisor** running inside the Linux kernel. When KVM is active, the Linux kernel becomes the hypervisor. QEMU provides device emulation for KVM VMs. The combined KVM+QEMU stack is effectively type 1: the Linux kernel has ring-0 access; QEMU provides I/O emulation in user space.

**Hyper-V architecture:** Hyper-V introduces the concept of a parent partition and child partitions. The parent partition (which runs Windows) has direct hardware access via Hyper-V; child partitions (guest VMs) access hardware only through the parent partition via VMBus. This makes Windows a privileged management VM rather than a traditional host OS.

**ESXi (VMkernel):** ESXi runs a minimal proprietary microkernel (VMkernel) on the hardware. VMs run directly under VMkernel; the management VM (formerly the Service Console, now a Linux-based appliance) runs as a privileged VM and is managed by vCenter.

### Virtual disk formats

| Format | Hypervisor | Notes |
|---|---|---|
| VHDX | Hyper-V | Supports 64 TB; thin/thick; differencing disks |
| qcow2 | KVM/QEMU | Copy-on-write; supports snapshots, compression, encryption; thin by default |
| VMDK | VMware | Used by ESXi and Workstation; portable via OVF |

**Thin vs thick provisioning:**
- **Thin**: disk file grows as data is written; uses less host storage initially; risk of overcommit (all VMs exceed physical storage if fully written)
- **Thick**: disk file allocated at full size immediately; no overcommit; faster (no metadata updates on write)

### Memory overcommit, ballooning and TPS

**Overcommit:** Allocate more virtual RAM to VMs than physical RAM exists on the host. Works because VMs don't all use their allocated maximum simultaneously.

**Techniques for reclaiming memory:**
1. **Ballooning**: The hypervisor inflates a balloon driver inside the guest. The balloon driver allocates memory from the guest's perspective, forcing the guest to swap pages to its virtual disk. The hypervisor uses the freed host memory for other VMs. Visible as a "Memory Balloon" device (virtio-balloon on KVM; Dynamic Memory on Hyper-V).
2. **Transparent Page Sharing (TPS)**: The hypervisor scans all VM memory pages and deduplicates identical pages (e.g., the same zero-page or the same OS library) into one physical page shared between VMs. Can save 20–30% memory on homogeneous VM fleets. Disabled by default on VMware since CVE-2015-2060.
3. **Swapping**: The hypervisor swaps VM memory pages to a swap file on the host disk. Last resort; causes severe performance degradation.

**Risk:** Overcommit without headroom causes memory contention. Under pressure, the hypervisor uses ballooning and swapping, causing application-level memory pressure and latency spikes in guests.

### CPU ready time

**CPU ready time** is the percentage of time a vCPU was ready to run but waited for a free physical CPU. Acceptable thresholds:
- **< 5%**: Normal
- **5–10%**: Acceptable for non-latency-sensitive workloads
- **> 10%**: Performance problem; reduce vCPU-to-pCPU ratio or move VMs

CPU ready time is measured per vCPU in VMware, as `%cpuready` in `esxtop` and vCenter performance charts. KVM equivalent: check `cpu_steal` in `vmstat` or `top`.

### NUMA (Non-Uniform Memory Access)

Modern multi-socket servers have NUMA: each CPU socket has its own memory banks. Memory accesses to the local socket's RAM are ~1.5× faster than cross-socket accesses. The OS and hypervisor schedule threads to run on the socket closest to their memory.

NUMA violations occur when:
- A VM's vCPUs span two physical NUMA nodes (e.g., a 32-vCPU VM on a 24-core/node server)
- A VM migrates across sockets without its memory moving with it

Performance impact: 20–50% memory bandwidth reduction. Configure VMs with vCPU counts ≤ the cores in one NUMA node.

### Snapshots and checkpoints

A snapshot (VMware/Proxmox term) or checkpoint (Hyper-V term) captures VM state at a point in time:

1. The current disk is made read-only.
2. A new delta disk file captures all subsequent writes.
3. The parent-child chain (snapshot tree) can be many layers deep.

**Why snapshots are not backups:**
- **Same physical failure domain**: a snapshot lives on the same disk as the VM; disk failure destroys both
- **Performance degradation**: delta disk chains slow I/O and grow over time (each write reads the parent chain to avoid overwriting)
- **No offsite copy**: a snapshot cannot restore after a site-level disaster
- **Checkpoint chains in Hyper-V**: deep chains cause VM export/merge operations to take hours

**Snapshots are for:** brief rollback windows during OS updates or application testing (take, test, revert or delete within hours); not for long-term retention.

**Standard vs production checkpoints (Hyper-V):** Standard checkpoints capture VM memory state (RAM) in addition to disk — the VM appears to freeze mid-operation. Production checkpoints use VSS (Volume Shadow Copy Service) or fsfreeze inside the guest to create an application-consistent point; they do not capture RAM state and cannot be instantly reverted to a mid-session state.

### Live migration prerequisites

Live migration (vMotion on VMware, Live Migration on Hyper-V, live migration on KVM) moves a running VM between hosts without downtime:

1. Memory pages are iteratively copied to the destination host.
2. When the remaining dirty pages (recently written) are small enough, the VM is briefly paused.
3. The final dirty pages are transferred.
4. The VM resumes on the destination.

**Prerequisites:**
- **Shared storage**: both hosts must access the same VM disk files (SAN or NAS) — OR the hypervisor supports storage migration (Hyper-V Storage Migration, vMotion with storage migration)
- **Compatible CPUs**: vCPU feature flags on source and destination must match; enabling "processor compatibility mode" masks newer CPU features to allow migration between different CPU generations
- **Sufficient network bandwidth**: a 32 GB RAM VM at 20% memory churn needs ~200 Mbps sustained throughput; at 1 Gbps the migration completes; at 100 Mbps it may never converge
- **Low latency between hosts**: >10ms round-trip causes migration to take longer and potentially fail

## 5. Architecture and working principles

```mermaid
graph TD
    HW["Physical hardware\n(CPU VT-x/AMD-V, RAM, NIC, Disk)"]
    HYP["Hypervisor\n(VMX root mode: Hyper-V / KVM+kernel / ESXi)"]
    VMCS["VMCS per vCPU\n(VM entry/exit state)"]
    EPT["Extended Page Tables\n(guest physical → host physical)"]
    VM1["VM 1\n(VMX non-root mode)\nguest ring 0 runs natively"]
    VM2["VM 2\n(VMX non-root mode)"]
    VIRTIO["virtio/synthetic drivers\n(guest I/O protocol)"]

    HW --> HYP
    HYP --> VMCS & EPT
    VMCS --> VM1 & VM2
    VM1 & VM2 --> VIRTIO --> HYP

    style HW fill:#1565c0,color:#fff
    style HYP fill:#34a853,color:#fff
```

## 6. Real-world engineering examples

**The snapshot chain that brought down a VM cluster:** A team at a retail company took snapshots before every patching window and never deleted them. After 18 months, the most critical VM had a snapshot chain 47 layers deep. I/O performance had degraded from 500 IOPS to 60 IOPS. The delta disks consumed 2× the original VM disk space. When the VM was finally migrated, the merge operation took 11 hours and caused downtime. Post-incident: a policy required snapshots to be deleted within 72 hours; a monitoring alert fires if any snapshot is older than 24 hours.

**The NUMA-violating workload:** A financial services firm ran a 64-vCPU VM on a server with two 32-core sockets. Half the vCPUs ran on socket 0 and half on socket 1. The database workload's memory accesses crossed NUMA nodes constantly. After profiling showed 40% remote memory accesses, the VM was split into two 32-vCPU VMs, each pinned to one socket. Database query latency dropped by 35%.

**The memory balloon during a business-critical batch run:** A logistics company overcommitted memory on their virtualisation cluster by 20%. During end-of-month batch processing, all VMs used their allocated RAM simultaneously. The hypervisor activated the balloon driver in every VM. VMs began swapping aggressively. The batch run took 8 hours instead of 2. Post-incident: 10% overcommit maximum on the production cluster; 25% RAM headroom maintained.

## 7. Technical demonstration

```bash
# Check KVM virtualisation support on a Linux host
egrep -c '(vmx|svm)' /proc/cpuinfo   # > 0 means VT-x (vmx) or AMD-V (svm) present
kvm-ok                                 # ubuntu: apt install cpu-checker

# Check EPT/NPT support
grep -E 'ept|npt' /proc/cpuinfo

# Check NUMA topology
numactl --hardware
# Example output:
# available: 2 nodes (0-1)
# node 0 cpus: 0 1 2 ... 23
# node 0 size: 32168 MB
# node 1 cpus: 24 25 ... 47
# node 1 size: 32190 MB
# node distances:
# node   0   1
#   0:  10  21
#   1:  21  10

# View KVM VM vCPU ready time / steal
# In a KVM guest, check CPU steal:
vmstat 1 5  # look at 'st' column (steal time %)

# Check snapshot chains on KVM
virsh snapshot-list --name <vm-name>  # list snapshots
virsh domblkinfo <vm-name> <disk>     # check disk chain length
```

```powershell
# Hyper-V: check CPU overcommit
Get-VM | Select-Object Name, ProcessorCount, MemoryAssigned
Get-VMHost | Select-Object LogicalProcessorCount, MemoryCapacity

# View snapshot (checkpoint) tree
Get-VMSnapshot -VMName "brew-orders01" | Select-Object Name, CreationTime, ParentCheckpointName

# Check if nested virtualisation is exposed (on a Hyper-V host)
Get-VMProcessor -VMName "brew-proxmox01" | Select-Object ExposeVirtualizationExtensions
```

## 8. Hands-on lab

There is no technical lab for this lesson. The concepts are applied in C24-L04 (Hyper-V in operation) and C24-L05 (KVM and Proxmox VE).

**Design exercise:** For the Brewbase production cluster (20 servers, 180 VMs, 2 sockets × 32 cores, 256 GB RAM per host):
(a) Calculate the maximum safe vCPU:pCPU ratio to keep CPU ready time below 5%. 
(b) Should memory be overcommitted? By how much? 
(c) Which VMs should NOT use live migration (and why)?
(d) Design a snapshot policy for the cluster.

## 9. Common mistakes and troubleshooting

| Mistake | Consequence | Fix |
|---|---|---|
| Using thick-provisioned disks for all VMs | Host storage fills rapidly; costly | Use thin provisioning for lab and dev VMs; thick for databases (I/O predictability) |
| Deep snapshot chains in production | I/O degradation; merge failures | Delete snapshots within 24–72 hours; alert on chains older than 1 day |
| NUMA-violating VM sizes | 20–50% memory bandwidth reduction | Keep vCPU count ≤ physical cores per NUMA node |
| Live migration across incompatible CPUs | Migration fails at the CPU feature check | Enable processor compatibility mode (hides newer CPU flags) before migrating between CPU generations |

## 10. Best practices

1. **Keep vCPU count per VM ≤ physical cores per NUMA node** — prevents cross-NUMA memory traffic.
2. **Use paravirtualised (virtio or synthetic) drivers** — 2–5× better I/O throughput vs emulated devices.
3. **Treat snapshots as a rollback window, not a backup** — maximum 72-hour retention; alert on stale snapshots.
4. **Set memory overcommit limits** — maximum 10–20% overcommit in production; monitor balloon driver activity.
5. **Monitor CPU ready time and balloon activity** — these two metrics detect hypervisor-level resource contention before applications are affected.

## 11. Knowledge check

1. Intel EPT (Extended Page Tables) improves virtualisation performance because:
   a) It allows the hypervisor to run in ring 0 without trapping
   b) It performs both levels of address translation (guest virtual → guest physical, and guest physical → host physical) in CPU hardware, eliminating the need for the hypervisor to maintain shadow page tables and trap on every guest page-table update; before EPT, every memory access in a guest potentially caused a hypervisor intervention
   c) It deduplicates identical memory pages across VMs
   d) It prevents guests from accessing each other's memory

2. CPU ready time above 10% indicates:
   a) The guest OS is using too much CPU for its application
   b) vCPUs are waiting for physical CPUs — more vCPUs have been allocated across the VMs than there are physical cores available; the hypervisor scheduler is queuing vCPU execution; the fix is to reduce the total vCPU count on the host or move some VMs elsewhere
   c) The VM's CPU has thermal throttling
   d) The VM is running out of disk space

3. A Hyper-V standard checkpoint differs from a production checkpoint in that:
   a) Standard checkpoints are more reliable
   b) Standard checkpoints capture the VM's RAM state (the VM's memory is frozen and saved) in addition to the disk delta, allowing instant revert to mid-session state; production checkpoints use VSS/fsfreeze to create an application-consistent disk snapshot without capturing RAM, so they cannot be reverted to an in-progress database transaction — but they are safer for application consistency; standard checkpoints are unsuitable for databases under active writes
   c) Production checkpoints use a different disk format
   d) Standard checkpoints only work on Windows VMs

4. Live migration requires shared storage between source and destination hosts because:
   a) VMs cannot run from local storage
   b) The VM's disk files must be accessible from both hosts simultaneously — during migration, memory is copied while the VM runs; at the cutover, the destination host must be able to continue disk I/O immediately from the same files; without shared storage, disk content must also be migrated (storage migration), which takes much longer and extends the cutover window
   c) Shared storage encrypts the VM during migration
   d) The destination host needs to read the source host's VMCS

**Answers:** 1-b, 2-b, 3-b, 4-b

## 12. Practical assignment

1. Draw a diagram comparing the KVM+QEMU (Linux kernel as hypervisor) architecture with the Hyper-V architecture (parent partition / child partitions / VMBus). Label: where the guest OS runs, where I/O requests are handled, and where the VMCS lives for each vCPU.
2. Research transparent page sharing (TPS). Why did VMware disable TPS by default after CVE-2015-2060? What is the security risk? Could TPS be safely re-enabled in an environment where all VMs are under the same organisation's control? Write a one-paragraph risk assessment.
3. For a 2-socket server with 32 physical cores per socket and 512 GB RAM, calculate: the maximum number of 8-vCPU VMs that can run before CPU ready time exceeds 5% (at 50% average CPU utilisation per VM); and the maximum number of 16 GB VMs before memory overcommit exceeds 20%. Show your working.

## 13. Lesson summary

Modern hypervisors work by running in VMX root mode (the hardware's privileged hypervisor mode) while guests run in VMX non-root mode. Hardware assistance (Intel VT-x/EPT, AMD-V/NPT) lets guest ring-0 code run at near-native speed, with VM exits only for truly privileged operations. Paravirtualised drivers (virtio or Hyper-V synthetic) replace emulated hardware with an efficient co-designed protocol, improving I/O by 2–5×. KVM is a type 1 hypervisor embedded in the Linux kernel; Hyper-V uses a parent partition architecture; ESXi runs its own VMkernel. Memory overcommit works via ballooning, TPS and swapping — monitored via balloon driver activity, not just free RAM. CPU ready time above 5–10% indicates vCPU contention. NUMA violations reduce memory bandwidth by 20–50%; keep vCPU counts ≤ one NUMA node. Snapshots are rollback windows, not backups — delete them within 72 hours.

## 14. Further learning

- [Intel Virtualisation Technology specification](https://www.intel.com/content/www/us/en/developer/articles/technical/intel-virtualization-technology-for-directed-io-vt-d-enhancing-intel-platforms-for-efficient-virtualization-of-io-devices.html)
- [KVM documentation](https://www.linux-kvm.org/page/Main_Page)
- [Hyper-V architecture](https://learn.microsoft.com/en-us/virtualization/hyper-v-on-windows/reference/hyper-v-architecture)
- [virtio specification](https://docs.oasis-open.org/virtio/virtio/v1.2/virtio-v1.2.html)
