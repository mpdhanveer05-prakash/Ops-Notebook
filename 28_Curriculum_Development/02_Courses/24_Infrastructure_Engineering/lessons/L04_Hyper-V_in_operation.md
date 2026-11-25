---
id: C24-L04
title: "Hyper-V in operation"
course: C24
module: C24-M2
lesson_number: 4
status: draft
validated_on: null
level: intermediate
type: hands-on
estimated_minutes: 180
---

## 1. Lesson introduction

Hyper-V is Microsoft's production hypervisor — built into Windows Server at no extra cost and available on Windows 11 Pro for lab work. This lesson covers the operational tasks an infrastructure engineer performs daily: provisioning VMs from templates, managing virtual switches and VLANs, using dynamic memory and production checkpoints, and exporting and importing VMs for migration or backup.

## 2. Prerequisites

- C24-L03: How hypervisors work
- C07-L07: PowerShell remoting and DSC basics

## 3. Learning objectives

By the end of this lesson you will be able to:

1. Build Generation 2 VMs with external, internal and private virtual switches and VLAN-tagged adapters using PowerShell
2. Configure dynamic memory, production checkpoints, integration services and VM templates
3. Export, import and move VMs and storage, and explain live migration requirements
4. Automate VM provisioning from a sysprepped template with a PowerShell script

## 4. Conceptual explanation

### Hyper-V editions and roles

**Hyper-V Server** (now discontinued; replaced by Windows Server Core + Hyper-V role) was a free, stripped-down version. The recommended path in 2026 is **Windows Server 2025 with the Hyper-V role** or **Windows 11 Pro/Enterprise with client Hyper-V**.

Differences between client Hyper-V (Windows 11) and server Hyper-V:
- Client supports fewer vCPUs per VM and fewer concurrent VMs
- Client supports no nested Hyper-V clusters or Hyper-V Replica (server only)
- Client has the same PowerShell API — scripts written on Windows 11 work on Windows Server

```powershell
# Enable Hyper-V on Windows 11 (requires reboot)
Enable-WindowsOptionalFeature -Online -FeatureName Microsoft-Hyper-V-All

# Enable on Windows Server
Install-WindowsFeature -Name Hyper-V -IncludeManagementTools -Restart
```

### Virtual switches

Hyper-V has three virtual switch types:

| Type | VM connectivity | Host connectivity | Use case |
|---|---|---|---|
| **External** | To physical network via host NIC | Host also on the network | Production VMs on the main network |
| **Internal** | Between VMs and the host | Host has a vNIC on this switch | Lab NAT networks; management networks |
| **Private** | Between VMs only | Host has no access | Isolated networks (storage, cluster heartbeat) |

```powershell
# Create switches for the Brewbase lab
New-VMSwitch -Name "Lab-External" -SwitchType External -NetAdapterName "Ethernet"
New-VMSwitch -Name "Lab-Servers" -SwitchType Internal
New-VMSwitch -Name "Lab-Storage" -SwitchType Private

# Assign an IP to the host's Lab-Servers adapter for NAT
$adapter = Get-NetAdapter | Where-Object { $_.Name -like "*Lab-Servers*" }
New-NetIPAddress -IPAddress 10.0.1.1 -PrefixLength 24 -InterfaceIndex $adapter.IfIndex
New-NetNat -Name "LabServersNAT" -InternalIPInterfaceAddressPrefix "10.0.1.0/24"
```

### VLAN tagging

A VM NIC can be assigned a VLAN tag. The virtual switch passes only traffic for that VLAN to the VM. This allows multiple isolated networks over a single physical NIC.

```powershell
# Tag the NIC of brew-orders01 for VLAN 20 (servers)
Set-VMNetworkAdapterVlan -VMName "brew-orders01" -Access -VlanId 20

# View current VLAN tags
Get-VMNetworkAdapterVlan -VMName "brew-orders01"
```

For trunking (multiple VLANs on one NIC, e.g., for a Proxmox nested VM):
```powershell
Set-VMNetworkAdapterVlan -VMName "brew-proxmox01" -Trunk `
  -NativeVlanId 0 -AllowedVlanIdList "10,20,30,40"
