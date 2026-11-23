---
id: C03-L02
title: "Build the evaluation lab"
course: C03
module: C03-M1
lesson_number: 2
status: draft
validated_on: null
level: beginner
type: hands-on
estimated_minutes: 180
---

# Build the evaluation lab

## 1. Lesson introduction

Every lesson from L03 onwards depends on a running lab estate. This lesson walks you through creating four evaluation VMs — two Server Core domain controllers, one Desktop Experience application server, and a Windows 11 client — on a private network with NAT internet access. You will configure static IP addresses and computer names from the command line, verify the evaluation period, and create checkpoints so you can recover quickly when a lab goes wrong.

By the end of this lesson you will have the Brewbase Windows lab estate ready for all subsequent exercises. The investment here — roughly three hours — pays off every lesson that follows.

## 2. Prerequisites

| You need to be able to... | Taught in |
|---|---|
| Explain Windows Server editions, Server Core, and evaluation licensing | C03-L01 |
| Create a VM from an ISO on Hyper-V or VirtualBox | C01-L03 |
| Explain IP addresses, subnet masks, and default gateways | C01-L17 |

## 3. Learning objectives

After this lesson you will be able to:

- Create Generation 2 Hyper-V VMs (or VirtualBox equivalent) on an internal virtual switch with NAT
- Install Windows Server 2025 in Server Core and Desktop Experience modes from evaluation media
- Configure computer names, static IPs, DNS, and time zones with sconfig and PowerShell
- Verify evaluation status with slmgr and protect lab work with checkpoints

## 4. Conceptual explanation

### Hyper-V virtual networking

An **internal switch** in Hyper-V connects VMs to each other and to the host but not directly to your physical network. Adding a **NAT** (via New-NetNat) lets VMs reach the internet through the host's IP without exposing each VM on the LAN. VirtualBox uses a similar concept with a "Host-only Adapter" plus a NAT adapter.

Generation 2 VMs support Secure Boot and vTPM, which Windows Server 2025 requires by default. Always choose Generation 2 for new Windows VMs.

### The lab IP plan

| Host | Role | IP |
|---|---|---|
| DC01 | Domain Controller 1 (Server Core) | 192.168.10.10 |
| DC02 | Domain Controller 2 (Server Core) | 192.168.10.11 |
| APP01 | Member Server — Desktop Experience | 192.168.10.20 |
| CLIENT01 | Windows 11 Enterprise evaluation | 192.168.10.100 |
| Host NAT gateway | Internet access for VMs | 192.168.10.1 |

### sconfig

sconfig is the Server Core configuration menu. It provides a numbered menu to rename the computer, set a static IP, configure DNS and time zone, enable remote management, and install updates — all without a GUI. After sconfig, PowerShell handles everything else.

### Key terms

| Term | Definition |
|---|---|
| Generation 2 VM | Hyper-V VM with UEFI firmware, Secure Boot, vTPM, and synthetic devices |
| sconfig | Text-based menu tool for first-boot Server Core configuration |
| slmgr | Software Licence Manager; use /dlv to view evaluation expiry |
| Checkpoint | Point-in-time snapshot of a VM; lets you roll back after a lab error |
| NAT | Network Address Translation; shares the host's IP for outbound traffic |

## 5. Architecture and working principles

```mermaid
%% C03-D02
graph LR
    subgraph "Internal Switch (LabSwitch)"
        DC01["DC01\n192.168.10.10\nServer Core"]
        DC02["DC02\n192.168.10.11\nServer Core"]
        APP01["APP01\n192.168.10.20\nDesktop Exp."]
        CLIENT01["CLIENT01\n192.168.10.100\nWindows 11"]
    end
    NAT["Host NAT\n192.168.10.1"]
    INET[Internet]
    DC01 & DC02 & APP01 & CLIENT01 --> NAT --> INET
```

## 6. Real-world engineering examples

**Brewbase dev team:** The Windows lab mirrors the company's production layout: two DCs for resilience, an application server for IIS, and a client for user-perspective testing. Using evaluation media keeps the lab cost-free; rebuild scripts mean the lab can be recreated within an hour if the 180-day window is reached.

**Checkpoint discipline:** A team using the same lab for the whole course took a "clean domain" checkpoint after each module. When a Group Policy lab corrupted a GPO, they rolled DC01 and DC02 back to that checkpoint in under two minutes instead of rebuilding from scratch.

## 7. Technical demonstration

### Create the internal switch and NAT (Hyper-V, run on host as Administrator)

```powershell
New-VMSwitch -Name "LabSwitch" -SwitchType Internal
$adapter = Get-NetAdapter | Where-Object Name -like "*LabSwitch*"
New-NetIPAddress -IPAddress 192.168.10.1 -PrefixLength 24 -InterfaceIndex $adapter.IfIndex
New-NetNat -Name "LabNAT" -InternalIPInterfaceAddressPrefix 192.168.10.0/24
```

