---
id: C03-L09
title: "Deploy a resilient domain"
course: C03
module: C03-M3
lesson_number: 9
status: draft
validated_on: null
level: intermediate
type: hands-on
estimated_minutes: 180
---

# Deploy a resilient domain

## 1. Lesson introduction

In this lesson you turn the two Server Core VMs (DC01, DC02) into a resilient Active Directory domain: `corp.brewbase.test`. You will promote DC01 as the first domain controller using Install-ADDSForest, add DC02 as a second domain controller for resilience, configure the time synchronisation hierarchy, and join APP01 and CLIENT01 to the domain. By the end, dcdiag and repadmin should report no errors.

## 2. Prerequisites

| You need to be able to... | Taught in |
|---|---|
| Explain the AD logical structure, Kerberos, and FSMO roles | C03-L08 |
| Connect to a Server Core VM and run PowerShell | C03-L03 |
| Explain DNS SRV records and AD dependency on DNS | C03-L08 |

## 3. Learning objectives

After this lesson you will be able to:

- Promote the first domain controller with Install-ADDSForest and verify it with dcdiag and the AD module
- Add a second domain controller and verify replication with repadmin
- Configure the PDC emulator as the authoritative time source and verify w32tm on members
- Join Windows Server and Windows 11 machines to the domain with Add-Computer

## 4. Conceptual explanation

### Promotion sequence

DC01 promotion creates: the NTDS.dit database, AD-integrated DNS zone for corp.brewbase.test, the SYSVOL share (for Group Policy), and the first copy of the five FSMO roles. The DSRM (Directory Services Restore Mode) password is set during promotion — keep it safe, it allows offline AD repair.

### Two DC resilience

A single DC is a single point of failure. With two DCs, if DC01 is offline: clients can still authenticate against DC02, DNS still resolves, and Group Policy still applies. When DC01 recovers, replication restores any changes made during the outage.

### Time hierarchy

Kerberos fails if the time skew between client and KDC exceeds 5 minutes. The PDC Emulator (DC01) synchronises from an external NTP source. All other DCs synchronise from the PDC Emulator. All domain members (servers, clients) synchronise from the domain hierarchy automatically.

### Key terms

| Term | Definition |
|---|---|
| Install-ADDSForest | PowerShell cmdlet to promote the first DC and create a new forest |
| Install-ADDSDomainController | Cmdlet to promote an additional DC into an existing domain |
| dcdiag | Built-in tool that runs diagnostic tests against a domain controller |
| repadmin | AD replication administration tool |
| DSRM | Directory Services Restore Mode; a boot mode for offline AD repair |
| w32tm | Windows Time service command-line tool |

## 5. Architecture and working principles

```mermaid
%% C03-D08
sequenceDiagram
    participant DC1 as DC01 (new forest)
    participant DC2 as DC02
    participant AP as APP01
    participant CL as CLIENT01
    DC1->>DC1: Install-ADDSForest\ncreates NTDS.dit, DNS, SYSVOL
    DC2->>DC1: Install-ADDSDomainController\nreplicates from DC01
    DC1-->>DC2: Initial replication\n(NTDS.dit + SYSVOL)
    AP->>DC1: Add-Computer -DomainName corp.brewbase.test
    CL->>DC1: Add-Computer -DomainName corp.brewbase.test
    DC1<-->DC2: Ongoing replication
```

## 6. Real-world engineering examples

**Brewbase deployment:** DC01 was promoted first on a Thursday evening with two administrators watching. After the first replication to DC02 completed successfully (verified with repadmin /replsummary), DC01 was restarted and clients joined the domain. Having DC02 replicated before client joins meant that if DC01 failed during the join process, DC02 could answer authentication requests.

**Time sync incident:** After a Hyper-V host clock drift, APP01 stopped accepting Kerberos tickets. The fix: `w32tm /resync /force` on APP01, which pulled the correct time from the domain hierarchy. This resolved in 30 seconds; the outage could have been prevented with monitoring on the domain time hierarchy.

## 7. Technical demonstration

### Promote DC01 (the first domain controller)

```powershell
# On DC01 — install the AD DS role first
Install-WindowsFeature AD-Domain-Services -IncludeManagementTools

# Promote DC01 as the first DC in a new forest
Install-ADDSForest `
    -DomainName "corp.brewbase.test" `
    -DomainNetBiosName "CORP" `
    -ForestMode WinThreshold `
    -DomainMode WinThreshold `
    -InstallDns `
    -SafeModeAdministratorPassword (ConvertTo-SecureString "DSRM@P@ssw0rd1" -AsPlainText -Force) `
    -Force
