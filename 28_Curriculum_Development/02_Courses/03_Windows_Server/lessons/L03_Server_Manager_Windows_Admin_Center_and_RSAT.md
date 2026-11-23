---
id: C03-L03
title: "Server Manager, Windows Admin Center and RSAT"
course: C03
module: C03-M1
lesson_number: 3
status: draft
validated_on: null
level: beginner
type: hands-on
estimated_minutes: 120
---

# Server Manager, Windows Admin Center and RSAT

## 1. Lesson introduction

A Server Core machine has no Start menu, no desktop, and no MMC snap-ins. Yet you must manage it — install roles, view events, restart services — without touching it locally. This lesson introduces the three tool families that make remote administration practical: Server Manager (GUI dashboard on a Windows client), Windows Admin Center (browser-based, runs on the server or gateway), and RSAT (Remote Server Administration Tools — the MMC snap-ins and PowerShell modules for every Windows role). You will use all three to manage DC02 from CLIENT01 without ever opening a console session on DC02.

## 2. Prerequisites

| You need to be able to... | Taught in |
|---|---|
| Boot a Server Core VM and reach a PowerShell prompt | C03-L02 |
| Explain what roles and features are | C03-L01 |

## 3. Learning objectives

After this lesson you will be able to:

- Install roles and features with Server Manager and Install-WindowsFeature, locally and remotely
- Install Windows Admin Center and manage Server Core machines from a browser
- Install RSAT tools on Windows 11 as optional features and connect MMC snap-ins to remote servers
- Choose between GUI, WAC, RSAT, and PowerShell for a given administrative task

## 4. Conceptual explanation

### Server Manager

Server Manager is a Windows desktop application that provides a dashboard view of multiple servers: event log snapshots, service status, performance metrics, and role health. From Server Manager you can install roles and features on remote servers without opening a session on them. The underlying mechanism uses Windows Remote Management (WinRM).

### Windows Admin Center

Windows Admin Center (WAC) is a browser-based management gateway. You install it once — on APP01 in the lab — and from any browser you can connect to any server in your network. WAC extensions add management for specific roles: DNS, DHCP, Active Directory, Hyper-V, and more. WAC uses WinRM and CIM over WS-Management to reach target servers.

### RSAT

Remote Server Administration Tools is a collection of MMC snap-ins and PowerShell modules for managing Windows Server roles remotely from a Windows client. Install RSAT components as "Features on Demand" via the Settings app or PowerShell. Each component targets a specific role: AD DS Tools, DNS Manager, DHCP Manager, Group Policy Management, etc.

### Key terms

| Term | Definition |
|---|---|
| WinRM | Windows Remote Management; the HTTP(S)-based transport for remote administration |
| CIM | Common Information Model; replaced WMI as the standard query interface |
| WAC | Windows Admin Center; browser-based management gateway |
| RSAT | Remote Server Administration Tools; MMC snap-ins and PowerShell modules for role management |
| Features on Demand | Optional Windows capabilities installed with Add-WindowsCapability or the Settings app |
| MMC | Microsoft Management Console; the host for administrative snap-ins |

## 5. Architecture and working principles

```mermaid
%% C03-D03
graph LR
    CL[CLIENT01\nWindows 11]
    APP[APP01\nWindows Admin Center gateway]
    DC2[DC02\nServer Core\nTarget]
    CL -->|HTTPS :443| APP
    CL -->|WinRM :5985/5986\nMMC :445| DC2
    APP -->|WinRM :5985/5986| DC2
    CL -->|RSAT MMC snap-ins| DC2
```

## 6. Real-world engineering examples

**Brewbase IT team:** One administrator manages six Server Core domain controllers across two regions entirely from their Windows 11 workstation. Server Manager shows all six at a glance. For detailed work they use WAC (available from any browser, so they can administer from a laptop when travelling). PowerShell remoting handles scripted bulk changes.

**WAC vs RSAT decision:** WAC excels for one-off tasks on a single server — checking disk space, browsing event logs, managing services. RSAT's PowerShell modules are better for scripted operations across many servers. The two complement each other.

## 7. Technical demonstration

### Install Windows Admin Center on APP01

```powershell
# Download from aka.ms/WACDownload and run on APP01
# Or use PowerShell for unattended install:
$installer = "C:\Downloads\WindowsAdminCenter.msi"
Start-Process msiexec.exe -ArgumentList "/i $installer /qn /L*v C:\Logs\WAC.log SME_PORT=443 SSL_CERTIFICATE_OPTION=generate" -Wait
```