```

### Generation 1 vs Generation 2

| Feature | Generation 1 | Generation 2 |
|---|---|---|
| Firmware | BIOS | UEFI |
| Secure Boot | No | Yes (optional) |
| NIC boot | Legacy synthetic | UEFI PXE |
| Supported OS | Most (including 32-bit) | 64-bit only; most modern Linux/Windows |
| Virtual disk | IDE (SCSI for data only) | SCSI for all disks |

Use Generation 2 for all modern OS. Linux Generation 2 requires disabling Secure Boot (or using the "Microsoft UEFI Certificate Authority" Secure Boot template):
```powershell
Set-VMFirmware -VMName "brew-orders01" `
  -SecureBootTemplate MicrosoftUEFICertificateAuthority
```

### Dynamic memory

Dynamic memory allows Hyper-V to allocate RAM to a VM within a range (minimum to maximum), ballooning it up and down based on actual demand. The host can use the released RAM for other VMs.

```powershell
# Enable dynamic memory with 1–4 GB range
Set-VMMemory -VMName "brew-orders01" `
  -DynamicMemoryEnabled $true `
  -MinimumBytes 512MB `
  -StartupBytes 1GB `
  -MaximumBytes 4GB `
  -Buffer 20   # maintain 20% free inside the guest
```

**When not to use dynamic memory:** Databases (PostgreSQL, SQL Server) pre-allocate their buffer pools at startup. Dynamic memory returning RAM to the host forces the database to shrink its buffer pool, causing performance degradation. For database VMs: static RAM allocation at startup size.

### Production checkpoints

Production checkpoints use VSS (Volume Shadow Copy Service) on Windows or fsfreeze on Linux to quiesce the guest filesystem before snapshotting. The result is application-consistent (the application can recover from the snapshot without log replay).

```powershell
# Set all checkpoints to Production type for brew-dc01
Set-VM -VMName "brew-dc01" -CheckpointType Production

# Create a production checkpoint
Checkpoint-VM -VMName "brew-dc01" -SnapshotName "Pre-patch-$(Get-Date -Format 'yyyyMMdd')"

# List checkpoints
Get-VMSnapshot -VMName "brew-dc01"

# Restore to a checkpoint (VM must be off or in saved state)
Restore-VMSnapshot -VMName "brew-dc01" -Name "Pre-patch-20261124"

# Delete a checkpoint (merge delta back into parent)
Remove-VMSnapshot -VMName "brew-dc01" -Name "Pre-patch-20261124"
```

### Sysprep templates and differencing disks

A **sysprep template** is a Windows VM that has been prepared with `sysprep /generalize /shutdown`. Generalisation removes machine-specific identifiers (SID, computer name, driver state) so the image can be deployed to multiple VMs. On first boot, Windows Setup re-runs to apply new identifiers.

**Differencing disks:** A differencing disk stores only the changes from a parent disk. Multiple VMs can share one parent (the template) while each writing to its own differencing disk. This saves disk space for homogeneous VM fleets.

```powershell
# Create a differencing disk from a sysprepped template
New-VHD -Path "C:\VMs\brew-dc02\os.vhdx" `
  -ParentPath "C:\Templates\WS2025-sysprepped.vhdx" `
  -Differencing

# Create a VM using the differencing disk
New-VM -Name "brew-dc02" -Generation 2 -MemoryStartupBytes 4GB `
  -VHDPath "C:\VMs\brew-dc02\os.vhdx" -SwitchName "Lab-Servers"
```

**Limitation:** If the parent template disk is modified (patched), all differencing disks become invalid and must be merged or recreated.

### Full provisioning script

