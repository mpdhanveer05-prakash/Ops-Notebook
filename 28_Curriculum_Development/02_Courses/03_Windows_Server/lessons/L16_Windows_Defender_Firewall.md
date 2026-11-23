---
id: C03-L16
title: "Windows Defender Firewall"
course: C03
module: C03-M5
lesson_number: 16
status: draft
validated_on: null
level: intermediate
type: hands-on
estimated_minutes: 120
---

# Windows Defender Firewall

## 1. Lesson introduction

Windows Defender Firewall with Advanced Security (WDFAS) is the host-based firewall built into every Windows Server and Windows 11 machine. This lesson teaches you to manage firewall rules with the NetSecurity PowerShell module, understand the three network profiles, deliver rules via GPO at scale, and diagnose connectivity problems with firewall logs and the Windows Filtering Platform (WFP) audit events.

## 2. Prerequisites

| You need to be able to... | Taught in |
|---|---|
| Understand TCP/IP port and protocol basics | C04-L04 |
| Create and link Group Policy Objects | C03-L11 |

## 3. Learning objectives

After this lesson you will be able to:

- Explain the three Windows Firewall profiles (Domain, Private, Public) and when each applies
- Create inbound and outbound firewall rules with the NetSecurity module
- Deliver firewall rules to multiple machines via a Group Policy Object
- Use firewall logging and WFP audit events to diagnose blocked connections

## 4. Conceptual explanation

### Network profiles

Windows assigns a network profile to each connected interface:

- **Domain profile:** Active when the machine can reach a domain controller; most permissive (for internal trusted traffic)
- **Private profile:** Manually assigned for home/trusted networks; moderately permissive
- **Public profile:** Default for unknown networks (coffee shop, hotel); most restrictive

Firewall rules can be scoped to one, two, or all three profiles. A rule with Profile=Domain only applies when the machine is connected to the domain network.

### Rule evaluation

Rules are evaluated in order: Block rules always win over Allow rules for the same traffic, regardless of rule order. Within Allow rules, the most specific match wins. The default action when no rule matches is Block for inbound and Allow for outbound.

### GPO firewall rules

Firewall rules can be delivered via Computer Configuration → Windows Settings → Security Settings → Windows Defender Firewall with Advanced Security. These GPO-delivered rules are listed as "Group Policy" rules in `Get-NetFirewallRule` and cannot be overridden by local rules (unless you allow merging in the firewall profile settings).

### Key terms

| Term | Definition |
|---|---|
| Network profile | Domain / Private / Public — determines which rule set applies |
| Inbound rule | Controls traffic arriving at the machine |
| Outbound rule | Controls traffic leaving the machine |
| WFP | Windows Filtering Platform — the kernel callout driver that enforces firewall rules |
| Stealth mode | Default behavior — blocked inbound connections receive no ICMP unreachable response |

## 5. Architecture and working principles

```mermaid
%% C03-D20
flowchart TD
    CL["Client connection\nattempt"]
    WFP["Windows Filtering Platform\n(kernel)"]
    RULES["Firewall rules\n(Domain/Private/Public profile)"]
    APP["Application\n(e.g. IIS :443)"]
    LOG["Firewall log\n%systemroot%\\system32\\LogFiles\\Firewall\\pfirewall.log"]
    CL -->|"TCP SYN"| WFP
    WFP -->|"Match rules"| RULES
    RULES -->|"Allow"| APP
    RULES -->|"Block (drop)"| LOG
```

## 6. Real-world engineering examples

**GPO firewall delivery:** After deploying the inventory API on APP01, the team manually added a firewall rule on APP01 to allow inbound TCP 443. When APP01 was rebuilt six months later, the rule was lost and the API became unreachable. Switching to GPO delivery meant the rule was automatically applied to APP01 (and any future app server in the same OU) during the next GPO refresh, without manual intervention.

**Diagnosis with firewall log:** A developer reported that CLIENT01 could not reach APP01 on port 5432 (PostgreSQL). `Test-NetConnection APP01 -Port 5432` timed out. Enabling the firewall log on APP01 and running `Get-Content pfirewall.log | Select-String "5432"` showed DROP entries from CLIENT01's IP. Adding an inbound Allow rule for TCP 5432 (source limited to the app subnet) fixed connectivity.

## 7. Technical demonstration

### Manage firewall rules

```powershell
# View current rules (inbound, enabled)
Get-NetFirewallRule -Direction Inbound -Enabled True | Select-Object Name, DisplayName, Action, Profile

# Allow inbound HTTPS (443) on the domain profile
New-NetFirewallRule -Name "Allow-HTTPS-Inbound" -DisplayName "Allow HTTPS Inbound" `
    -Direction Inbound -Protocol TCP -LocalPort 443 -Action Allow -Profile Domain