### Install RSAT on CLIENT01

```powershell
# List available RSAT features
Get-WindowsCapability -Online -Name RSAT* | Select-Object Name, State

# Install Active Directory tools and DNS Manager
Add-WindowsCapability -Online -Name "Rsat.ActiveDirectory.DS-LDS.Tools~~~~0.0.1.0"
Add-WindowsCapability -Online -Name "Rsat.Dns.Tools~~~~0.0.1.0"
```

### Add a remote server to Server Manager and install a feature remotely

```powershell
# From a Windows desktop with Server Manager:
# Server Manager → Manage → Add Servers → type DC02

# Or install a feature on a remote server with PowerShell:
Install-WindowsFeature -Name Telnet-Client -ComputerName DC02 -IncludeManagementTools
```

### Query remote server state with CIM

```powershell
Get-CimInstance -ComputerName DC02 -ClassName Win32_Service |
  Where-Object State -eq Running |
  Select-Object Name, StartMode | Sort-Object Name
```

## 8. Hands-on lab

**Lab C03-LAB03:** Manage Server Core without logging on to it.

See `labs/LAB03_Manage_Server_Core_without_logging_on_to_it/README.md`.

**Goal:** Install Windows Admin Center on APP01, install RSAT on CLIENT01, then from CLIENT01 install a feature on DC02, view its services and events, and restart it — without opening a console on DC02.

**Validation:** A script checks the installed feature state on DC02 and confirms WAC shows the connection.

## 9. Common mistakes and troubleshooting

| Mistake | Symptom | Fix |
|---|---|---|
| WinRM not enabled on target | "WinRM cannot complete the operation" | Run Enable-PSRemoting -Force on target |
| Firewall blocks WinRM | Connection times out | Allow port 5985 or 5986 inbound on target firewall |
| WAC uses self-signed cert | Browser shows certificate warning | Accept the exception in the lab; use a trusted cert in production |
| RSAT not installed for the role | MMC snap-in missing from Start menu | Install the matching RSAT feature with Add-WindowsCapability |
| Server Manager shows "Online — Pending Install" forever | WMI issue on target | Restart WMI service on target: Restart-Service winmgmt |

## 10. Best practices

- Enable PowerShell remoting (WinRM) on every server immediately after installation
- Use WAC for interactive administration; use PowerShell for scripted, repeatable changes
- Install only the RSAT tools you need; avoid installing the entire RSAT bundle
- In production, run WAC on a dedicated management server behind a jump host, not exposed to the internet
- Restrict WinRM access to management subnets using Windows Defender Firewall rules

## 11. Knowledge check

1. What transport protocol does Windows Admin Center use to reach Server Core machines?
2. How do you install RSAT tools on Windows 11?
3. What PowerShell cmdlet installs a Windows role or feature on a remote server?
4. What is the difference between Server Manager and Windows Admin Center?
5. What does "Features on Demand" mean in the context of RSAT?
6. What command verifies which RSAT features are currently installed on Windows 11?
7. Why is WAC installed on APP01 (Desktop Experience) rather than on a Server Core machine?
8. What port does WinRM use for HTTP transport by default?

## 12. Practical assignment

1. Install WAC on APP01 and verify you can connect to DC01 and DC02 from CLIENT01's browser.
2. Install the Active Directory RSAT tools and DNS Manager on CLIENT01.
3. From SERVER MANAGER on CLIENT01, add DC01 and DC02, then install the Telnet-Client feature on DC02 remotely. Confirm with Get-WindowsFeature on DC02.
4. Document the administrator's toolbox for three tasks: checking disk space, bulk-creating users, and viewing event logs — which tool is best for each and why.

## 13. Lesson summary

Three tool families make Server Core management practical: Server Manager (desktop dashboard for multi-server visibility and remote feature installation), Windows Admin Center (browser-based gateway with role-specific extensions), and RSAT (MMC snap-ins and PowerShell modules for detailed role management from a Windows client). All three rely on WinRM. The choice depends on the task: WAC for interactive exploration, PowerShell for scripted bulk operations, Server Manager for fleet overview.

## 14. Further learning

- Microsoft: Windows Admin Center documentation — learn.microsoft.com/windows-server/manage/windows-admin-center
- Microsoft: RSAT for Windows — search "Install RSAT Windows 11 Microsoft"
- Course C07-L14: PowerShell remoting in depth (WinRM configuration and security)
