---
id: C24-L10
title: "Enterprise Active Directory design"
course: C24
module: C24-M4
lesson_number: 10
status: draft
validated_on: null
level: advanced
type: hands-on
estimated_minutes: 210
---

## 1. Lesson introduction

A single-site Active Directory domain works adequately for a small company. For Brewbase — head office, a data centre, a secondary site, and 40 shops — AD replication between sites must be engineered explicitly. This lesson extends the C03 single-domain setup to a multi-site design, adds tiered administration and troubleshoots the replication failures that interrupt shop authentication.

## 2. Prerequisites

- C03-L08: Active Directory installation and promotion
- C03-L09: Group Policy and DNS
- C03-L11: AD sites and trusts
- C24-L02: The lab estate (Brewbase scenario)

## 3. Learning objectives

By the end of this lesson you will be able to:

1. Design a forest, domain, OU, site and DC placement plan for a multi-site organisation
2. Configure AD sites, subnets and site links and verify the replication topology with repadmin
3. Explain the tiered administration model and privileged access workstations and apply admin tiering to OUs and GPOs
4. Diagnose and repair AD replication failures caused by DNS, time, connectivity and lingering objects

## 4. Conceptual explanation

### Single forest, single domain

The recommended default for most enterprises is a **single forest with a single domain**. Additional domains or forests are justified only when:
- **Separate organisations merge** (trust between existing forests)
- **Different Kerberos policy requirements** (e.g., password policy per subdomain, achievable with PSOs in a single domain since Windows Server 2008)
- **Regulatory separation** (some compliance regimes require organisational separation)
- **Account forest + resource forest** (privileged accounts in a separate forest; uncommon)

The Brewbase domain: `brewbase.local` (a single domain in a single forest).

**Child domains** (e.g., `shops.brewbase.local`) add complexity without benefit for most organisations. All Brewbase sites are in `brewbase.local`.

### Sites, subnets and site links

AD uses sites to control **replication topology** and **authentication locality**:
- **Site**: represents a physical location with fast (usually LAN-speed) internal connectivity
- **Subnet**: an IP prefix associated with a site. When a client connects, AD uses its IP to identify its site and direct it to the nearest DC
- **Site link**: the connection between two sites; has a cost (lower = preferred) and a schedule (when replication is allowed)

For Brewbase:
- Site `HQ`: Head Office (10.0.100.0/24, 10.0.101.0/24)
- Site `DC1`: Data Centre 1 (10.0.1.0/24, 10.0.2.0/24)
- Site `DC2`: Secondary Site (10.1.1.0/24)
- Site `ShopsNorth`: North region shops (192.168.100.0/22)

```powershell
# Create AD sites and subnets (run on AD DC)
Import-Module ActiveDirectory

# Create sites
New-ADReplicationSite -Name "DC1" -Description "Primary Data Centre"
New-ADReplicationSite -Name "HQ" -Description "Head Office"
New-ADReplicationSite -Name "DC2" -Description "Secondary Site DR"
New-ADReplicationSite -Name "ShopsNorth" -Description "North Region Shops"

# Associate subnets with sites
New-ADReplicationSubnet -Name "10.0.1.0/24" -Site "DC1"
New-ADReplicationSubnet -Name "10.0.2.0/24" -Site "DC1"
New-ADReplicationSubnet -Name "10.0.100.0/24" -Site "HQ"
New-ADReplicationSubnet -Name "10.1.1.0/24" -Site "DC2"
New-ADReplicationSubnet -Name "192.168.100.0/22" -Site "ShopsNorth"

# Create site links (inter-site replication connections)
New-ADReplicationSiteLink -Name "HQ-DC1" `
    -SitesIncluded @("HQ", "DC1") `
    -Cost 100 -ReplicationFrequencyInMinutes 15

New-ADReplicationSiteLink -Name "DC1-DC2" `
    -SitesIncluded @("DC1", "DC2") `
    -Cost 100 -ReplicationFrequencyInMinutes 15

New-ADReplicationSiteLink -Name "DC1-ShopsNorth" `
    -SitesIncluded @("DC1", "ShopsNorth") `
    -Cost 200 -ReplicationFrequencyInMinutes 60
```

