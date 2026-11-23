---
id: C03-L18
title: "Windows updates and servicing"
course: C03
module: C03-M6
lesson_number: 18
status: draft
validated_on: null
level: intermediate
type: mixed
estimated_minutes: 90
---

# Windows updates and servicing

## 1. Lesson introduction

Keeping Windows servers patched is a core operational responsibility. This lesson covers the Windows Server servicing model (LTSC vs. Semi-Annual Channel, now retired; LTSC 2025 lifecycle), how cumulative updates work, managing updates with the PSWindowsUpdate module and Windows Update for Business (GPO-based), and how to audit patch compliance across a fleet with PowerShell.

## 2. Prerequisites

| You need to be able to... | Taught in |
|---|---|
| Use PowerShell remoting for fleet management | C03-L17 |
| Create and link Group Policy Objects | C03-L11 |

## 3. Learning objectives

After this lesson you will be able to:

- Explain the Windows Server 2025 LTSC servicing lifecycle and cumulative update model
- Install and check for updates with the PSWindowsUpdate module
- Configure Windows Update for Business settings via GPO (defer quality updates, maintenance windows)
- Audit patch compliance across multiple servers with `Invoke-Command` and WMI/CIM

## 4. Conceptual explanation

### Servicing model

Windows Server 2025 is an LTSC (Long-Term Servicing Channel) release with a 10-year support lifecycle (5 years mainstream + 5 years extended). Updates are cumulative: each month's Patch Tuesday update includes all previous updates. You only need to install the latest cumulative update (LCU) to fully patch a server — there is no need to install historical updates in sequence.

### Update types

| Type | Description | Cadence |
|---|---|---|
| Cumulative Update (CU) | Quality and security fixes | Monthly (Patch Tuesday) |
| Security Update (SU) | Security-only subset of the CU | Monthly |
| Servicing Stack Update (SSU) | Updates the update installer itself | As needed |
| Feature Update | New OS features (LTSC does not receive regular feature updates) | LTSC: major release cycle |

### Windows Update for Business

Windows Update for Business (WUfB) replaces WSUS for cloud-managed environments. For on-premises AD environments with no internet access, WSUS (Windows Server Update Services) can still be used. WUfB is configured via GPO (Computer Configuration → Administrative Templates → Windows Components → Windows Update → Windows Update for Business). Key settings: defer quality updates by N days (creates a testing window before automatic install), configure maintenance window (day/time for automatic install and restart).

### Key terms

| Term | Definition |
|---|---|
| LTSC | Long-Term Servicing Channel — 10-year support lifecycle; no semi-annual feature updates |
| LCU | Latest Cumulative Update — includes all previous CUs |
| Patch Tuesday | The second Tuesday of each month — Microsoft's standard update release day |
| WUfB | Windows Update for Business — GPO/MDM policy-based update management |
| PSWindowsUpdate | Community PowerShell module for managing Windows Update from the CLI |

## 5. Architecture and working principles

```mermaid
%% C03-D21
flowchart LR
    MS["Microsoft Update\nor WSUS"]
    GPO["WUfB GPO\n(defer N days, maintenance window)"]
    SRV1["DC01\n(install after defer period)"]
    SRV2["APP01\n(install after defer period)"]
    CL["CLIENT01"]
    MS -->|"Cumulative updates"| GPO
    GPO -->|"Policy"| SRV1
    GPO -->|"Policy"| SRV2
    GPO -->|"Policy"| CL
```

## 6. Real-world engineering examples

**Patch window management:** Brewbase's servers cannot restart during business hours (the shop floor relies on the inventory API). A WUfB GPO defers quality updates by 7 days (allowing time to test the patch on dev servers first) and configures a maintenance window of Sunday 02:00–04:00 for automatic installation and restart. This ensures patches are applied within 14 days of release without disrupting trading hours.

**Compliance auditing:** After the December Patch Tuesday, the security team needed to confirm all 12 Windows servers had the December CU installed. Using `Invoke-Command` to query the WMI Win32_QuickFixEngineering class across all servers, they generated a CSV report showing each server's hotfix ID and install date in under a minute.

## 7. Technical demonstration

### Install PSWindowsUpdate module

```powershell
# Install from PowerShell Gallery (requires internet on the server or a proxy)
Install-Module -Name PSWindowsUpdate -Force -AllowClobber

# Check for available updates
Get-WindowsUpdate

# Install all available updates
Install-WindowsUpdate -AcceptAll -AutoReboot

# Install a specific KB
Install-WindowsUpdate -KBArticleID KB5034439 -AcceptAll
```

### Audit patch status