```powershell
# provision-vm.ps1 — provision a VM from a sysprepped Windows template
param(
    [string]$VmName,
    [int]$RamGB = 4,
    [int]$VcpuCount = 2,
    [string]$SwitchName = "Lab-Servers",
    [int]$VlanId = 20,
    [string]$TemplatePath = "C:\Templates\WS2025-sysprepped.vhdx",
    [string]$VmBase = "C:\VMs"
)

$vmPath = "$VmBase\$VmName"
New-Item -ItemType Directory -Path $vmPath -Force | Out-Null

$vhdPath = "$vmPath\os.vhdx"
New-VHD -Path $vhdPath -ParentPath $TemplatePath -Differencing

$vm = New-VM -Name $VmName -Generation 2 `
    -MemoryStartupBytes ([long]$RamGB * 1GB) `
    -VHDPath $vhdPath `
    -SwitchName $SwitchName `
    -Path $vmPath

Set-VMProcessor -VMName $VmName -Count $VcpuCount
Set-VMMemory -VMName $VmName -DynamicMemoryEnabled $false
Set-VMFirmware -VMName $VmName -SecureBootTemplate MicrosoftUEFICertificateAuthority
Set-VMNetworkAdapterVlan -VMName $VmName -Access -VlanId $VlanId
Set-VM -VMName $VmName -CheckpointType Production

Enable-VMIntegrationService -VMName $VmName -Name "Guest Service Interface"

Start-VM -Name $VmName
Write-Host "VM $VmName started. Waiting for Sysprep first-boot to complete..."
```

### Export, import and storage migration

**Export:** Copies the VM configuration, checkpoint tree and disk files to a folder. The exported copy is independent (not differencing from an original).

```powershell
# Export a VM (VM can be running; Hyper-V uses VSS for consistency)
Export-VM -Name "brew-dc01" -Path "D:\Exports"
# Result: D:\Exports\brew-dc01\ with VMs\, Virtual Hard Disks\, Snapshots\

# Import as a copy (new ID, independent of original)
Import-VM -Path "D:\Exports\brew-dc01\Virtual Machines\*.vmcx" -Copy `
  -VhdDestinationPath "C:\VMs\brew-dc01-copy" -VirtualMachinePath "C:\VMs\brew-dc01-copy"
```

**Storage migration:** Move VM disks to a new location without downtime.

```powershell
# Move all VM storage to a different disk (online)
Move-VMStorage -VMName "brew-orders01" -DestinationStoragePath "E:\VMs\brew-orders01"
```

**Live migration (Windows Server only):** Move a running VM to another Hyper-V host. Requires either:
- Shared cluster storage (Cluster Shared Volumes), or
- SMB storage accessible from both hosts

```powershell
# Live migrate to another host (shared storage must be accessible)
Move-VM -Name "brew-orders01" -DestinationHost "brew-hyper02" -DestinationStoragePath "\\fileserver\vms"
```

### Windows Admin Center

Windows Admin Center (WAC) is a web-based management console for Hyper-V, Windows Server and clusters. It provides a GUI for all PowerShell operations above. For this course, PowerShell is used for all labs (repeatable and scriptable), but WAC is worth knowing for real-world troubleshooting.

## 5. Architecture and working principles

```mermaid
graph TD
    PNIC["Physical NIC\n(Ethernet)"]
    EXTSW["External Switch\n(Lab-External)"]
    INTSW["Internal Switch\n(Lab-Servers, 10.0.1.0/24)"]
    PRIVSW["Private Switch\n(Lab-Storage, 10.0.2.0/24)"]
    VMDC["brew-dc01\nVLAN 20\n4GB RAM, 2 vCPU"]
    VMORD["brew-orders01\nVLAN 20 (servers)\nVLAN 30 (storage)"]
    HOST["Host vNIC\n(10.0.1.1 NAT)"]

    PNIC --> EXTSW
    EXTSW --> INTSW
    INTSW --> VMDC & VMORD & HOST
    PRIVSW --> VMORD

    style VMDC fill:#1565c0,color:#fff
    style HOST fill:#34a853,color:#fff
```

## 6. Real-world engineering examples

**The sysprepped template that wasn't:** An engineer built a Windows Server template, skipped the sysprep generalise step and deployed 10 VMs from the same VHDX copy. All 10 VMs had the same SID (security identifier). Joining them to Active Directory caused random authentication failures and event ID 4625 errors (SID conflicts in the SAM database). Fixing required re-running sysprep on each VM and rejoining the domain.

**The differencing disk explosion:** A training company used differencing disks off a single parent template for 20 student VMs. After 2 days of heavy lab use (many writes), the differencing disks grew to 15 GB each from an initial 500 MB. The host disk ran out of space. Post-incident: thick-provisioned disks for all student VMs; thin provisioning only where storage usage is monitored.

**The storage migration that took 6 hours:** An engineer moved a 2 TB VM disk from a slow NAS (120 MB/s) to a local NVMe using `Move-VMStorage`. The online migration took 6 hours while the VM was in production. The fix for future migrations: schedule storage migrations during maintenance windows and use the host's faster storage paths (direct iSCSI instead of SMB-over-NFS).

## 7. Technical demonstration

```powershell
# Full lab: provision brew-dc01 and brew-orders01, verify VLAN tags and integration services