### DC placement and RODCs

**DC placement rules:**
- Each site with > 20 users or latency-sensitive services should have a local DC
- The DC at DC1 is the primary (holds all FSMO roles initially)
- HQ gets a secondary DC (writable replica)
- DC2 gets a secondary DC for DR
- Shops get a **Read-Only Domain Controller (RODC)**

**RODC:** A DC that holds a read-only copy of the AD database. Clients can authenticate locally without WAN traffic. No changes are written to the RODC — they are forwarded to a writable DC. The RODC's password replication policy (PRP) controls which account passwords are pre-cached on the RODC (only those that need local authentication — shop staff; never DA or admin accounts).

```powershell
# Install RODC at a shop (run on the new server in the shop)
Install-ADDSDomainController `
    -DomainName "brewbase.local" `
    -SiteName "ShopsNorth" `
    -ReadOnlyReplica $true `
    -DelegatedAdministratorAccountName "brewbase\shop-dc-admin" `
    -AllowPasswordReplicationAccountName @("brewbase\shop-staff") `
    -DenyPasswordReplicationAccountName @("Domain Admins", "Enterprise Admins", "Schema Admins") `
    -InstallDns $true `
    -Force
```

### FSMO roles

FSMO (Flexible Single Master Operations) roles are specialised DC functions that must be performed by a single DC:

| Role | Scope | Function |
|---|---|---|
| **Schema Master** | Forest | Controls schema changes |
| **Domain Naming Master** | Forest | Controls domain additions/removals |
| **PDC Emulator** | Domain | Time source, password changes, GPO editing, account lockout |
| **RID Master** | Domain | Allocates RID pools (part of SIDs) to DCs |
| **Infrastructure Master** | Domain | Updates object references across domains |

For Brewbase: all FSMO roles on `brew-dc01` (DC1). The PDC Emulator is the most critical — if it's unavailable, password changes may not propagate quickly.

### Global Catalog

The Global Catalog (GC) is a partial attribute set of all objects in the forest. Required for:
- Universal group membership (Kerberos tickets include universal groups; without a GC, authentication fails)
- Exchange/email infrastructure
- Multi-domain trusts

Every site should have a GC server. All DCs are GC servers by default in modern AD.

### Tiered administration model

The tiered model separates administrative accounts by risk:

| Tier | Scope | Use |
|---|---|---|
| **Tier 0** | AD, PKI, ADFS, MFA, Hyper-V clusters | Domain Admin, Schema Admin, Enterprise Admin |
| **Tier 1** | Servers (application, file, database) | Server Admin |
| **Tier 2** | Workstations and devices | Workstation Admin |

**Rules:**
- Tier 0 accounts never log onto Tier 1 or Tier 2 systems
- Tier 1 accounts never log onto Tier 2 systems
- Each tier has dedicated privileged access workstations (PAWs) — hardened machines used only for administrative tasks of that tier
- Interactive logon is restricted by GPO (Deny logon locally, Deny logon via RDP) to enforce tier boundaries

```powershell
# Create tiered admin accounts
New-ADUser -Name "t0-jsmith" -SamAccountName "t0-jsmith" `
    -UserPrincipalName "t0-jsmith@brewbase.local" `
    -Path "OU=T0-Accounts,OU=AdminTier,DC=brewbase,DC=local" `
    -AccountPassword (ConvertTo-SecureString "Brewbase@T0!123" -AsPlainText -Force) `
    -Enabled $true

# GPO: deny T0 accounts from logging onto T1 servers
# Configure under: Computer Configuration > Windows Settings > Security Settings
#   > Local Policies > User Rights Assignment >
#   "Deny logon through Remote Desktop Services" and "Deny logon locally"
#   Add: Domain Admins, Enterprise Admins (for T1 servers GPO)
```

### Replication diagnostics

AD replication is the most important troubleshooting area for multi-site designs.