```powershell
# Check installed updates (locally)
Get-HotFix | Sort-Object InstalledOn -Descending | Select-Object -First 10

# Check update status via CIM
Get-CimInstance -ClassName Win32_QuickFixEngineering |
    Sort-Object InstalledOn -Descending | Select-Object HotFixID, InstalledOn | Select-Object -First 5

# Fleet audit via PowerShell remoting
$servers = "DC01","DC02","APP01","FS01"
Invoke-Command -ComputerName $servers -ScriptBlock {
    Get-HotFix | Sort-Object InstalledOn -Descending | Select-Object -First 1
} | Select-Object PSComputerName, HotFixID, InstalledOn | Sort-Object PSComputerName
```

### Configure Windows Update for Business via GPO

```powershell
# Registry keys that WUfB GPO sets (for reference; set via GPO not directly in production)
# Defer quality updates by 7 days
Set-ItemProperty -Path "HKLM:\SOFTWARE\Policies\Microsoft\Windows\WindowsUpdate\AU" `
    -Name "DeferQualityUpdates" -Value 1 -Type DWord
Set-ItemProperty -Path "HKLM:\SOFTWARE\Policies\Microsoft\Windows\WindowsUpdate\AU" `
    -Name "DeferQualityUpdatesPeriodInDays" -Value 7 -Type DWord
```

## 8. Hands-on lab

**Lab C03-LAB18:** APP01 is missing the latest security patch.

See `labs/LAB18_APP01_is_missing_the_latest_security_patch/README.md`.

**Goal:** Configure WUfB via GPO with a 7-day defer and Sunday maintenance window. Use PSWindowsUpdate to check and install updates on APP01. Build a fleet patch report for all servers.

## 9. Common mistakes and troubleshooting

| Mistake | Symptom | Fix |
|---|---|---|
| Update stuck at "Checking for updates" | WUAgentService hung | Restart Windows Update service: `Restart-Service wuauserv` |
| Updates failing with 0x8024401c | Cannot reach update server | Check proxy settings; verify DNS resolution for windowsupdate.microsoft.com |
| Server needs reboot but reboots not scheduled | Updates pending but never applied | Check `Get-WUInstalledUpdate` for pending reboots; configure maintenance window |
| WSUS approval required | Updates available but not shown | Approve updates in WSUS admin console |
| PSWindowsUpdate not available | Module not found | `Install-Module PSWindowsUpdate` from an internet-connected machine; copy to offline server |

## 10. Best practices

- Never install updates during business hours for production servers; use a maintenance window
- Test cumulative updates on a dev or staging server before deploying to production
- Keep at least one domain controller behind the update ring (patch it last) to allow rollback if the update breaks AD functionality
- Monitor for pending reboots after Patch Tuesday; `Get-WURebootStatus` or check HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\WindowsUpdate\Auto Update\RebootRequired

## 11. Knowledge check

1. What does LTSC stand for and what is the support lifecycle for Windows Server 2025 LTSC?
2. What is a cumulative update and why does the cumulative model simplify patching?
3. What module provides PowerShell cmdlets for managing Windows Update from the command line?
4. What cmdlet checks for and lists available Windows updates?
5. What cmdlet audits installed hotfixes/patches on a local or remote Windows machine?
6. What is the purpose of the quality update deferral setting in Windows Update for Business?
7. What WMI class can be queried to get a list of installed hotfixes?
8. How do you check whether a Windows Server needs a reboot after updates?

## 12. Practical assignment

1. Install the PSWindowsUpdate module on APP01.
2. Run `Get-WindowsUpdate` and list any available updates.
3. Create a GPO that defers quality updates by 7 days and apply it to the servers OU.
4. Use `Invoke-Command` to query the most recently installed hotfix on each of DC01, DC02, and APP01.

## 13. Lesson summary

Windows Server 2025 LTSC receives monthly cumulative updates that include all previous fixes. The cumulative model means you only need the latest CU to fully patch a server. PSWindowsUpdate provides CLI management of Windows Update. Windows Update for Business (via GPO) allows deferral and scheduling of updates to create testing windows and prevent business-hours restarts. Fleet patch compliance can be audited with `Invoke-Command` querying `Get-HotFix` or the CIM Win32_QuickFixEngineering class across all servers.

## 14. Further learning

- Microsoft: Windows Server 2025 lifecycle — learn.microsoft.com/lifecycle/products/windows-server-2025
- Microsoft: Windows Update for Business — learn.microsoft.com/windows/deployment/update/waas-manage-updates-wufb
- PSWindowsUpdate module: github.com/mgajda83/PSWindowsUpdate
