---
id: C03-L12
title: "DNS Server on Windows"
course: C03
module: C03-M4
lesson_number: 12
status: draft
validated_on: null
level: intermediate
type: hands-on
estimated_minutes: 150
---

# DNS Server on Windows

## 1. Lesson introduction

The Windows DNS server role hosts the AD-integrated zone that domain controllers depend on. This lesson teaches you to manage DNS zones and resource records with the DnsServer PowerShell module, configure forwarders and conditional forwarders, enable aging and scavenging to clean up stale records, and diagnose the name-resolution failures that cause the most AD support calls.

## 2. Prerequisites

| You need to be able to... | Taught in |
|---|---|
| Explain DNS recursive and authoritative resolution | C01-L17 / C04-L12 |
| Have a working domain corp.brewbase.test | C03-L09 |

## 3. Learning objectives

After this lesson you will be able to:

- Create and manage AD-integrated forward and reverse zones and resource records with the DnsServer module
- Configure forwarders and conditional forwarders and explain how they differ from root hints
- Configure aging and scavenging to remove stale dynamic records safely
- Diagnose client name-resolution failures with Resolve-DnsName, the client cache, and DNS server logs

## 4. Conceptual explanation

### AD-integrated zones

The AD-integrated zone stores DNS data as AD objects rather than in zone files. This provides: automatic replication to all DCs via AD replication (no separate DNS zone transfer needed), secure dynamic updates (only domain-joined computers can register records), and high availability (all DCs with the DNS role can accept updates).

### Forwarders vs root hints

Forwarders send unresolved queries to a specified DNS server (e.g. your ISP or 8.8.8.8). Conditional forwarders send queries for a specific domain to a specific DNS server (e.g. send all queries for partner.com to 10.1.2.3). Root hints are built-in records pointing to the internet root DNS servers; they are the fallback when no forwarder is configured.

### Aging and scavenging

Dynamic records (registered automatically by DHCP clients) can become stale when computers leave without deregistering. Aging marks records as stale after a "no-refresh interval" plus a "refresh interval". Scavenging removes stale records. Enable both; default intervals are 7 days each (14 days total before deletion).

### Key terms

| Term | Definition |
|---|---|
| AD-integrated zone | DNS zone stored in AD; replicated with the directory |
| Dynamic update | Automatic DNS registration by DHCP clients or domain members |
| Aging/scavenging | Mechanism to remove stale DNS records automatically |
| Forwarder | An upstream DNS server for queries the local server cannot resolve |
| Conditional forwarder | A per-domain forwarding rule |
| SRV record | Service locator record; used by AD clients to find domain controllers |

## 5. Architecture and working principles

```mermaid
%% C03-D11
flowchart LR
    CL["Client\n(CLIENT01)"]
    DC1["DC01\nDNS Server\n(AD-integrated zone)"]
    FWD["Forwarder\n(8.8.8.8)"]
    INET["Internet DNS"]
    CL -->|"Query: www.example.com"| DC1
    DC1 -->|"Not in zone — forward"| FWD
    FWD -->|"Recursive query"| INET
    INET -->|"Answer"| FWD
    FWD -->|"Answer"| DC1
    DC1 -->|"Answer"| CL
    CL2["Client"]
    DC1 -->|"Query: dc01.corp.brewbase.test\n(authoritative answer)"| CL2
```

## 6. Real-world engineering examples

**Stale records:** After decommissioning an old file server (FS01), its A record remained in DNS. For six months, clients trying to reach the new FS01 (same name, new IP) intermittently got the old IP from cached records. Enabling scavenging removed the stale entry within 14 days of enabling it. Future decommissions now include a manual DNS record removal step.

**Conditional forwarder:** Brewbase acquired a retail partner whose inventory system is at `inv.retailpartner.com`. A conditional forwarder sends all queries for `retailpartner.com` to the partner's DNS server (10.5.0.1). Users can resolve partner.com names without the partner's DNS being on the internet.

## 7. Technical demonstration

### Manage DNS zones and records

```powershell
# View existing zones
Get-DnsServerZone

# Create a forward zone (AD-integrated)
Add-DnsServerPrimaryZone -Name "app.brewbase.test" -ReplicationScope Domain -DynamicUpdate Secure

# Add an A record
Add-DnsServerResourceRecordA -ZoneName "corp.brewbase.test" -Name "app01" -IPv4Address "192.168.10.20"

# Add a CNAME
Add-DnsServerResourceRecordCName -ZoneName "corp.brewbase.test" -Name "inventory" -HostNameAlias "app01.corp.brewbase.test."

# View all records in a zone
Get-DnsServerResourceRecord -ZoneName "corp.brewbase.test" | Select-Object HostName, RecordType, RecordData
```

