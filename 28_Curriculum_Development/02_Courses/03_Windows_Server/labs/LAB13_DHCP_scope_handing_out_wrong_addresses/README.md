# LAB13 — DHCP scope handing out wrong addresses

## Goal

Install and configure DHCP with failover on DC01 and DC02. A fault script misconfigures scope options and exclusions. Diagnose and fix each fault; validation confirms clients receive correct addresses and options.

## Prerequisites

- corp.brewbase.test domain built (LAB09)
- DC01 and DC02 running

## Parts

### Part 1 — Install and configure DHCP on DC01

```powershell
# Install role
Install-WindowsFeature -Name DHCP -IncludeManagementTools -ComputerName DC01

# Authorize in AD
Add-DhcpServerInDC -DnsName "dc01.corp.brewbase.test" -IPAddress 192.168.10.10

# Create scope
Add-DhcpServerv4Scope -Name "CorpLAN" -StartRange 192.168.10.100 `
    -EndRange 192.168.10.200 -SubnetMask 255.255.255.0 -State Active `
    -LeaseDuration (New-TimeSpan -Days 8)

# Exclusions for static devices
Add-DhcpServerv4ExclusionRange -ScopeId 192.168.10.0 -StartRange 192.168.10.1 -EndRange 192.168.10.20

# Scope options
Set-DhcpServerv4OptionValue -ScopeId 192.168.10.0 `
    -DnsServer 192.168.10.10, 192.168.10.11 `
    -DnsDomain "corp.brewbase.test" -Router 192.168.10.1
```

### Part 2 — Install DHCP on DC02 and configure failover

```powershell
# Install role on DC02
Install-WindowsFeature -Name DHCP -IncludeManagementTools -ComputerName DC02

# Authorize DC02
Add-DhcpServerInDC -DnsName "dc02.corp.brewbase.test" -IPAddress 192.168.10.11

# Configure failover from DC01
Add-DhcpServerv4Failover -Name "CorpLAN-Failover" -PartnerServer "dc02.corp.brewbase.test" `
    -ScopeId 192.168.10.0 -LoadBalancePercent 50 `
    -MaxClientLeadTime (New-TimeSpan -Hours 1) `
    -AutoStateTransition $true -StateSwitchInterval (New-TimeSpan -Minutes 10)
```

### Part 3 — Verify from CLIENT01

```powershell
# Renew IP lease
ipconfig /release
ipconfig /renew
ipconfig /all
# Confirm: IP in 192.168.10.100-200, gateway 192.168.10.1, DNS 192.168.10.10/11
```

### Part 4 — Fault injection

The fault script does one or more of the following:
- **Fault A:** Changes DNS option to 8.8.8.8 (clients cannot resolve internal names)
- **Fault B:** Adds an exclusion range that covers the entire usable pool (no leases can be assigned)
- **Fault C:** Sets the scope state to Inactive (no offers sent)

### Part 5 — Diagnose and fix

```powershell
# Check scope statistics
Get-DhcpServerv4ScopeStatistics -ScopeId 192.168.10.0

# Check scope options
Get-DhcpServerv4OptionValue -ScopeId 192.168.10.0

# Check exclusions
Get-DhcpServerv4ExclusionRange -ScopeId 192.168.10.0

# Check scope state
Get-DhcpServerv4Scope -ScopeId 192.168.10.0 | Select-Object ScopeId, State

# DHCP server event log
Get-WinEvent -LogName "Microsoft-Windows-DHCP-Server/Operational" -MaxEvents 50 |
    Select-Object TimeCreated, Id, Message | Format-List
```

**Fault A fix:** `Set-DhcpServerv4OptionValue -ScopeId 192.168.10.0 -DnsServer 192.168.10.10, 192.168.10.11`

**Fault B fix:** Remove the overlapping exclusion: `Remove-DhcpServerv4ExclusionRange -ScopeId 192.168.10.0 -StartRange X -EndRange Y`

**Fault C fix:** `Set-DhcpServerv4Scope -ScopeId 192.168.10.0 -State Active`

### Part 6 — Verify repair

```powershell
ipconfig /release
ipconfig /renew
ipconfig /all
Resolve-DnsName dc01.corp.brewbase.test
```

## Validation

```powershell
# Scope is active
$scope = Get-DhcpServerv4Scope -ScopeId 192.168.10.0
if ($scope.State -ne "Active") { Write-Warning "Scope not active" }

# DNS option is correct
$opts = Get-DhcpServerv4OptionValue -ScopeId 192.168.10.0 -OptionId 6
if ($opts.Value -notcontains "192.168.10.10") { Write-Warning "DNS option incorrect" }

# Failover is healthy
$fo = Get-DhcpServerv4Failover -Name "CorpLAN-Failover"
if ($fo.State -ne "Normal") { Write-Warning "Failover not in Normal state" }
```

## Review checklist

- [ ] DHCP installed and authorized on DC01 and DC02
- [ ] Scope created with correct range and exclusions
- [ ] Scope options set (DNS, gateway, domain)
- [ ] Failover configured in load-balance mode
- [ ] All three faults identified and fixed
- [ ] CLIENT01 receives correct address and options after repair