# DC01 reboots automatically after promotion
```

### Promote DC02 (additional domain controller)

```powershell
# On DC02 — set DNS to DC01 first
Set-DnsClientServerAddress -InterfaceAlias "Ethernet" -ServerAddresses 192.168.10.10

Install-WindowsFeature AD-Domain-Services -IncludeManagementTools

Install-ADDSDomainController `
    -DomainName "corp.brewbase.test" `
    -InstallDns `
    -SafeModeAdministratorPassword (ConvertTo-SecureString "DSRM@P@ssw0rd1" -AsPlainText -Force) `
    -Credential (Get-Credential CORP\Administrator) `
    -Force
```

### Verify with dcdiag and repadmin

```powershell
dcdiag /v                        # Comprehensive DC tests
repadmin /replsummary            # Replication summary (shows failures)
repadmin /showrepl               # Detailed replication topology
Get-ADDomainController -Filter * | Select-Object Name, Site, IsGlobalCatalog
```

### Configure time (on DC01 as PDC Emulator)

```powershell
w32tm /config /manualpeerlist:"time.windows.com,0x8 pool.ntp.org,0x8" /syncfromflags:manual /reliable:yes /update
Restart-Service w32tm
w32tm /resync /force
w32tm /query /status
```

### Join member machines to the domain

```powershell
# On APP01 and CLIENT01:
Add-Computer -DomainName "corp.brewbase.test" -Credential (Get-Credential CORP\Administrator) -Restart
```

## 8. Hands-on lab

**Lab C03-LAB09:** Build corp.brewbase.test with two domain controllers.

See `labs/LAB09_Build_corp_brewbase_test_with_two_domain_controllers/README.md`.

**Goal:** Promote DC01, add DC02, join APP01 and CLIENT01, configure time. Validation runs dcdiag, repadmin, and a domain logon from CLIENT01.

## 9. Common mistakes and troubleshooting

| Mistake | Symptom | Fix |
|---|---|---|
| DNS not set to DC01 on DC02 before promotion | "Domain not found" error during Install-ADDSDomainController | Set DC02's DNS to 192.168.10.10 before promotion |
| Weak DSRM password | Promotion fails (complexity requirement) | Use a strong password with uppercase, lowercase, number, and symbol |
| DNS IP not updated after domain join | Clients use external DNS; SRV lookups fail | After join, set DNS to domain controller IPs only |
| Time not synchronised | Kerberos error 0x17 | Force resync on the out-of-sync machine with w32tm /resync /force |
| repadmin /replsummary shows "FAIL" | Replication not complete or errors | Check network connectivity; run repadmin /showrepl for detail |

## 10. Best practices

- Promote at least two DCs in every domain before joining any clients
- Take a "clean domain" checkpoint on both DCs after promotion and before joining members
- Verify replication is healthy before proceeding to the next step
- Both DCs should be global catalog servers in a single-domain forest
- Document the DSRM password in a secure location (password manager)

## 11. Knowledge check

1. What PowerShell cmdlet creates a new AD forest and promotes the first DC?
2. What is the DSRM password used for?
3. What command verifies that Active Directory replication is healthy?
4. Why should DC02 point to DC01 for DNS before the second promotion?
5. What is the time skew tolerance for Kerberos authentication?
6. How do you join a Windows machine to the domain from PowerShell?
7. What does `repadmin /replsummary` show?
8. Which DC should be configured as the authoritative NTP time source?

## 12. Practical assignment

1. Promote DC01 using Install-ADDSForest. Wait for it to reboot and log on with CORP\Administrator.
2. Promote DC02 using Install-ADDSDomainController. Verify replication with repadmin /replsummary.
3. Join APP01 and CLIENT01 to the domain. Verify with Get-ADComputer -Filter *.
4. Configure DC01 as the NTP source and verify on APP01 with w32tm /query /status.

## 13. Lesson summary

DC01 is promoted with Install-ADDSForest; DC02 joins the domain with Install-ADDSDomainController. Replication between the two DCs provides resilience: if one fails, the other continues to serve authentication and DNS requests. The PDC Emulator (DC01) must synchronise from an external NTP source; all other domain members synchronise from the domain hierarchy. dcdiag and repadmin are the standard verification tools after every change to the DC infrastructure.

## 14. Further learning

- Microsoft: Install AD DS — learn.microsoft.com/windows-server/identity/ad-ds/deploy/install-active-directory-domain-services
- Microsoft: dcdiag documentation — learn.microsoft.com/windows-server/administration/windows-commands/dcdiag
- Course C18: Azure AD / Entra ID and hybrid identity (connects to this on-premises domain)
