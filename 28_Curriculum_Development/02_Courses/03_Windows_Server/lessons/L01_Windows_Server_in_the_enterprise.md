---
id: C03-L01
title: "Windows Server in the enterprise"
course: C03
module: C03-M1
lesson_number: 1
status: draft
validated_on: null
level: beginner
type: concept
estimated_minutes: 90
---

# Windows Server in the enterprise

## 1. Lesson introduction

Walk into any mid-sized company's server room and you will find Windows Server running Active Directory, DNS, file shares, and line-of-business applications. It underpins identity for millions of organisations worldwide. For a DevOps engineer, understanding how Windows Server is structured — its kernel, services, editions, and lifecycle — is as essential as knowing Linux. This lesson maps the terrain before you build anything.

Brewbase operates a chain of coffee shops across India. Its Windows estate includes two domain controllers, an application server hosting the .NET inventory API on IIS, and a client workstation used by administrators. You will build that estate in the next lesson; here you understand why each design choice was made.

## 2. Prerequisites

| You need to be able to... | Taught in |
|---|---|
| Create a virtual machine from an ISO | C01-L03 |
| Explain what a process, a service and an IP address are | C01-L17 |

## 3. Learning objectives

After this lesson you will be able to:

- Describe the Windows Server architecture — kernel and user mode, the Service Control Manager, the registry, and NTFS
- Compare Standard, Datacenter and Datacenter Azure Edition and Server Core versus Desktop Experience
- Explain the Long-Term Servicing Channel lifecycle and why end-of-support dates matter
- Identify the roles a typical organisation runs on Windows Server and the problem each solves

## 4. Conceptual explanation

### Kernel and user mode

Windows separates code into two rings. The kernel runs in privileged mode: the Hardware Abstraction Layer (HAL), kernel itself, drivers, and the Executive subsystems. User-mode code — services, applications, the Windows Subsystem for Linux — runs with restricted access and must call the kernel through the Win32 API. A crash in a driver can bring down the system; a crash in a service does not.

### Services and the Service Control Manager

A Windows service is a long-running process managed by the Service Control Manager (SCM). Every service has a startup type (Automatic, Automatic Delayed, Manual, Disabled), one or more dependencies, and a recovery action for failures. Active Directory, DNS, IIS, and the Windows Update agent all run as services.

### The registry

The registry is a hierarchical database that stores configuration for the OS, services, and applications. The critical hives are HKEY_LOCAL_MACHINE (system-wide) and HKEY_CURRENT_USER (per-user). Administrators read and write the registry with PowerShell's registry PSDrive (`HKLM:\`, `HKCU:\`) rather than regedit for repeatability.

### Editions and installation options

| Edition | Key capability | Licensing |
|---|---|---|
| Standard | Two Hyper-V VMs included | Per-core + CAL |
| Datacenter | Unlimited Hyper-V VMs, Storage Spaces Direct | Per-core + CAL |
| Datacenter Azure Edition | Hotpatching via Azure Arc | Azure only |

Installation options:
- **Server Core** — no desktop shell; smaller attack surface; managed remotely. The default and preferred choice.
- **Desktop Experience** — full GUI. Use for roles that require it (e.g. a Windows Admin Center gateway).

### Servicing and lifecycle

Windows Server follows the Long-Term Servicing Channel (LTSC). Releases receive five years of mainstream support and five years of extended support. Key dates: Windows Server 2022 ended mainstream support in October 2026. Windows Server 2025 is the current release. Never run a version past its extended support end date in production.

### Key terms

| Term | Definition |
|---|---|
| HAL | Hardware Abstraction Layer; isolates the kernel from hardware differences |
| SCM | Service Control Manager; starts, stops and monitors Windows services |
| Roles | Named groups of features that deliver a server function (DNS, AD DS, IIS) |
| CAL | Client Access Licence; required for each user or device connecting to the server |
| NTFS | Default Windows file system; supports permissions, encryption, compression |
| ReFS | Resilient File System; designed for large volumes and checksumming |

## 5. Architecture and working principles

```mermaid
%% C03-D01
graph TD
    HW[Hardware]
    HAL[Hardware Abstraction Layer]
    KRN[Windows Kernel + Executive]
    DRV[Drivers]
    SCM[Service Control Manager]
    SVC[Services<br/>AD DS · DNS · IIS · etc.]
    APP[User Applications<br/>PowerShell · Server Manager · WAC]
    HW --> HAL --> KRN
    KRN --> DRV
    KRN --> SCM
    SCM --> SVC
    KRN --> APP
    SVC --> APP
```

