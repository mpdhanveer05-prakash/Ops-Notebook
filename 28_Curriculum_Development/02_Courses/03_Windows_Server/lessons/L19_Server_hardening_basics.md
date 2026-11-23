---
id: C03-L19
title: "Server hardening basics"
course: C03
module: C03-M6
lesson_number: 19
status: draft
validated_on: null
level: intermediate
type: hands-on
estimated_minutes: 120
---

# Server hardening basics

## 1. Lesson introduction

A freshly installed Windows Server has a wide attack surface. This lesson covers the core hardening steps for Brewbase's lab servers: rotating the local Administrator password with Windows LAPS (Local Administrator Password Solution), applying the Microsoft Security Compliance Toolkit (SCT) baselines, disabling unnecessary services and features, auditing with the Security Policy Editor, and reviewing local security policy settings that reduce exposure to common attacks.

## 2. Prerequisites

| You need to be able to... | Taught in |
|---|---|
| Use Group Policy to deploy settings | C03-L11 |
| Use PowerShell remoting to manage servers | C03-L17 |

## 3. Learning objectives

After this lesson you will be able to:

- Configure Windows LAPS to rotate the local Administrator password on a schedule and retrieve it from AD
- Apply the Microsoft Security Compliance Toolkit (SCT) Windows Server 2025 baseline GPO
- Disable unnecessary Windows features and services using PowerShell
- Explain the purpose of key security policy settings (account lockout, audit policy, UAC, SMB signing)

## 4. Conceptual explanation

### Windows LAPS

Windows LAPS (included in Windows Server 2022+ and Windows 11, also available via KB for older versions) rotates the local `Administrator` account password on each machine on a schedule (default: 30 days) and stores the new password in a protected AD attribute. Only authorized AD users can read the attribute. This eliminates the "same local admin password everywhere" problem that enables lateral movement in breaches.

### Microsoft Security Compliance Toolkit

The SCT provides GPO backups representing Microsoft-recommended security baselines for each Windows version. The Windows Server 2025 baseline covers: TLS 1.2+, SMB signing required, NTLMv2 only, UAC settings, audit policy, screen saver timeout, and many registry settings. Import the baseline GPO with the LGPO tool and link it to your server OU.

### Key hardening principles

| Principle | Example |
|---|---|
| Least privilege | No user is a local admin unless required |
| Attack surface reduction | Disable RDP and WinRM on servers that do not need remote management |
| Credential protection | Windows LAPS, disable LM/NTLM hash storage |
| Audit and detect | Enable success/failure auditing for logon, privilege use, object access |
| Encrypt in transit | SMB signing, TLS 1.2+, disable TLS 1.0/1.1 |

### Key terms

| Term | Definition |
|---|---|
| Windows LAPS | Built-in feature that rotates and stores local admin passwords in AD |
| SCT | Security Compliance Toolkit — Microsoft's baseline GPO collection |
| LGPO | Local Group Policy Object tool used to import/export GPO backups |
| SMB signing | Cryptographic signing of SMB packets to prevent man-in-the-middle relay attacks |
| UAC | User Account Control — requires elevation consent for admin operations |

## 5. Architecture and working principles

```mermaid
%% C03-D22
graph TD
    LAPS["Windows LAPS\n(rotates local Admin password every 30 days)"]
    AD["Active Directory\n(stores encrypted password in ms-LAPS-Password attribute)"]
    ADMIN["Authorized admin\n(reads password from AD)"]
    SRV["Windows Server"]
    LAPS -->|"Stores new password"| AD
    ADMIN -->|"Get-LapsADPassword"| AD
    AD -->|"Returns password"| ADMIN
    ADMIN -->|"Logs in as local Admin"| SRV
    SCT["SCT Baseline GPO"]
    GPO_LINK["OU=Servers GPO link"]
    SCT --> GPO_LINK
    GPO_LINK -->|"gpupdate"| SRV
```

## 6. Real-world engineering examples

**LAPS in a breach investigation:** A penetration test against Brewbase's lab found that the local Administrator account on every server had the same password (set during the OS build). Using that one password, the tester moved laterally from APP01 (which had an exploitable vulnerability) to DC01 within minutes. After implementing Windows LAPS, each machine has a unique, regularly rotated password, so lateral movement via shared local admin credentials is no longer possible.

**SCT baseline:** Before applying the SCT baseline, APP01 accepted NTLMv1 and had TLS 1.0 enabled for backward compatibility with a legacy scanner. The scanner was updated; the SCT baseline GPO disabled NTLMv1 and TLS 1.0/1.1 on all servers, closing two attack vectors while maintaining compatibility with all current services.

## 7. Technical demonstration

### Configure Windows LAPS

```powershell
# Update AD schema for LAPS (run once per domain, requires Schema Admins)
Update-LapsADSchema

# Enable LAPS on the OU (grants computers permission to write their own LAPS attribute)
Set-LapsADComputerSelfPermission -Identity "OU=Servers,DC=corp,DC=brewbase,DC=test"

# Create GPO with LAPS settings
# Set via GPO: Computer Config → Administrative Templates → System → LAPS
# - Enable password backup: Enabled (Back up to Active Directory)
# - Password age in days: 30
# - Password length: 20
# - Password complexity: Large letters, small letters, numbers, specials

# View LAPS password for a server (requires authorized AD permission)
Get-LapsADPassword -Identity APP01 -AsPlainText
```