# --- brew-dc01 (Windows Server from template) ---
.\provision-vm.ps1 -VmName "brew-dc01" -RamGB 4 -VcpuCount 2 `
    -SwitchName "Lab-Servers" -VlanId 20 `
    -TemplatePath "C:\Templates\WS2025-sysprepped.vhdx"

# --- brew-orders01 (Rocky Linux 9 from cloud image) ---
# (Converted with: wsl qemu-img convert -f qcow2 -O vhdx rocky9-cloud.qcow2 rocky9.vhdx)
$vmName = "brew-orders01"
New-VM -Name $vmName -Generation 2 -MemoryStartupBytes 2GB `
    -VHDPath "C:\VMs\$vmName\rocky9.vhdx" -SwitchName "Lab-Servers"
Add-VMScsiController -VMName $vmName
Add-VMDvdDrive -VMName $vmName -Path "C:\VMs\$vmName\seed.iso"  # cloud-init
Set-VMFirmware -VMName $vmName -SecureBootTemplate MicrosoftUEFICertificateAuthority
Set-VMNetworkAdapterVlan -VMName $vmName -Access -VlanId 20
Add-VMNetworkAdapter -VMName $vmName -SwitchName "Lab-Storage"
Set-VMNetworkAdapterVlan -VMName $vmName -VMNetworkAdapterName "Network Adapter 2" `
    -Access -VlanId 30

# Add a storage NIC
$nic2 = Get-VMNetworkAdapter -VMName $vmName | Select-Object -Last 1
Set-VMNetworkAdapterVlan -VMNetworkAdapter $nic2 -Access -VlanId 30

