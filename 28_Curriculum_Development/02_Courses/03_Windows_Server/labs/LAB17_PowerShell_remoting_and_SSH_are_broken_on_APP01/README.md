# LAB17 — PowerShell remoting and SSH are broken on APP01

## Goal

Enable and test RDP with NLA, WinRM, and OpenSSH on APP01. A fault script stops WinRM, removes the SSH firewall rule, and disables NLA on RDP. Diagnose and fix each; validation confirms all three channels work from CLIENT01.

## Prerequisites

- APP01 joined to corp.brewbase.test (LAB02)
- CLIENT01 joined to the domain with RSAT tools

## Parts

### Part 1 — Enable RDP with NLA

```powershell
# On APP01
# Enable RDP
Set-ItemProperty -Path "HKLM:\System\CurrentControlSet\Control\Terminal Server" `
    -Name "fDenyTSConnections" -Value 0

# Require NLA
Set-ItemProperty -Path "HKLM:\System\CurrentControlSet\Control\Terminal Server\WinStations\RDP-Tcp" `
    -Name "UserAuthentication" -Value 1

# Enable firewall rule
Enable-NetFirewallRule -DisplayGroup "Remote Desktop"

# Allow helpdesk to RDP without admin rights
Add-LocalGroupMember -Group "Remote Desktop Users" -Member "CORP\Domain Users" -ErrorAction SilentlyContinue
```

### Part 2 — Enable WinRM

```powershell
# On APP01
Enable-PSRemoting -Force

# Verify
winrm enumerate winrm/config/listener
Test-WSMan -ComputerName localhost
```

### Part 3 — Install and configure OpenSSH

```powershell
# On APP01
Add-WindowsCapability -Online -Name OpenSSH.Server~~~~0.0.1.0
Start-Service sshd
Set-Service -Name sshd -StartupType Automatic

# Place a test key (from CLIENT01, copy your public key)
$keyPath = "$env:ProgramData\ssh\administrators_authorized_keys"
# (Instructor provides test key content)
# icacls to fix permissions
icacls $keyPath /inheritance:r /grant "NT AUTHORITY\SYSTEM:(F)" /grant "BUILTIN\Administrators:(F)"
```

### Part 4 — Fault injection

The fault script does one or more of the following:
- **Fault A:** Stops and disables the WinRM service
- **Fault B:** Removes the OpenSSH-Server-In-TCP firewall rule
- **Fault C:** Sets `UserAuthentication` to 0 (NLA disabled on RDP)

### Part 5 — Diagnose and fix

```powershell
# From CLIENT01 — test each channel
Test-NetConnection -ComputerName APP01 -Port 3389   # RDP
Test-NetConnection -ComputerName APP01 -Port 5985   # WinRM HTTP
Test-NetConnection -ComputerName APP01 -Port 22     # SSH

# Try Enter-PSSession
Enter-PSSession -ComputerName APP01 -ErrorAction SilentlyContinue

# From APP01 — check service state
Get-Service WinRM, sshd | Select-Object Name, Status, StartType

# Check firewall rules
Get-NetFirewallRule | Where-Object { $_.DisplayName -match "WinRM|SSH|Remote Desktop" } |
    Select-Object DisplayName, Enabled, Action

# Check NLA registry value
Get-ItemProperty "HKLM:\System\CurrentControlSet\Control\Terminal Server\WinStations\RDP-Tcp" `
    -Name UserAuthentication
```

**Fault A fix:**
```powershell
Set-Service -Name WinRM -StartupType Automatic
Start-Service WinRM
Enable-PSRemoting -Force
```

**Fault B fix:**
```powershell
New-NetFirewallRule -Name "OpenSSH-Server-In-TCP" -DisplayName "OpenSSH SSH Server (sshd)" `
    -Direction Inbound -Protocol TCP -LocalPort 22 -Action Allow -Profile Any
```

**Fault C fix:**
```powershell
Set-ItemProperty -Path "HKLM:\System\CurrentControlSet\Control\Terminal Server\WinStations\RDP-Tcp" `
    -Name "UserAuthentication" -Value 1
```

### Part 6 — Verify repair

```powershell
# From CLIENT01
Invoke-Command -ComputerName APP01 -ScriptBlock { hostname }
Test-NetConnection -ComputerName APP01 -Port 22
Test-NetConnection -ComputerName APP01 -Port 3389
```

## Validation

```powershell
# WinRM is running
$svc = Get-Service -Name WinRM -ComputerName APP01 -ErrorAction SilentlyContinue
if ($svc.Status -ne "Running") { Write-Warning "WinRM not running" }

# SSH port reachable
$ssh = Test-NetConnection -ComputerName APP01 -Port 22 -WarningAction SilentlyContinue
if (-not $ssh.TcpTestSucceeded) { Write-Warning "SSH port 22 not reachable" }

# NLA enabled
$nla = Invoke-Command -ComputerName APP01 -ScriptBlock {
    (Get-ItemProperty "HKLM:\System\CurrentControlSet\Control\Terminal Server\WinStations\RDP-Tcp").UserAuthentication
}
if ($nla -ne 1) { Write-Warning "NLA not required on RDP" }
```

## Review checklist

- [ ] RDP enabled with NLA required on APP01
- [ ] WinRM enabled and Enter-PSSession works from CLIENT01
- [ ] OpenSSH installed and SSH port reachable
- [ ] All three faults identified and fixed
- [ ] All three channels verified working after repair
