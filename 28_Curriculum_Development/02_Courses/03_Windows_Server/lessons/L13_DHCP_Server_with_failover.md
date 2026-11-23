---
id: C03-L13
title: "DHCP Server with failover"
course: C03
module: C03-M4
lesson_number: 13
status: draft
validated_on: null
level: intermediate
type: hands-on
estimated_minutes: 120
---

# DHCP Server with failover

## 1. Lesson introduction

A single DHCP server is a single point of failure — if it goes down, new clients cannot get IP addresses and existing leases eventually expire. This lesson teaches you to install and configure the Windows DHCP Server role, create scopes with options, and set up DHCP failover in load-balance mode between two servers so that IP address assignment survives a server outage.

## 2. Prerequisites

| You need to be able to... | Taught in |
|---|---|
| Explain DHCP lease negotiation (DORA) | C04-L10 |
| Have a working domain corp.brewbase.test | C03-L09 |

## 3. Learning objectives

After this lesson you will be able to:

- Install the DHCP Server role and authorize it in AD
- Create a scope with the correct range, subnet mask, and exclusions and configure DNS, gateway, and domain options
- Configure DHCP failover in load-balance mode between DC01 and DC02
- Diagnose common DHCP problems with the DHCP Server event log and Wireshark DORA traces

## 4. Conceptual explanation

### DHCP lease lifecycle

DORA: Discover → Offer → Request → Acknowledge. The client broadcasts a Discover; a DHCP server responds with an Offer; the client broadcasts a Request (selecting the offer); the server responds with an Acknowledge containing the lease. At 50% of the lease time the client unicasts to the server to renew; at 87.5% it broadcasts to any server.

### DHCP failover

Windows DHCP failover synchronizes scope information and lease data between two DHCP servers. Two modes:
- **Load balance:** Both servers respond to DHCP requests, sharing the address pool by percentage (default 50/50). Best for resilience and distribution.
- **Hot standby:** One server is active; the other takes over only when the active server is offline. Use when you need a dedicated standby.

The servers must be able to reach each other on TCP port 647 (the DHCP failover port).

### Authorization

Windows DHCP servers must be authorized in AD before they can serve leases. Unauthorized servers are blocked. Use `Add-DhcpServerInDC` or the DHCP Manager console.

### Key terms

| Term | Definition |
|---|---|
| Scope | A pool of IP addresses the DHCP server can assign |
| Lease | A temporary IP address assignment |
| Exclusion | An address range within a scope that the DHCP server will not assign |
| Reservation | A fixed IP assignment bound to a MAC address |
| Option 3 | Default gateway |
| Option 6 | DNS server |
| Option 15 | DNS domain name |
| Failover | Synchronization between two DHCP servers for high availability |

## 5. Architecture and working principles

```mermaid
%% C03-D19
flowchart TD
    CL["Client\n(DHCP Discover broadcast)"]
    DC1["DC01\nDHCP Server\n(50% of scope)"]
    DC2["DC02\nDHCP Server\n(50% of scope)"]
    SYNC["Failover sync\nTCP 647"]
    CL -->|"Discover"| DC1
    CL -->|"Discover"| DC2
    DC1 -->|"Offer (wins coin flip)"| CL
    DC1 <-->|"Lease sync"| SYNC
    DC2 <-->|"Lease sync"| SYNC
    DC1 -->|"Acknowledge"| CL
```

## 6. Real-world engineering examples

**Failover in production:** Brewbase's head office had a single DHCP server on the domain controller. When that server needed maintenance, the entire shop floor lost connectivity within two hours as DHCP leases expired. After implementing failover with load-balance mode between DC01 and DC02, one server can be rebooted without any clients losing their IP addresses — existing leases are served by the surviving server, and renewals continue normally.

**Rogue DHCP prevention:** A network engineer accidentally connected an unconfigured router that brought up a DHCP server handing out 192.168.0.x addresses. Clients that picked up the rogue lease could not reach internal resources. AD authorization prevents Windows servers from handing out leases if they are not authorized, but cannot block third-party DHCP servers. DHCP snooping on the switch (C04-L14) is the full fix.

## 7. Technical demonstration

### Install and authorize DHCP

```powershell
# On DC01
Install-WindowsFeature -Name DHCP -IncludeManagementTools

# Authorize the server in AD
Add-DhcpServerInDC -DnsName "dc01.corp.brewbase.test" -IPAddress 192.168.10.10

# Complete the post-install configuration
Set-ItemProperty -Path "HKLM:\SOFTWARE\Microsoft\ServerManager\Roles\12" -Name "ConfigurationState" -Value 2
```

### Create a scope

