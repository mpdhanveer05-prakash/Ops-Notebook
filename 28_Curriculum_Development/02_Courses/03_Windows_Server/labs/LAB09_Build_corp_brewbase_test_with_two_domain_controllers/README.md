# LAB09 — Build corp.brewbase.test with two domain controllers

## Goal

Promote DC01 to create the corp.brewbase.test forest, add DC02 as a second DC, join APP01 and CLIENT01, configure time synchronisation, and verify the domain is healthy using dcdiag and repadmin.

## Prerequisites

- Lab estate from LAB02 is running (DC01, DC02 at correct static IPs)
- L08 and L09 lessons completed

## Parts

### Part 1 — Promote DC01

On DC01:

```powershell
Install-WindowsFeature AD-Domain-Services -IncludeManagementTools

Install-ADDSForest `
    -DomainName "corp.brewbase.test" `
    -DomainNetBiosName "CORP" `
    -ForestMode WinThreshold `
    -DomainMode WinThreshold `
    -InstallDns `
    -SafeModeAdministratorPassword (ConvertTo-SecureString "DSRM@P@ssw0rd1" -AsPlainText -Force) `
    -Force
```

DC01 reboots. Log on as CORP\Administrator.

### Part 2 — Verify DC01 promotion

```powershell
# On DC01 after reboot
dcdiag /v
repadmin /showrepl
Get-ADDomainController -Identity DC01
Get-DnsServerZone -Name "corp.brewbase.test"   # Should exist
```

### Part 3 — Promote DC02

On DC02 first, set DNS to DC01:

```powershell
Set-DnsClientServerAddress -InterfaceAlias "Ethernet" -ServerAddresses 192.168.10.10

Install-WindowsFeature AD-Domain-Services -IncludeManagementTools

Install-ADDSDomainController `
    -DomainName "corp.brewbase.test" `
    -InstallDns `
    -SafeModeAdministratorPassword (ConvertTo-SecureString "DSRM@P@ssw0rd1" -AsPlainText -Force) `
    -Credential (Get-Credential CORP\Administrator) `
    -Force
```

After reboot, update DC02's DNS to point to DC01 primary and DC02 secondary:

```powershell
Set-DnsClientServerAddress -InterfaceAlias "Ethernet" -ServerAddresses 192.168.10.10, 192.168.10.11
```

### Part 4 — Verify replication

```powershell
repadmin /replsummary
repadmin /showrepl
Get-ADDomainController -Filter * | Select-Object Name, Site, IsGlobalCatalog
```

Expected: 0 replication failures.

### Part 5 — Configure time synchronisation

On DC01 (PDC Emulator):

```powershell
w32tm /config /manualpeerlist:"time.windows.com,0x8" /syncfromflags:manual /reliable:yes /update
Restart-Service w32tm
w32tm /resync /force
w32tm /query /status
```

### Part 6 — Join APP01 and CLIENT01

On APP01:
```powershell
Set-DnsClientServerAddress -InterfaceAlias "Ethernet" -ServerAddresses 192.168.10.10, 192.168.10.11
Add-Computer -DomainName "corp.brewbase.test" -Credential (Get-Credential CORP\Administrator) -Restart
```

On CLIENT01:
```powershell
Add-Computer -DomainName "corp.brewbase.test" -Credential (Get-Credential CORP\Administrator) -Restart
```

### Part 7 — Test domain logon

On CLIENT01, log on as CORP\Administrator. Run:

```powershell
whoami /upn
klist     # Should show Kerberos TGT
```

## Validation

```powershell
# From DC01:
dcdiag /v
repadmin /replsummary
Get-ADComputer -Filter * | Select-Object Name  # Should show DC01, DC02, APP01, CLIENT01
w32tm /query /status  # Time source: Local CMOS Clock or external NTP
```

## Cleanup

The domain is used for all subsequent lessons. Do not remove it. Take a "Clean domain" checkpoint on all four VMs after successful validation.

## Review checklist

- [ ] DC01 promoted; dcdiag reports no errors
- [ ] DC02 promoted; repadmin /replsummary shows 0 failures
- [ ] Both DCs are global catalog servers
- [ ] APP01 joined and visible in AD Computers container
- [ ] CLIENT01 joined; domain logon as CORP\Administrator succeeds
- [ ] w32tm /query /status on DC01 shows an NTP source
- [ ] "Clean domain" checkpoint taken on all four VMs