### Apply SCT baseline

```powershell
# Download SCT from: https://www.microsoft.com/download/details.aspx?id=55319
# After extracting on DC01:
# 1. Import the WS2025 baseline GPO using LGPO.exe
# 2. Link to Servers OU in GPMC

# Verify audit policy (one setting from the baseline)
auditpol /get /subcategory:"Logon"
# Expected: Success and Failure auditing enabled
```

### Disable unnecessary features

```powershell
# Remove PowerShell 2.0 (no longer needed; reduces attack surface)
Disable-WindowsOptionalFeature -Online -FeatureName "MicrosoftWindowsPowerShellV2Root" -NoRestart

# Disable SMBv1 (legacy, exploited by EternalBlue/WannaCry)
Set-SmbServerConfiguration -EnableSMB1Protocol $false -Force

# Require SMB signing
Set-SmbServerConfiguration -RequireSecuritySignature $true -Force
Set-SmbClientConfiguration -RequireSecuritySignature $true -Force

# Disable unnecessary services (e.g. Print Spooler on non-print servers)
Stop-Service -Name Spooler -Force
Set-Service -Name Spooler -StartupType Disabled
```

### Audit policy

```powershell
# Enable advanced audit policy categories
auditpol /set /subcategory:"Logon" /success:enable /failure:enable
auditpol /set /subcategory:"Account Lockout" /success:enable /failure:enable
auditpol /set /subcategory:"Privilege Use" /success:enable /failure:enable

# Check audit policy
auditpol /get /category:* | Select-String "Enabled"
```

## 8. Hands-on lab

**Lab C03-LAB19:** Harden APP01 to the security baseline.

See `labs/LAB19_Harden_APP01_to_the_security_baseline/README.md`.

**Goal:** Enable LAPS on APP01, disable SMBv1, require SMB signing, disable unnecessary services, and verify the audit policy is enabled. A checklist validates each control.

## 9. Common mistakes and troubleshooting

| Mistake | Symptom | Fix |
|---|---|---|
| LAPS AD schema not updated | LAPS GPO applies but password not in AD | Run `Update-LapsADSchema` as Schema Admin |
| LAPS self-permission not set | Computer cannot write its own password | `Set-LapsADComputerSelfPermission` on the OU |
| SMB signing required breaks legacy clients | Older NAS/printer stops working | Use Negotiate (not Require) if legacy devices are still present; replace legacy devices |
| Disabling Print Spooler breaks legitimate print | No printing from that server | Only disable on servers that are not print servers |
| SCT baseline breaks custom application | App fails after baseline GPO applied | Test baseline on dev environment first; identify conflicting settings and add exceptions |

## 10. Best practices

- Apply LAPS to every Windows machine, including workstations and servers, in your domain
- Test SCT baselines on non-production servers before applying to production
- Keep an inventory of which services each server requires; disable all others
- Review the Security Event Log weekly for high-volume failed logon events (brute force indicators)

## 11. Knowledge check

1. What problem does Windows LAPS solve, and how does it store the managed password?
2. What is the Microsoft Security Compliance Toolkit (SCT)?
3. What cmdlet rotates and reads the LAPS-managed local admin password for APP01?
4. What command disables SMBv1 on a Windows server?
5. Why is disabling the Print Spooler service a recommended hardening step for non-print servers?
6. What audit policy subcategory records failed login attempts?
7. What command verifies which audit policy subcategories are enabled?
8. What SMB security setting prevents man-in-the-middle relay attacks?

## 12. Practical assignment

1. Update the AD schema for Windows LAPS and enable LAPS on the Servers OU.
2. Disable SMBv1 and enable SMB signing (require) on APP01.
3. Disable the Print Spooler service on APP01 (which has no print duties).
4. Enable audit policy for Logon (success and failure) on APP01.
5. Retrieve APP01's LAPS-managed password from AD.

## 13. Lesson summary

Server hardening reduces the attack surface by implementing least privilege, disabling unused features and services, and applying cryptographic controls. Windows LAPS eliminates shared local admin passwords by rotating and storing unique passwords per machine in Active Directory. The Microsoft Security Compliance Toolkit provides validated GPO baselines covering TLS, SMB signing, audit policy, NTLMv2, and many other controls. Disabling SMBv1, the Print Spooler, and legacy PowerShell reduces the attack surface without affecting modern workloads. Advanced audit policy provides the event log data needed to detect and investigate attacks.

## 14. Further learning

- Microsoft: Windows LAPS — learn.microsoft.com/windows-server/identity/laps
- Microsoft: Security Compliance Toolkit — microsoft.com/en-us/download/details.aspx?id=55319
- CIS Benchmarks for Windows Server 2025 — cisecurity.org/benchmark/microsoft_windows_server