### Create a Generation 2 VM

```powershell
New-VM -Name "DC01" -Generation 2 -MemoryStartupBytes 2GB `
    -SwitchName "LabSwitch" -NewVHDPath "C:\VMs\DC01.vhdx" -NewVHDSizeBytes 60GB
Add-VMDvdDrive -VMName "DC01" -Path "C:\ISO\WinServer2025_eval.iso"
Set-VMFirmware -VMName "DC01" -FirstBootDevice (Get-VMDvdDrive -VMName "DC01")
Start-VM -Name "DC01"
```

### Configure Server Core with sconfig and PowerShell

```powershell
# After first boot, sconfig opens automatically.
# Option 2: Computer name → type DC01
# Option 8: Network settings → static IP 192.168.10.10 / 255.255.255.0 / GW 192.168.10.1
# Option 6: DNS → 192.168.10.10 (itself, changed to DC02 after domain join)

# Then in PowerShell:
Set-TimeZone -Name "India Standard Time"
Enable-PSRemoting -Force
```

### Verify evaluation status

```powershell
slmgr /dlv    # Shows evaluation expiry date
# Or:
(Get-WmiObject SoftwareLicensingProduct -Filter "Name like 'Windows%'" |
 Where-Object LicenseStatus -eq 1).EvaluationEndDate
```

### Take a checkpoint

```powershell
# Run on the Hyper-V host
Checkpoint-VM -Name "DC01" -SnapshotName "Post-install clean"
```

## 8. Hands-on lab

**Lab C03-LAB02:** Stand up the Brewbase Windows lab.

See `labs/LAB02_Stand_up_the_Brewbase_Windows_lab/README.md` for the full guide.

**Goal:** Create DC01, DC02, APP01, and CLIENT01 on an internal switch with NAT, configure static IPs and names, verify evaluation days remaining, and take a post-install checkpoint on each VM.

**Validation:** A PowerShell script run on the host checks VM names, IP addresses, reachability, and evaluation status.

## 9. Common mistakes and troubleshooting

| Mistake | Symptom | Fix |
|---|---|---|
| Generation 1 VM created by accident | Cannot boot from UEFI ISO; slower network drivers | Delete and recreate as Generation 2 |
| Secure Boot rejects the ISO | VM loops at boot logo | Disable Secure Boot temporarily for install, re-enable after |
| Wrong subnet on the NAT adapter | VMs cannot reach the internet | Match the prefix on New-NetNat and the VM's gateway IP |
| sconfig sets DHCP | IP changes after restart | Use sconfig option 8 to set static IP; confirm with ipconfig |
| Checkpoint taken while VM is running | Checkpoint includes RAM; large file | Shut down VM before checkpoint or accept the RAM cost |

## 10. Best practices

- Download the ISO hash from the Evaluation Center and verify it before use
- Allocate at least 2 GB RAM per Server Core VM; 4 GB for Desktop Experience
- Keep one "baseline" checkpoint per VM immediately after post-install config
- Never install additional software on the evaluation OS unless the lab requires it
- Document the evaluation expiry date so you can rebuild before shutdowns begin

## 11. Knowledge check

1. Why is a Generation 2 VM required for Windows Server 2025?
2. What is the purpose of the internal virtual switch in this lab?
3. What does the New-NetNat command add to the network configuration?
4. Which sconfig option sets a static IP address?
5. What command verifies the evaluation licence status and remaining days?
6. What is the difference between a standard checkpoint and a production checkpoint?
7. What static IP is assigned to APP01 in the Brewbase lab plan?
8. Why do DC01 and DC02 initially point to themselves for DNS?

## 12. Practical assignment

1. Build the four-VM lab estate according to the IP plan. Document each step with a screenshot or command output.
2. Run `slmgr /dlv` on each server and record the evaluation expiry date.
3. Take a checkpoint labelled "Post-install clean" on each VM.
4. Write a one-page network diagram showing the four VMs, the NAT gateway, and the IP addresses.

## 13. Lesson summary

The Brewbase Windows lab uses four evaluation VMs on an internal switch with NAT. DC01 and DC02 run Server Core with 2 GB RAM each; APP01 runs Desktop Experience with 4 GB; CLIENT01 is a Windows 11 Enterprise evaluation. sconfig handles the first-boot network and name configuration, then PowerShell takes over. Evaluation expiry is tracked with slmgr; checkpoints protect against lab errors. This estate is used in every lesson from L03 onwards.

## 14. Further learning

- Microsoft: Windows Server 2025 evaluation — Microsoft Evaluation Center
- Microsoft: Hyper-V on Windows Server — learn.microsoft.com/windows-server/virtualization
- VirtualBox alternative guide — virtualbox.org/manual
- Course C01-L03: Creating virtual machines (prerequisite review)