# Verify configuration
Get-VM "brew-dc01", "brew-orders01" | Select-Object Name, State, ProcessorCount, MemoryAssigned
Get-VMNetworkAdapterVlan -VMName "brew-orders01"
Get-VMIntegrationService -VMName "brew-dc01" | Select-Object Name, Enabled
```

## 8. Hands-on lab

**Lab C24-LAB04: Provision Brewbase Windows servers from a template**

Create a sysprepped Windows Server 2025 evaluation template, provision brew-dc01 and brew-web02 from it using the provisioning script, export brew-dc01 and import it as a copy (brew-dc01-copy), then verify VLAN configuration, integration services and dynamic memory.

**Success criteria:**
- Both VMs start and pass Windows Setup (SID assigned correctly)
- VLAN tags confirmed with `Get-VMNetworkAdapterVlan`
- Export and import produce a working copy with a different SID
- `Get-VMIntegrationService` shows all services enabled on both VMs

## 9. Common mistakes and troubleshooting

| Mistake | Consequence | Fix |
|---|---|---|
| Skipping sysprep generalise | All VMs share the same SID; AD join conflicts | Always run `sysprep /generalize /shutdown` before creating a template |
| Generation 1 for modern Linux | Poor I/O performance; some kernel features unavailable | Use Generation 2; set SecureBootTemplate to `MicrosoftUEFICertificateAuthority` |
| Dynamic memory on a database VM | Buffer pool shrinks; query performance degrades | Disable dynamic memory for database VMs; set fixed RAM at startup size |
| Checkpoint not deleted after patching | I/O performance degrades with deep chains | Delete checkpoints within 72 hours; alert on checkpoints older than 24 hours |

## 10. Best practices

1. **Template = sysprepped, fully patched, Integration Services updated** — patch the template monthly before deploying new VMs.
2. **Generation 2 for all modern OS** — better performance and security; set Secure Boot appropriately for Linux.
3. **Static RAM for databases, dynamic memory for application/web VMs** — prevent buffer pool thrashing.
4. **Production checkpoints only** — standard checkpoints with RAM capture are fragile; production checkpoints are VSS-consistent.
5. **Export before major changes** — `Export-VM` is a full copy; keep the last export for a week before deleting.

## 11. Knowledge check

1. A Hyper-V External virtual switch differs from an Internal switch in that:
   a) External switches support more VMs
   b) External switches bridge to a physical NIC, giving VMs access to the physical network; internal switches create a software-only network between VMs and the host (the host has a virtual NIC on the switch but VMs cannot reach the physical network without NAT); for production VMs that need to communicate with physical servers, an external switch is required
   c) External switches support VLAN tagging; internal switches do not
   d) Internal switches require a physical NIC to function

2. Sysprep generalisation before creating a VM template is necessary because:
   a) Templates use a different disk format
   b) Without generalisation, all VMs cloned from the template share the same SID (Security Identifier); Windows uses the SID to identify machines in a domain; duplicate SIDs cause authentication failures and account conflicts in Active Directory; sysprep assigns a new SID on first boot of each clone
   c) Templates cannot have multiple network adapters without sysprep
   d) Hyper-V requires sysprepped disks for differencing disk support

3. Dynamic memory should be disabled for PostgreSQL VMs because:
   a) PostgreSQL does not support dynamic memory
   b) PostgreSQL pre-allocates its `shared_buffers` and `effective_cache_size` at startup; if Hyper-V balloons memory back from the guest while the database is running, the guest OS must free pages by reducing the database buffer pool, causing I/O-intensive page reads from disk that degrade query performance; for databases, set a fixed RAM allocation at the target `shared_buffers` size
   c) Dynamic memory causes network connectivity issues
   d) Hyper-V cannot balloon memory from VMs running non-Windows OS

4. `Import-VM` with the `-Copy` flag creates:
   a) A differencing disk linked to the exported VM's disks
   b) A fully independent copy with a new VM ID and new disk files copied to the destination path; without `-Copy`, the import reuses the original disk files in-place (which would conflict if the original VM still exists); the copy is independent of the export source and can be used as a separate production VM or a test environment
   c) A snapshot of the exported VM
   d) A linked clone that shares the exported VM's storage

**Answers:** 1-b, 2-b, 3-b, 4-b

## 12. Practical assignment

1. Write a PowerShell script that reads the `estate/inventory.yaml` file and provisions all Windows VMs listed, using a sysprepped template. The script should: create differencing disks, attach the correct virtual switches and VLAN IDs, configure CPU and memory, and enable all integration services. It should be idempotent (skip VMs that already exist).
2. Write a PowerShell script that checks all VMs on the host for: (a) checkpoints older than 24 hours (flag them), (b) VMs with dynamic memory enabled that have a role matching `*db*` or `*sql*` in the inventory (flag them), (c) VMs missing the Guest Service Interface integration service. Output a health report.
3. Research Hyper-V Replica. How does it work (what is replicated, at what interval, to where)? How is it different from live migration? Under what circumstances would you use Hyper-V Replica for disaster recovery? Write a 300-word comparison.

## 13. Lesson summary

Hyper-V virtual switches (external, internal, private) control network connectivity from VMs to physical networks, host, or VMs only. VLAN tagging isolates traffic without additional physical interfaces. Generation 2 VMs with UEFI and synthetic devices are the standard for all modern OS. Dynamic memory improves host utilisation for most workloads but must be disabled for databases that pre-allocate buffer pools. Sysprepped templates plus differencing disks allow fast, low-storage VM provisioning — but differencing disks grow over time and must be monitored. Production checkpoints create application-consistent snapshots via VSS; delete them within 72 hours. Export/Import provides a full copy of a VM for migration or backup; storage migration moves disks online without downtime.

## 14. Further learning

- [Hyper-V PowerShell module reference](https://learn.microsoft.com/en-us/powershell/module/hyper-v/)
- [Windows Admin Center](https://learn.microsoft.com/en-us/windows-server/manage/windows-admin-center/overview)
- [Sysprep reference](https://learn.microsoft.com/en-us/windows-hardware/manufacture/desktop/sysprep-process-overview)
- [Hyper-V dynamic memory](https://learn.microsoft.com/en-us/previous-versions/windows/it-pro/windows-server-2012-R2-and-2012/hh831766(v=ws.11))