# Allow inbound IIS port 8080 from specific subnet
New-NetFirewallRule -Name "Allow-IIS-8080" -DisplayName "Allow IIS Dev Port 8080" `
    -Direction Inbound -Protocol TCP -LocalPort 8080 -Action Allow `
    -RemoteAddress "192.168.10.0/24" -Profile Domain

# Remove a rule
Remove-NetFirewallRule -Name "Allow-IIS-8080"

# Temporarily disable a rule for testing
Disable-NetFirewallRule -Name "Allow-HTTPS-Inbound"
Enable-NetFirewallRule -Name "Allow-HTTPS-Inbound"
```

### Enable firewall logging

```powershell
# Enable logging of dropped packets on the Domain profile
Set-NetFirewallProfile -Profile Domain `
    -LogFileName "%systemroot%\system32\LogFiles\Firewall\pfirewall.log" `
    -LogMaxSizeKilobytes 4096 `
    -LogBlocked True `
    -LogAllowed False

# Read the log
Get-Content "$env:SystemRoot\System32\LogFiles\Firewall\pfirewall.log" -Tail 50 |
    Where-Object { $_ -match "DROP" }
```

### Deliver rules via GPO

```powershell
# Create GPO
$gpo = New-GPO -Name "AppServers-FirewallRules"

# Link to App Servers OU
New-GPLink -Name "AppServers-FirewallRules" -Target "OU=AppServers,DC=corp,DC=brewbase,DC=test"

# Add firewall rule via LGPO/GPO (requires RSAT or Group Policy cmdlets)
# In practice, use GPMC GUI: Computer Config → Windows Settings → Security Settings → WDFAS
```

## 8. Hands-on lab

**Lab C03-LAB16:** CLIENT01 cannot reach the inventory API on port 443.

See `labs/LAB16_CLIENT01_cannot_reach_the_inventory_API/README.md`.

**Goal:** Add and verify inbound firewall rules on APP01 via GPO. A fault script adds a conflicting block rule and disables the Allow rule. Diagnose with the firewall log and WFP auditing; fix the conflict and confirm connectivity.

## 9. Common mistakes and troubleshooting

| Mistake | Symptom | Fix |
|---|---|---|
| Block rule exists for same port | Allow rule present but traffic still blocked | Block wins over Allow — find and remove the block rule |
| Wrong profile | Rule created for Private but machine is on Domain profile | Set Profile to Domain or Any |
| GPO rule blocked by local rule | Local block rule overrides GPO allow | Check GPO merge settings; remove conflicting local rule |
| Firewall log not enabled | Cannot determine if traffic is being blocked | `Set-NetFirewallProfile -LogBlocked True` |
| Stealth mode | Client sees timeout, not connection refused | Expected behavior — blocked drops are silent by default |

## 10. Best practices

- Always scope firewall rules to the smallest required source: specific IP ranges, not 0.0.0.0/0
- Deliver production firewall rules via GPO, not manually — manual rules are lost on rebuild
- Enable firewall logging for the Domain profile in all production environments (write to Windows Event Log for centralized collection)
- Never disable Windows Defender Firewall entirely — disable individual rules instead

## 11. Knowledge check

1. What are the three Windows Firewall network profiles and when does each apply?
2. What is the default action for inbound traffic that matches no rule?
3. What module provides the PowerShell cmdlets for managing Windows Firewall rules?
4. What cmdlet creates a new inbound firewall rule?
5. How do Block rules interact with Allow rules when both match the same traffic?
6. What command enables firewall logging for dropped packets on the Domain profile?
7. What is the advantage of delivering firewall rules via GPO instead of configuring them manually?
8. What tool can you use to test whether a TCP port is reachable from a Windows client?

## 12. Practical assignment

1. On APP01, create an inbound Allow rule for TCP 443 on the Domain profile.
2. Create an inbound Allow rule for TCP 8080 limited to the `192.168.10.0/24` subnet.
3. Enable firewall logging for dropped packets on APP01's Domain profile.
4. From CLIENT01, run `Test-NetConnection APP01 -Port 443` and confirm it succeeds.

## 13. Lesson summary

Windows Defender Firewall with Advanced Security protects Windows servers with per-interface network profiles (Domain, Private, Public). Inbound rules control traffic arriving at the machine; outbound rules control traffic leaving. Block rules always override Allow rules. Firewall rules can be delivered at scale via Group Policy, ensuring consistency across all machines in an OU. Firewall logging records dropped packets to `pfirewall.log`; WFP audit events in the Security log provide even more detail for diagnosing blocked connections.

## 14. Further learning

- Microsoft: Windows Defender Firewall documentation — learn.microsoft.com/windows/security/threat-protection/windows-firewall
- Microsoft: NetSecurity module — learn.microsoft.com/powershell/module/netsecurity
- Lesson C03-L11: Group Policy — delivering settings via GPO