```powershell
# Summary of replication health across all DCs
repadmin /replsummary

# Example output:
# Source DSA          largest delta    fails    total   %%
# BREW-DC01                 0h:00m:12s    0        5     0
# BREW-DC02                 0h:00m:45s    0        5     0
# BREW-RODC01               1h:14m:00s    0        3     0  <-- North site, expected longer

# Show replication links for a specific DC
repadmin /showrepl brew-dc01

# Force immediate replication
repadmin /syncall /AdeP  # A=all, d=cross-site, e=enterprise, P=push

# Detailed check of all DC services and replication health
dcdiag /test:replications /v
dcdiag /test:dns /v
dcdiag /test:netlogons /v

# Check event logs for replication errors
Get-EventLog -LogName "Directory Service" -Source "NTDS Replication" `
    -EntryType Error,Warning -Newest 20
```

### Common replication failure causes

| Failure cause | Symptom | Diagnosis | Fix |
|---|---|---|---|
| **DNS misconfiguration** | DC cannot resolve other DCs; repadmin shows "Target not found" | `nslookup brew-dc01` on each DC; check `_msdcs` SRV records | Fix DNS registration: `netdom resetpwd /server:brew-dc01 /ud:BREWBASE\Administrator` |
| **Time skew > 5 minutes** | Kerberos authentication fails; repadmin shows error 0x6 (KRB_AP_ERR_SKEW) | `w32tm /query /status` on all DCs; compare clock times | Fix time sync: PDC Emulator syncs to external NTP; all other DCs sync to PDC |
| **Blocked RPC port** | Replication fails with "RPC server unavailable" (error 1722) | `portqry -n brew-dc02 -e 135` (RPC endpoint mapper); test port 49152–65535 range | Allow TCP 135 and 49152–65535 through intervening firewall |
| **Lingering objects** | Error 8606: "The replication operation failed because a database error occurred" | `repadmin /removelingeringobjects` in check mode | Remove lingering objects: `repadmin /removelingeringobjects /Advisory_mode` then without flag |
| **USN rollback** | Error 2103; DC was restored from a snapshot without VM-GenerationID support | Check event ID 2095 in Directory Service log | Seize FSMO roles and demote/repromote the rolled-back DC |

## 5. Architecture and working principles

```mermaid
graph TD
    DC1["brew-dc01\n(DC1 site)\nFSMO roles, GC, DNS"]
    DC2["brew-dc02\n(HQ site)\nWritable, GC, DNS"]
    DC3["brew-dc03-dr\n(DC2 site)\nWritable, GC, DNS"]
    RODC["brew-rodc-north\n(ShopsNorth)\nRODC, GC, DNS"]

    LINK1["Site link: HQ-DC1\n15 min, cost 100"]
    LINK2["Site link: DC1-DC2\n15 min, cost 100"]
    LINK3["Site link: DC1-ShopsNorth\n60 min, cost 200"]

    DC1 <-->|LINK1| DC2
    DC1 <-->|LINK2| DC3
    DC1 <-->|LINK3| RODC

    style DC1 fill:#1565c0,color:#fff
    style RODC fill:#34a853,color:#fff
```

## 6. Real-world engineering examples

**The shop authentication failure at peak hour:** A UK retailer's north region shops started showing "No logon servers available" at 11am on a Monday. The RODC in the region had stopped replicating from DC1 three days earlier due to a firewall change that blocked TCP port 135 (RPC endpoint mapper). The RODC's cached credentials were 3 days stale — recent password changes (weekend joiners) could not log in. Fix: open TCP 135 and high RPC ports in the firewall; force replication with `repadmin /syncall`. Prevention: monitor `repadmin /replsummary` and alert if replication lag exceeds 2× the site link frequency.

**The Domain Admin account used on a file server:** An IT manager used their Domain Admin account to log onto a file server to copy files. The file server was compromised by malware 2 weeks later. The malware harvested credentials from LSASS — including the Domain Admin credential hash. The attackers used pass-the-hash to authenticate to every DC in the domain. Total rebuild time: 3 weeks. Post-incident: tiered administration model enforced; Domain Admin accounts cannot interactively log onto any Tier 1 server.

**The time skew that brought down authentication:** A DC's VMware Tools time synchronisation was disabled during a maintenance window and not re-enabled. The DC's clock drifted 7 minutes over 48 hours. All Kerberos authentications from clients served by that DC failed with "Clock skew too great." Fix: `w32tm /resync /force` on the affected DC; re-enable time synchronisation. Prevention: monitor `w32tm /query /status` on all DCs; alert if offset exceeds 60 seconds.

## 7. Technical demonstration

```powershell
# Full replication diagnosis

