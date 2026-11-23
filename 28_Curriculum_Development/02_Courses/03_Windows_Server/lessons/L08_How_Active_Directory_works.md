---
id: C03-L08
title: "How Active Directory works"
course: C03
module: C03-M3
lesson_number: 8
status: draft
validated_on: null
level: beginner
type: concept
estimated_minutes: 120
---

# How Active Directory works

## 1. Lesson introduction

Before you deploy a domain controller, you need a mental model of what Active Directory is. AD is not just a user database — it is a directory service that underpins identity, authentication, authorisation, and Group Policy for an entire Windows network. This lesson explains the logical and physical structure of AD, how Kerberos authentication works, what FSMO roles are, and how to plan the domain name and OU structure for the Brewbase estate. You will build the domain in the next lesson.

## 2. Prerequisites

| You need to be able to... | Taught in |
|---|---|
| Use PowerShell for server administration | C03-L04 |
| Explain what DNS is and how name resolution works | C01-L17 |

## 3. Learning objectives

After this lesson you will be able to:

- Explain forests, domains, OUs, objects, the schema, and the global catalog
- Describe how Kerberos authentication works in a domain and why NTLM is being phased out
- Explain the five FSMO roles, multi-master replication, and why AD depends on DNS and accurate time
- Plan a domain name and OU structure for a small organisation

## 4. Conceptual explanation

### Logical structure

AD organises identity into a hierarchy:

- **Forest:** the security boundary. All domains in a forest share a schema and trust each other.
- **Domain:** an administrative boundary. Policies, accounts, and Group Policy apply within a domain.
- **Organizational Unit (OU):** a container within a domain used to organise objects and delegate administration.
- **Object:** a user, computer, group, service account, or other managed entity. Each object has attributes.
- **Schema:** the blueprint defining what object types and attributes exist. Changes replicate to all DCs.

### Physical structure

- **Domain controller (DC):** a server running AD DS that holds a writable copy of the directory database (NTDS.dit).
- **Site:** a group of well-connected computers. Sites guide replication topology.
- **Global catalog (GC):** a DC that holds a partial read-only copy of every object in every domain in the forest. Used for logon and cross-domain queries.

### FSMO roles

| Role | Scope | Function |
|---|---|---|
| Schema Master | Forest | Only DC that can modify the schema |
| Domain Naming Master | Forest | Authorises adding/removing domains |
| PDC Emulator | Domain | Time authority, password changes, lockouts, legacy clients |
| RID Master | Domain | Allocates pools of Relative Identifiers to other DCs |
| Infrastructure Master | Domain | Maintains cross-domain object references |

In a single-domain forest, FSMO roles may all reside on one DC (DC01 is common).

### Kerberos authentication

Kerberos is the default authentication protocol in a Windows domain. NTLM (all versions) is deprecated as of 2024 and being phased out.

Steps:
1. User logs on. The client contacts the Key Distribution Center (KDC) on the DC and requests a Ticket-Granting Ticket (TGT) using the user's password hash.
2. The KDC validates the credentials and issues a TGT encrypted with the KDC's key.
3. When the user accesses a resource (e.g. the Managers file share), the client presents the TGT to the KDC and requests a service ticket for that resource.
4. The KDC issues a service ticket encrypted with the target service's key.
5. The client presents the service ticket to the resource server. No password ever crosses the network.

### DNS dependency

AD uses DNS SRV records to allow clients to find domain controllers. Clients query `_ldap._tcp.<domain>` SRV records. If DNS fails, clients cannot locate DCs, logons fail, and Group Policy cannot be applied. AD-integrated DNS zones are stored in AD itself and replicate with the directory.

### Key terms

| Term | Definition |
|---|---|
| NTDS.dit | The Active Directory database file stored on each DC |
| KDC | Key Distribution Center; the Kerberos component on a DC |
| TGT | Ticket-Granting Ticket; the proof of identity in Kerberos |
| SID | Security Identifier; the unique identifier for a security principal (user, group, computer) |
| UPN | User Principal Name; the logon name in format user@domain.com |
| Tombstone | A deleted AD object kept for the tombstone lifetime (default 180 days) before permanent removal |

## 5. Architecture and working principles

```mermaid
%% C03-D06
graph TD
    subgraph "Forest: corp.brewbase.test"
        subgraph "Domain: corp.brewbase.test"
            DC1[DC01\nPDC Emulator\nRID Master\nInfrastructure Master]
            DC2[DC02\nGlobal Catalog]
            subgraph "OUs"
                OU1[OU=Shops]
                OU2[OU=Head Office]
                OU3[OU=Servers]
            end
        end
        SM[Schema Master\nDomain Naming Master\n(also on DC01)]
    end
    DC1 <-->|AD Replication| DC2
```