The Service Control Manager sits between the kernel and the services it manages. When a service crashes, the SCM applies the configured recovery action — restart, run a program, or reboot — without kernel intervention.

## 6. Real-world engineering examples

**Brewbase head office:** The company runs Windows Server 2025 on two Server Core domain controllers (DC01, DC02) for resilience, and one Desktop Experience server (APP01) that hosts Windows Admin Center and IIS. Desktop Experience is used only where the GUI is needed; Server Core reduces the attack surface and the patch footprint on the DCs.

**End-of-support risk:** A Brewbase supplier still ran Windows Server 2012 R2 when its extended security updates expired. Within three months of expiry, an unpatched vulnerability allowed a ransomware attack. Modern estates map every server against the Microsoft lifecycle page and plan migrations before the support window closes.

## 7. Technical demonstration

### Query the OS version and edition in PowerShell

```powershell
Get-ComputerInfo -Property OsName, OsVersion, WindowsEditionId, OsInstallDate
```

### List all installed server roles

```powershell
Get-WindowsFeature | Where-Object Installed -eq $true | Select-Object Name, DisplayName
```

### Check evaluation expiry

```powershell
# From an elevated prompt on the server
slmgr /dlv
# Or in PowerShell:
(Get-WmiObject -Class SoftwareLicensingProduct -Filter "Name like 'Windows%'" |
 Where-Object LicenseStatus -eq 1).EvaluationEndDate
```

### Browse the registry from PowerShell

```powershell
Get-ItemProperty -Path "HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion" |
  Select-Object ProductName, CurrentBuild, DisplayVersion
```

## 8. Hands-on lab

There is no hands-on lab for this lesson. The lab environment is built in L02. Use the time to read the Microsoft Windows Server documentation and confirm your host computer meets the hardware requirements for the lab estate.

## 9. Common mistakes and troubleshooting

| Mistake | Consequence | Fix |
|---|---|---|
| Choosing Desktop Experience on all servers | Larger attack surface; more patch reboots | Use Server Core as the default; add GUI only where required |
| Ignoring support lifecycle | Running unsupported OS; compliance failures | Check aka.ms/WindowsLifecycle before deploying |
| Editing the registry by hand for every server | Drift between servers | Use Group Policy or DSC to manage registry values at scale |
| Confusing editions | Missing features or unnecessary cost | Standard for ≤2 VMs; Datacenter for virtualisation hosts |

## 10. Best practices

- Choose Server Core for domain controllers and headless roles
- Verify evaluation expiry with `slmgr /dlv` before starting lab work
- Never run any Windows Server version past its extended support date
- Track all servers against the Microsoft Lifecycle page — automate the check
- Understand that CALs are required; in a lab, evaluation media covers this

## 11. Knowledge check

1. What two modes does Windows separate code execution into, and which one can crash the system?
2. Name three startup types available to a Windows service.
3. What is the difference between Windows Server Standard and Datacenter editions?
4. What does "Server Core" mean and why is it preferred for domain controllers?
5. What does the Long-Term Servicing Channel (LTSC) mean for support lifecycle?
6. Which PowerShell cmdlet lists all installed Windows Server roles?
7. What command verifies the remaining evaluation days on a Windows Server installation?
8. Name two registry hives and describe what each stores.

## 12. Practical assignment

1. Navigate to the Microsoft Lifecycle page (search "Windows Server lifecycle Microsoft") and record the mainstream and extended support end dates for Windows Server 2019, 2022, and 2025.
2. Find a device running Windows (your workstation or a VM) and run `Get-ComputerInfo -Property OsName, OsVersion, WindowsEditionId`. Record the output.
3. Run `Get-WindowsFeature | Where-Object Installed -eq $true` and list three installed features.
4. Write two sentences explaining why a large Hyper-V host would choose Datacenter edition over Standard.

## 13. Lesson summary

Windows Server organises its code into kernel mode and user mode. The Service Control Manager starts and monitors services — the building blocks of every server role. Editions (Standard, Datacenter, Datacenter Azure Edition) and installation options (Server Core, Desktop Experience) are distinct choices that affect licensing, capability, and attack surface. Windows Server follows the LTSC model: know the support lifecycle dates before you deploy, and plan upgrades before extended support ends.

## 14. Further learning

- Microsoft: Windows Server 2025 documentation — learn.microsoft.com/windows-server
- Microsoft: Windows Server lifecycle — search "Windows Server lifecycle Microsoft"
- Book: *Windows Server 2022 Inside Out* by Orin Thomas (concepts carry forward to 2025)
- Course C07: PowerShell scripting in depth (the language used to manage Windows Server throughout this course)