# 1. Check summary
repadmin /replsummary
# If any DC shows failures > 0:

# 2. Identify the failing link
repadmin /showrepl * /errorsonly
# Example: Last attempt @ 2026-11-24 09:12:11 was successful.
# or:
# Last attempt @ 2026-11-24 09:12:11 FAILED, result 1722 (RPC server unavailable)
# 2 consecutive failure(s).

# 3. Check DNS on the failing DC (run on brew-rodc-north)
nslookup brew-dc01 10.0.1.10  # Can the RODC resolve the primary DC?
# If this fails: DNS issue

# 4. Check time
Invoke-Command -ComputerName brew-rodc-north {
    w32tm /query /status | Select-String "Source|Offset|Drift"
}

# 5. Check firewall connectivity from RODC to DC1
Test-NetConnection -ComputerName brew-dc01 -Port 135
Test-NetConnection -ComputerName brew-dc01 -Port 389  # LDAP
Test-NetConnection -ComputerName brew-dc01 -Port 636  # LDAPS

# 6. Force replication after fix
repadmin /syncall brew-rodc-north /AdeP
repadmin /replsummary  # Verify: failures = 0

# 7. Document in the change record
Write-Host "AD replication restored. Root cause: firewall blocking TCP 135."
```

## 8. Hands-on lab

**Lab C24-LAB10: Shops in the North region see stale passwords** (broken-environment lab)

Extend the C03 domain to two sites (head office and North region) with a site link and a RODC for shops, and verify replication. A fault script then:
1. Misconfigures DNS on the RODC (removes the `_msdcs` SRV record)
2. Introduces a time skew of 10 minutes on the RODC
3. Blocks TCP port 135 on the firewall between sites

**Success criteria:**
- All three faults diagnosed with evidence from `dcdiag`, `repadmin` and `Test-NetConnection`
- Replication working: `repadmin /replsummary` shows 0 failures
- Time synchronised: `w32tm /query /status` shows offset < 60 seconds on all DCs
- RODC password replication policy correct: shop-staff pre-cached; Domain Admins denied

## 9. Common mistakes and troubleshooting

| Mistake | Consequence | Fix |
|---|---|---|
| No subnet associated with a shop IP range | Shop clients authenticate to DC1 (WAN) instead of local RODC | Add the shop's subnet to the ShopsNorth site in AD Sites and Services |
| RODC caching Domain Admin passwords | DA credentials cached on a potentially less-secure device | Add Domain Admins to the PRP deny list; audit cached passwords with `repadmin /prp view brew-rodc-north auth` |
| All FSMO roles on a VM without quorum protection | PDC Emulator failure cascades to password change issues | Ensure the PDC Emulator VM has HA (Hyper-V or Proxmox); consider placing different FSMO roles on different DCs |
| `repadmin /removelingeringobjects` without advisory mode | Incorrect objects removed from production AD | Always run with `/Advisory_mode` first; review output before removing |

## 10. Best practices

1. **One writable DC per site** — eliminates WAN dependency for local authentication; a site without a local DC is a single point of failure.
2. **RODC for shops** — reduces risk (no writable copy of AD at a shop site); pre-cache only necessary accounts.
3. **Tiered administration enforced by GPO** — Tier 0 accounts must never touch Tier 1 systems; enforce with "Deny logon" rights.
4. **Monitor replication lag, not just health** — `repadmin /replsummary` running hourly; alert if any replication link exceeds 2× the site link frequency.
5. **PDC Emulator on a highly available VM** — it is the time source and password change authority; its unavailability cascades immediately.

## 11. Knowledge check

1. AD sites and site links are used to:
   a) Separate different departments within a domain
   b) Model the physical network topology so the AD replication engine (KCC — Knowledge Consistency Checker) can build an efficient replication graph; a site link's cost and schedule tell AD which paths are preferred for inter-site replication and how often; without sites, AD would replicate to all DCs over all links at the same interval, potentially overwhelming slow WAN links
   c) Restrict user logon to specific network locations
   d) Replace the need for RODC at remote sites

2. A RODC (Read-Only Domain Controller) at a shop provides security because:
   a) The RODC encrypts all authentication traffic
   b) The RODC holds a read-only copy of AD; a physical compromise of the RODC (theft) does not expose writable AD credentials; only the accounts in the allowed PRP (password replication policy) have their passwords cached on the RODC; privileged accounts (Domain Admins) are explicitly denied caching; a compromised RODC exposes only the cached accounts, not the entire domain
   c) The RODC does not support LDAP queries from clients
   d) The RODC stores less data than a full DC

3. Kerberos authentication fails with "Clock skew too great" because:
   a) The DC's clock is running faster than normal
   b) Kerberos tickets contain a timestamp; a 5-minute skew tolerance is enforced; if the client and DC clocks differ by more than 5 minutes, the ticket is rejected to prevent replay attacks; AD uses the PDC Emulator as the domain-wide time source; all DCs sync to the PDC Emulator; clients sync to any DC; a time skew on a DC cascades to all clients it serves
   c) The domain password policy requires hourly password changes
   d) The site link schedule prevents time synchronisation

4. `repadmin /replsummary` showing "largest delta" of 1h:14m for a RODC on a 60-minute site link indicates:
   a) A critical replication failure requiring immediate investigation
   b) Normal operation: a 60-minute site link replicates roughly once per hour; at any given moment, the most recent replication could be just under 60 minutes ago; a delta of 74 minutes (slightly over one cycle) is marginally outside the expected range and worth monitoring for a second check; a delta of 2× the schedule (120 minutes) or any failure count > 0 would indicate a problem
   c) The RODC has been offline for 74 minutes
   d) The RODC's password replication policy is blocking replication

**Answers:** 1-b, 2-b, 3-b, 4-b

## 12. Practical assignment

1. Write a PowerShell monitoring script that runs on `brew-dc01` and checks: (a) `repadmin /replsummary` for any failure count > 0 or any delta > 2× the site link frequency; (b) `w32tm /query /status` on all DCs (using `Invoke-Command`) for clock offset > 60 seconds; (c) `dcdiag /test:replications` for any failures. Output a JSON health report suitable for Prometheus to ingest via a custom exporter.
2. Design the OU (Organisational Unit) structure for Brewbase. Requirements: (a) GPOs for shop POS devices, office workstations, servers, and RODCs must be scoped independently; (b) Admin accounts at each tier must be manageable without affecting regular user accounts; (c) Service accounts must be in a separate OU. Draw the OU tree and justify each branch.
3. Research AD Tiered Administration vs Microsoft's newer "Enterprise Access Model" (which replaced traditional tiering). How does the Enterprise Access Model differ from the three-tier model? What drove the change? Is the three-tier model still supported? Write a 400-word comparison.

## 13. Lesson summary

Multi-site AD requires explicit site, subnet and site link configuration so the KCC builds correct replication paths and clients authenticate to local DCs. Each site needs a writable DC or RODC; shops use RODCs with a password replication policy that caches only shop staff credentials. FSMO roles stay on the primary DC; the PDC Emulator must be highly available as the domain time source. Tiered administration (Tier 0 = AD, Tier 1 = servers, Tier 2 = workstations) prevents credential theft cascades by enforcing account separation. The most common replication failures are DNS misconfiguration, Kerberos time skew (> 5 min), blocked RPC ports (TCP 135 + high range), and lingering objects from snapshot rollbacks. `repadmin /replsummary` and `dcdiag /test:replications` are the primary diagnostic tools.

## 14. Further learning

- [AD Sites and Services documentation](https://learn.microsoft.com/en-us/windows-server/identity/ad-ds/plan/understanding-active-directory-site-topology)
- [repadmin reference](https://learn.microsoft.com/en-us/previous-versions/windows/it-pro/windows-server-2012-R2-and-2012/cc731050(v=ws.11))
- [Tiered administration model](https://learn.microsoft.com/en-us/security/privileged-access-workstations/privileged-access-access-model)
- [RODC administration](https://learn.microsoft.com/en-us/windows-server/identity/ad-ds/deploy/rodc/read-only-domain-controller-updates-and-additional-settings)
