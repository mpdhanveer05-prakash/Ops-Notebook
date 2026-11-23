# LAB12 — CLIENT01 cannot find the domain

## Goal

Build DNS zones and resource records for Brewbase, then a fault script introduces three DNS misconfigurations. Diagnose and fix each; validation confirms all required names and SRV records resolve correctly from CLIENT01.

## Prerequisites

- corp.brewbase.test domain built (LAB09)
- DC01 and DC02 running
- CLIENT01 joined to the domain

## Parts

### Part 1 — Build DNS zones and records

```powershell
# On DC01

# Create app zone
Add-DnsServerPrimaryZone -Name "app.brewbase.test" -ReplicationScope Domain -DynamicUpdate Secure

# Add A records
Add-DnsServerResourceRecordA -ZoneName "corp.brewbase.test" -Name "app01" -IPv4Address "192.168.10.20"
Add-DnsServerResourceRecordA -ZoneName "corp.brewbase.test" -Name "fs01"  -IPv4Address "192.168.10.30"

# Add CNAME aliases
Add-DnsServerResourceRecordCName -ZoneName "corp.brewbase.test" -Name "inventory" -HostNameAlias "app01.corp.brewbase.test."

# Create reverse lookup zone
Add-DnsServerPrimaryZone -NetworkID "192.168.10.0/24" -ReplicationScope Domain -DynamicUpdate Secure

# Enable aging
Set-DnsServerZoneAging -Name "corp.brewbase.test" -Aging $true -NoRefreshInterval 7.00:00:00 -RefreshInterval 7.00:00:00
Set-DnsServer -ComputerName DC01 -ScavengingInterval 7.00:00:00

# Configure forwarders
Set-DnsServerForwarder -IPAddress 8.8.8.8, 8.8.4.4
```

### Part 2 — Verify from CLIENT01

```powershell
# From CLIENT01
Resolve-DnsName -Name "dc01.corp.brewbase.test"
Resolve-DnsName -Name "app01.corp.brewbase.test"
Resolve-DnsName -Name "inventory.corp.brewbase.test"
Resolve-DnsName -Name "_ldap._tcp.corp.brewbase.test" -Type SRV
```

All should return results. If any fail, check `Get-DnsClientServerAddress` to confirm the client is pointing to DC01.

### Part 3 — Fault injection

The fault script (run by the instructor on DC01) does one or more of the following:
- **Fault A:** Changes CLIENT01's DNS server address to 8.8.8.8 (public resolver cannot resolve internal names)
- **Fault B:** Deletes the SRV records for dc01 from the corp.brewbase.test zone
- **Fault C:** Removes the forwarder and breaks external resolution

### Part 4 — Diagnose the faults

```powershell
# From CLIENT01 — check DNS server
Get-DnsClientServerAddress -AddressFamily IPv4

# Try to resolve internal name
Resolve-DnsName -Name "dc01.corp.brewbase.test" -ErrorAction SilentlyContinue

# Check SRV records
Resolve-DnsName -Name "_ldap._tcp.corp.brewbase.test" -Type SRV -ErrorAction SilentlyContinue

# Check external resolution
Resolve-DnsName -Name "www.google.com" -ErrorAction SilentlyContinue

# From DC01 — check DNS event log
Get-WinEvent -LogName "DNS Server" -MaxEvents 50 | Select-Object TimeCreated, Id, Message | Format-List
```

**Fault A fix:** Restore DNS server address on CLIENT01 to DC01's IP.
```powershell
Set-DnsClientServerAddress -InterfaceAlias "Ethernet" -ServerAddresses "192.168.10.10"
```

**Fault B fix:** Restart Netlogon on DC01 to re-register SRV records.
```powershell
Restart-Service -Name Netlogon -ComputerName DC01
# Wait 30 seconds then verify
Resolve-DnsName -Name "_ldap._tcp.corp.brewbase.test" -Type SRV
```

**Fault C fix:** Restore forwarder.
```powershell
Set-DnsServerForwarder -IPAddress 8.8.8.8, 8.8.4.4
```

### Part 5 — Verify repair

```powershell
# From CLIENT01
Resolve-DnsName -Name "dc01.corp.brewbase.test"
Resolve-DnsName -Name "_ldap._tcp.corp.brewbase.test" -Type SRV
Resolve-DnsName -Name "www.microsoft.com"
```

## Validation

```powershell
# All names resolve
$results = @(
    (Resolve-DnsName "dc01.corp.brewbase.test" -ErrorAction SilentlyContinue),
    (Resolve-DnsName "app01.corp.brewbase.test" -ErrorAction SilentlyContinue),
    (Resolve-DnsName "_ldap._tcp.corp.brewbase.test" -Type SRV -ErrorAction SilentlyContinue)
)
$results | ForEach-Object { if (-not $_) { Write-Warning "Resolution failed for one or more names" } }

# Client points to DC
$dns = (Get-DnsClientServerAddress -AddressFamily IPv4 | Where-Object ServerAddresses).ServerAddresses
if ($dns -notcontains "192.168.10.10") { Write-Warning "Client DNS not pointing to DC01" }
```

## Review checklist

- [ ] app.brewbase.test zone created as AD-integrated
- [ ] A records for app01 and fs01 created
- [ ] Aging enabled on corp.brewbase.test zone
- [ ] All three faults identified using Resolve-DnsName and event log evidence
- [ ] All three faults fixed and all name resolutions working
