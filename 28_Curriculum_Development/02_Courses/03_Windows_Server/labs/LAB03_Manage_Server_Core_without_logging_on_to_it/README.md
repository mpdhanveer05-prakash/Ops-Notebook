# LAB03 — Manage Server Core without logging on to it

## Goal

Install Windows Admin Center on APP01 and RSAT on CLIENT01. Then, from CLIENT01 — without opening a console session on DC02 — install a Windows feature on DC02, view its services and event logs, and restart it.

## Prerequisites

- Lab estate from LAB02 is running (DC01, DC02, APP01, CLIENT01 with static IPs)
- Administrator credentials for all VMs
- APP01 has internet access (for WAC download)

## Parts

### Part 1 — Install Windows Admin Center on APP01

1. Log on to APP01 as Administrator.
2. Download the WAC installer from aka.ms/WACDownload.
3. Run the installer and select port 443 with a self-generated certificate.
4. After install, verify the WAC service is running:
```powershell
Get-Service ServerManagementGateway
```

### Part 2 — Install RSAT on CLIENT01

Log on to CLIENT01 as a local administrator, then:

```powershell
# Install Active Directory tools and DNS Manager
Add-WindowsCapability -Online -Name "Rsat.ActiveDirectory.DS-LDS.Tools~~~~0.0.1.0"
Add-WindowsCapability -Online -Name "Rsat.Dns.Tools~~~~0.0.1.0"
Add-WindowsCapability -Online -Name "Rsat.ServerManager.Tools~~~~0.0.1.0"

# Verify
Get-WindowsCapability -Online -Name RSAT* | Where-Object State -eq Installed
```

### Part 3 — Add DC02 to Server Manager and install a feature

From CLIENT01, open Server Manager → Manage → Add Servers → type DC02 → OK.

Then install Telnet-Client on DC02:

```powershell
Install-WindowsFeature -Name Telnet-Client -ComputerName DC02
```

Verify on DC02:

```powershell
Invoke-Command -ComputerName DC02 -ScriptBlock {
    (Get-WindowsFeature Telnet-Client).InstallState
}
```

Expected output: `Installed`

### Part 4 — View DC02 services and events via WAC

1. Open a browser on CLIENT01 and navigate to `https://APP01` (accept the certificate warning).
2. Add DC02 as a connection (+ Add → Server → type `DC02`).
3. Click DC02 → Services — find the "Windows Remote Management" service and confirm it is Running.
4. Click DC02 → Events → System log — look for event ID 7036 (service state changes).

### Part 5 — Restart DC02 remotely

From CLIENT01:

```powershell
Restart-Computer -ComputerName DC02 -Wait -For PowerShell -Timeout 120 -Delay 2
Write-Output "DC02 is back online"
```

## Validation

```powershell
# From CLIENT01 — confirm Telnet-Client is installed on DC02
Invoke-Command -ComputerName DC02 -ScriptBlock {
    (Get-WindowsFeature Telnet-Client).InstallState
}

# Confirm DC02 is online after restart
Test-Connection -ComputerName DC02 -Count 1
```

## Cleanup

```powershell
# Remove Telnet-Client from DC02 (optional — it does no harm)
Uninstall-WindowsFeature -Name Telnet-Client -ComputerName DC02
```

## Review checklist

- [ ] WAC installed on APP01 and accessible from CLIENT01 browser at https://APP01
- [ ] RSAT Active Directory and DNS tools installed on CLIENT01
- [ ] Telnet-Client installed on DC02 via Server Manager remote install
- [ ] DC02 services visible in WAC
- [ ] DC02 restarted remotely from CLIENT01 without opening a local console