### Configure forwarders

```powershell
# Set a forwarder (replaces root hints for unresolved queries)
Set-DnsServerForwarder -IPAddress 8.8.8.8, 8.8.4.4

# Add a conditional forwarder for a partner domain
Add-DnsServerConditionalForwarderZone -Name "retailpartner.com" -MasterServers 10.5.0.1 -ReplicationScope Domain
```

### Enable aging and scavenging

```powershell
# Enable aging on the zone (7-day no-refresh + 7-day refresh = 14 days before scavenging)
Set-DnsServerZoneAging -Name "corp.brewbase.test" -Aging $true -NoRefreshInterval 7.00:00:00 -RefreshInterval 7.00:00:00

# Enable scavenging on the DNS server
Set-DnsServer -ComputerName DC01 -ScavengingInterval 7.00:00:00
```

### Client-side diagnostics

```powershell
Resolve-DnsName -Name "app01.corp.brewbase.test" -Server 192.168.10.10
Get-DnsClientCache
Clear-DnsClientCache
ipconfig /displaydns
```

## 8. Hands-on lab

**Lab C03-LAB12:** CLIENT01 cannot find the domain.

See `labs/LAB12_CLIENT01_cannot_find_the_domain/README.md`.

**Goal:** Build zones and records, then a fault script points the client to a public resolver, deletes a DC's SRV records, and breaks a forwarder. Diagnose and fix each; validation resolves all required names and SRV records from the client.

## 9. Common mistakes and troubleshooting

| Mistake | Symptom | Fix |
|---|---|---|
| Client DNS points to public server | Cannot find domain; Kerberos fails | Set client DNS to DC IPs only |
| Missing DC SRV records | Clients cannot authenticate | Restart Netlogon on the DC; `netlogon /dbflag:0x2080ffff` to log SRV registrations |
| Scavenging enabled but aging not set on zone | Old records never deleted | Enable aging on the zone as well as server-level scavenging |
| Wrong replication scope | Zone not visible on DC02 | Use Domain scope for zones that all domain members need |

## 10. Best practices

- Never point domain clients to public DNS resolvers (8.8.8.8, 1.1.1.1); always use DC IPs
- Enable scavenging and aging on all dynamic zones, not on manually managed zones
- Create reverse lookup zones for all subnets to enable PTR record resolution
- Monitor DNS error events in the DNS Server log (Event Viewer → Applications and Services Logs → DNS Server)

## 11. Knowledge check

1. What is the advantage of an AD-integrated DNS zone over a standard primary zone?
2. What is the difference between a forwarder and a conditional forwarder?
3. What DNS record type is used by AD clients to locate domain controllers?
4. What cmdlet adds an A record to a DNS zone?
5. What command clears the DNS client cache on a Windows machine?
6. How do you enable aging and scavenging to remove stale DNS records?
7. What is the default no-refresh interval for DNS record aging?
8. How do you verify which DNS server a Windows client is using?

## 12. Practical assignment

1. Create a forward lookup zone `app.brewbase.test` on DC01 as AD-integrated with secure dynamic updates.
2. Add an A record for `inventory.app.brewbase.test` pointing to APP01's IP (192.168.10.20).
3. Enable aging on `corp.brewbase.test` with 7-day no-refresh and 7-day refresh intervals.
4. From CLIENT01, run `Resolve-DnsName inventory.app.brewbase.test` and confirm the A record resolves.

## 13. Lesson summary

The Windows DNS Server role hosts AD-integrated zones that replicate through AD replication rather than zone transfers. Forwarders and conditional forwarders handle external name resolution. Aging and scavenging keep dynamic zones clean. When a client cannot find domain controllers, the diagnostic chain is: check the client's DNS server setting → check for the required SRV records → check the DNS server's logs → restart Netlogon on the DC if SRV records are missing.

## 14. Further learning

- Microsoft: DNS Server documentation — learn.microsoft.com/windows-server/networking/dns
- Microsoft: DnsServer PowerShell module — learn.microsoft.com/powershell/module/dnsserver
- Course C04: Networking fundamentals — DNS protocol depth (recursive and authoritative resolution)