```powershell
# Add a scope for the 192.168.10.0/24 network
Add-DhcpServerv4Scope -Name "CorpLAN" -StartRange 192.168.10.100 -EndRange 192.168.10.200 `
    -SubnetMask 255.255.255.0 -State Active -LeaseDuration (New-TimeSpan -Days 8)

# Exclude static address ranges (DCs, servers)
Add-DhcpServerv4ExclusionRange -ScopeId 192.168.10.0 -StartRange 192.168.10.1 -EndRange 192.168.10.20

# Set scope options
Set-DhcpServerv4OptionValue -ScopeId 192.168.10.0 -DnsServer 192.168.10.10, 192.168.10.11 `
    -DnsDomain "corp.brewbase.test" -Router 192.168.10.1
```

### Configure DHCP failover

```powershell
# On DC01 — create failover relationship with DC02
Add-DhcpServerv4Failover -Name "CorpLAN-Failover" -PartnerServer "dc02.corp.brewbase.test" `
    -ScopeId 192.168.10.0 -LoadBalancePercent 50 -MaxClientLeadTime (New-TimeSpan -Hours 1) `
    -AutoStateTransition $true -StateSwitchInterval (New-TimeSpan -Minutes 10)
```

### Verify leases and failover

```powershell
# View active leases
Get-DhcpServerv4Lease -ScopeId 192.168.10.0

# View failover relationship
Get-DhcpServerv4Failover

# Check DHCP server statistics
Get-DhcpServerv4ScopeStatistics -ScopeId 192.168.10.0
```

## 8. Hands-on lab

**Lab C03-LAB13:** DHCP scope is handing out wrong addresses.

See `labs/LAB13_DHCP_scope_handing_out_wrong_addresses/README.md`.

**Goal:** Install and configure DHCP with failover on DC01 and DC02. A fault script misconfigures the scope options (wrong gateway, wrong DNS server, overlapping exclusion that blocks leases). Diagnose with event logs and Resolve-DnsName; fix each fault.

## 9. Common mistakes and troubleshooting

| Mistake | Symptom | Fix |
|---|---|---|
| Server not authorized in AD | Server starts but does not give leases | `Add-DhcpServerInDC` and restart DHCP service |
| Overlapping exclusion covers entire scope | No leases assigned | Remove conflicting exclusion range |
| Wrong DNS option (8.8.8.8) | Clients cannot resolve internal names | Set Option 6 to DC IPs |
| Failover TCP 647 blocked by firewall | Failover shows "Normal" but partner is "Partner Down" | Allow TCP 647 inbound on both servers |
| Scope inactive | Clients get APIPA addresses | Set scope state to Active |

## 10. Best practices

- Always use failover in load-balance mode for production scopes; hot standby is only for dedicated standby scenarios
- Set lease duration based on network turnover — 8 days for a stable office, 2 hours for a conference WiFi network
- Exclude all statically assigned addresses from the DHCP range to prevent conflicts
- Monitor scope utilization with `Get-DhcpServerv4ScopeStatistics`; alert when utilization exceeds 80%

## 11. Knowledge check

1. What is the DORA sequence in DHCP lease negotiation?
2. What must you do before a Windows DHCP server can assign leases in an AD environment?
3. What is the difference between DHCP failover load-balance mode and hot standby mode?
4. What cmdlet adds a DHCP scope to a Windows DHCP server?
5. What scope option number specifies the default gateway?
6. What TCP port does DHCP failover synchronization use between servers?
7. What command shows active DHCP leases for a scope?
8. How do you exclude a range of addresses from a DHCP scope?

## 12. Practical assignment

1. Install the DHCP Server role on DC01 and authorize it in AD.
2. Create a scope `192.168.10.100-200` with an 8-day lease, excluding `192.168.10.1-20`.
3. Set scope options: DNS servers (DC01, DC02), domain `corp.brewbase.test`, gateway `192.168.10.1`.
4. Configure DHCP failover with DC02 in load-balance mode (50/50).

## 13. Lesson summary

The Windows DHCP Server role assigns IP addresses, subnet masks, default gateways, and DNS server addresses to network clients. AD authorization prevents unauthorized DHCP servers from operating on the domain. DHCP failover in load-balance mode synchronizes scope and lease data between two servers, so the network continues to assign addresses when one server is unavailable. The most common DHCP problems are wrong scope options (wrong DNS server or gateway), addresses exhausted, and failover connectivity issues on TCP port 647.

## 14. Further learning

- Microsoft: DHCP documentation — learn.microsoft.com/windows-server/networking/technologies/dhcp
- Microsoft: DhcpServer PowerShell module — learn.microsoft.com/powershell/module/dhcpserver
- Course C04: Networking — DHCP protocol (DORA), RFC 2131