```mermaid
%% C03-D07
sequenceDiagram
    participant U as Client
    participant KDC as KDC on DC
    participant SRV as File Server
    U->>KDC: AS-REQ (username + timestamp)
    KDC-->>U: AS-REP (TGT encrypted with KDC key)
    U->>KDC: TGS-REQ (TGT + service name)
    KDC-->>U: TGS-REP (Service Ticket for file server)
    U->>SRV: AP-REQ (Service Ticket)
    SRV-->>U: AP-REP (access granted)
```

## 6. Real-world engineering examples

**Brewbase domain plan:** The company uses `corp.brewbase.test` as the AD domain name. `.test` is a reserved TLD that prevents conflicts with public DNS. OUs are structured by location and function: Shops, Head Office, Servers, and Service Accounts. The Servers OU is linked to a GPO for server hardening; the Shops OU to a till lockdown GPO.

**FSMO placement:** With two DCs, all five FSMO roles are initially on DC01. If DC01 fails while DC02 is still running, DC02 can answer logon requests (global catalog) but password changes and new account creations will fail until DC01 recovers or the FSMO roles are seized.

## 7. Technical demonstration

### View FSMO role holders

```powershell
# After domain is built (next lesson):
Get-ADDomain | Select-Object PDCEmulator, RIDMaster, InfrastructureMaster
Get-ADForest | Select-Object SchemaMaster, DomainNamingMaster
```

### View domain controllers

```powershell
Get-ADDomainController -Filter * | Select-Object Name, Site, IsGlobalCatalog, OperationMasterRoles
```

### Check Kerberos tickets (from client)

```powershell
klist            # List current Kerberos tickets
klist purge      # Clear ticket cache (forces re-authentication)
```

### Plan the OU structure (pre-build)

```
corp.brewbase.test/
├── OU=Shops
│   └── OU=North
│   └── OU=South
├── OU=Head Office
│   ├── OU=Finance
│   └── OU=IT
├── OU=Servers
└── OU=Service Accounts
```

## 8. Hands-on lab

There is no hands-on lab for this lesson. The domain is built in L09 (LAB09). Use the time to draw the OU structure for Brewbase on paper and identify where each FSMO role should reside in a two-DC environment.

## 9. Common mistakes and troubleshooting

| Mistake | Symptom | Fix |
|---|---|---|
| Using .local for the domain name | mDNS conflicts; Bonjour/Apple devices break | Use a subdomain of a domain you own or .test for labs |
| Time skew > 5 minutes between DC and client | Kerberos fails; event 4 from Kerberos source | Sync time with w32tm; check PDC Emulator is the time source |
| DNS not pointing to AD-integrated DNS | Clients cannot find DCs; SRV records missing | Point clients' DNS to domain controllers only |
| FSMO role holder offline and no seize plan | Password changes and new accounts fail | Document FSMO placement; have a seize procedure ready |
| Tombstone lifetime misunderstood | Restored DC has lingering objects | Never restore a DC from backup older than the tombstone lifetime (default 180 days) |

## 10. Best practices

- Choose a subdomain of a registered domain for the AD domain name (e.g. corp.brewbase.com)
- Use .test only in isolated lab environments with no internet DNS exposure
- Ensure both DCs are global catalog servers in a small domain
- Synchronise time hierarchy: external time source → PDC Emulator → all other DCs → clients
- Plan OU structure for GPO application and delegation before creating objects

## 11. Knowledge check

1. What is the difference between a forest and a domain in Active Directory?
2. What is a global catalog and why do clients need it at logon?
3. Name the five FSMO roles and their scope (forest-wide or domain-wide).
4. What three events cause Kerberos to fail and fall back to NTLM?
5. Why should you never use .local as an AD domain name?
6. What SRV record do clients query to find a domain controller?
7. Where is the Active Directory database stored on a domain controller?
8. What is the tombstone lifetime and why does it matter for DC restore?

## 12. Practical assignment

1. Draw the logical structure (forest, domain, OUs) for the Brewbase estate on paper or in a diagram tool.
2. Research the Microsoft announcement on NTLM deprecation. Write two sentences explaining what it means for existing Windows environments.
3. Identify which FSMO role is most critical for day-to-day operations in a single-domain environment and explain why.
4. Plan the DNS name for the Brewbase lab. Explain why corp.brewbase.test is better than corp.brewbase.local.

## 13. Lesson summary

Active Directory uses a forest/domain/OU hierarchy to organise objects. Domain controllers hold the NTDS.dit database; global catalog DCs answer cross-domain queries. The five FSMO roles prevent write conflicts in the multi-master replication model. Kerberos authentication uses tickets — no passwords cross the network. NTLM is deprecated. AD depends on DNS for SRV record lookups and on time synchronisation for Kerberos to work. The domain name should be a subdomain of a registered domain; use .test for labs.

## 14. Further learning

- Microsoft: Active Directory Domain Services overview — learn.microsoft.com/windows-server/identity/ad-ds
- Microsoft: Kerberos authentication overview — learn.microsoft.com/windows-server/security/kerberos
- Microsoft: NTLM deprecation — search "NTLM deprecation Microsoft 2024"
- Course C18: Azure Active Directory / Microsoft Entra ID (hybrid identity and cloud)
