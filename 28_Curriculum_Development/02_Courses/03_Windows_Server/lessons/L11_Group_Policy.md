---
id: C03-L11
title: "Group Policy"
course: C03
module: C03-M3
lesson_number: 11
status: draft
validated_on: null
level: intermediate
type: hands-on
estimated_minutes: 180
---

# Group Policy

## 1. Lesson introduction

Group Policy is the Windows mechanism for centrally enforcing settings across a domain: password policies, desktop configurations, drive maps, firewall rules, and software restrictions. It is powerful and complex — a GPO that is linked but not applying is one of the most common Windows support problems. This lesson teaches how Group Policy is stored, processed, and applied, and gives you the diagnostic tools (gpresult, the operational log) to find exactly why a policy is or is not applying.

## 2. Prerequisites

| You need to be able to... | Taught in |
|---|---|
| Create OUs and understand the AD object hierarchy | C03-L10 |
| Use PowerShell for server administration | C03-L04 |

## 3. Learning objectives

After this lesson you will be able to:

- Explain how GPOs are stored, linked, and processed (LSDOU order) and how precedence is resolved
- Create GPOs for security settings, mapped drives, and firewall rules and link them to the right OUs
- Use security filtering, enforcement, and block inheritance deliberately and explain loopback processing
- Diagnose a GPO that does not apply using gpresult, Resultant Set of Policy, and event logs

## 4. Conceptual explanation

### GPO components

A GPO has two parts:
- **Group Policy Container (GPC):** an AD object storing metadata and version numbers
- **Group Policy Template (GPT):** files in SYSVOL (`\\domain\SYSVOL\domain\Policies\{GUID}\`) containing settings

### LSDOU processing order

GPOs are applied in this order: Local → Site → Domain → OU (from parent OU to child OU). Later GPOs override earlier ones for the same setting, unless **Enforced** is set (enforced GPOs always win). **Block Inheritance** on an OU prevents GPOs from parent containers from applying.

### Security filtering and WMI filtering

By default all Authenticated Users receive a GPO. Security filtering restricts a GPO to a specific group. WMI filtering adds a Windows Management Instrumentation query as an additional condition (e.g. only apply if the OS version is Windows 11).

### Loopback processing

Loopback processing applies computer-configuration GPOs that target the computer to the user who logs on to that computer. Use it for shared machines (tills, kiosks) where the user experience should be dictated by the computer, not the user's OU.

### Key terms

| Term | Definition |
|---|---|
| LSDOU | Local, Site, Domain, OU — the Group Policy processing order |
| GPO | Group Policy Object |
| SYSVOL | A shared folder replicated to all DCs; holds GPT files |
| gpresult | Command-line tool that shows the RSoP (Resultant Set of Policy) for a user and computer |
| RSoP | Resultant Set of Policy — the net effect of all applied GPOs |
| Enforced | A link attribute that prevents child containers from blocking the GPO |

## 5. Architecture and working principles

```mermaid
%% C03-D10
flowchart TD
    LOCAL["Local GPO\n(C:\\Windows\\System32\\GroupPolicy)"]
    SITE["Site GPOs\n(linked to AD site)"]
    DOM["Domain GPOs\n(linked to domain root)"]
    POU["Parent OU GPOs\n(OU=Shops)"]
    COU["Child OU GPOs\n(OU=North)"]
    RESULT["Resultant Set of Policy\n(last writer wins for each setting)"]
    LOCAL --> SITE --> DOM --> POU --> COU --> RESULT
    note1["Block Inheritance stops\nSITE, DOM, POU unless Enforced"]
```

## 6. Real-world engineering examples

**Till lockdown GPO:** Brewbase shop tills run Windows 11 kiosk mode: no Task Manager, no Control Panel, a fixed desktop, and a specific mapped drive. These settings are applied by a GPO linked to the Shops OU with loopback processing enabled. The settings apply regardless of which user (barista or manager) logs on to the till.

**Password policy:** The Default Domain Policy sets a minimum password length of 14 characters. A Fine-Grained Password Policy applies a 20-character requirement to the Domain Admins group. FGPP overrides the domain password policy for specific groups and cannot be set via GPO.

## 7. Technical demonstration

### Create and link a GPO with PowerShell

```powershell
# Create the till lockdown GPO
$gpo = New-GPO -Name "Shops-TillLockdown" -Comment "Kiosk settings for shop tills"

# Link to the Shops OU
New-GPLink -Name "Shops-TillLockdown" -Target "OU=Shops,DC=corp,DC=brewbase,DC=test" -LinkEnabled Yes

# Edit settings via RSAT Group Policy Management Console (GUI recommended)
# Or use Registry-based settings via Set-GPRegistryValue:
Set-GPRegistryValue -Name "Shops-TillLockdown" -Key "HKCU\Software\Microsoft\Windows\CurrentVersion\Policies\System" `
    -ValueName "DisableTaskMgr" -Type DWord -Value 1
```

### Force and check GPO application

```powershell
# From CLIENT01 or any domain member:
gpupdate /force           # Force immediate policy refresh

gpresult /r               # Resultant Set of Policy summary (current user and computer)
gpresult /h "C:\gpreport.html" /f   # HTML report (opens in browser)
```

### Diagnose with the Group Policy operational log

```powershell
Get-WinEvent -LogName "Microsoft-Windows-GroupPolicy/Operational" -MaxEvents 50 |
  Where-Object Message -match "failed|error|warning" |
  Select-Object TimeCreated, Id, Message | Format-List
```

### Export a GPO report

```powershell
Get-GPOReport -Name "Shops-TillLockdown" -ReportType Html -Path "C:\Reports\TillLockdown.html"
```

## 8. Hands-on lab

**Lab C03-LAB11:** The till lockdown policy is not applying.

See `labs/LAB11_The_till_lockdown_policy_is_not_applying/README.md`.

**Goal:** Create GPOs for till lockdown, drive map, and firewall rules. A fault script then moves objects, adds a security filter, and disables a link. Use gpresult and the Group Policy operational log to find and fix each cause.

## 9. Common mistakes and troubleshooting

| Mistake | Symptom | Fix |
|---|---|---|
| Wrong OU link | GPO exists but settings not applied to target | Check the GPO links in GPMC; move the link to the correct OU |
| Security filter removed Authenticated Users | GPO applies to no one | Re-add "Authenticated Users" with Read and Apply Group Policy |
| Enforced not set, child blocks inheritance | Parent GPO silently not applied | Check Block Inheritance on the OU; set Enforce on the GPO if needed |
| Slow link detection triggers | Settings apply partially | Disable slow link detection or adjust threshold in Default Domain Policy |
| gpupdate needed | Settings from new GPO not visible | Run gpupdate /force on the target machine |

## 10. Best practices

- Never edit the Default Domain Policy for anything other than account policies (password, lockout, Kerberos)
- Use a separate GPO for each distinct policy area: one for security settings, one for drive maps, one for wallpaper
- Document every security filter and WMI filter — undocumented filters are the most common GPO "mystery" in support calls
- Run `gpresult /h report.html` before escalating a GPO problem; it shows exactly which GPOs applied and which did not

## 11. Knowledge check

1. What is the LSDOU order and why does it matter?
2. What is the difference between Enforced and Block Inheritance?
3. How does security filtering control which users or computers receive a GPO?
4. What tool shows the Resultant Set of Policy for a specific user and computer?
5. What command forces immediate Group Policy refresh on a domain member?
6. Where are Group Policy Template files stored?
7. What is loopback processing and when would you use it?
8. Which GPO settings control the domain-wide password policy?

## 12. Practical assignment

1. Create a GPO "Corp-PasswordPolicy" and set a minimum password length of 12 characters. Link it to the domain root.
2. Create a GPO "Shops-TillLockdown" and use Set-GPRegistryValue to disable Task Manager for users in the Shops OU.
3. Run gpresult /r on CLIENT01 (logged on as a Shops user) and verify both GPOs appear in the Applied GPOs list.
4. Remove Authenticated Users from the Shops-TillLockdown security filter and re-run gpresult. Observe and explain the change.

## 13. Lesson summary

GPOs are stored as a GPC in AD and a GPT in SYSVOL. They apply in LSDOU order; later overrides earlier for the same setting. Enforced forces a GPO through Block Inheritance. Security filtering restricts which principals receive a GPO. The diagnostic toolkit is gpresult (RSoP report) and the Group Policy operational event log. Loopback processing applies computer-configuration user settings to anyone who logs on to that computer.

## 14. Further learning

- Microsoft: Group Policy overview — learn.microsoft.com/windows-server/identity/ad-ds/manage/group-policy/group-policy-overview
- Microsoft: GroupPolicy module — learn.microsoft.com/powershell/module/grouppolicy
- Course C24: Enterprise Group Policy design and management at scale
