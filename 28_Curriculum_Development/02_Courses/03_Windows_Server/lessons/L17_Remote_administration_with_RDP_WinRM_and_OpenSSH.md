---
id: C03-L17
title: "Remote administration with RDP, WinRM and OpenSSH"
course: C03
module: C03-M6
lesson_number: 17
status: draft
validated_on: null
level: intermediate
type: hands-on
estimated_minutes: 120
---

# Remote administration with RDP, WinRM, and OpenSSH

## 1. Lesson introduction

Managing a Windows Server without logging on locally requires remote administration channels: Remote Desktop Protocol (RDP) for GUI sessions, Windows Remote Management (WinRM) for PowerShell remoting and CIM, and OpenSSH for text-based sessions from Linux/macOS clients or CI/CD pipelines. This lesson teaches you to configure and secure all three, and to understand when to use each.

## 2. Prerequisites

| You need to be able to... | Taught in |
|---|---|
| Use PowerShell for server management | C03-L04 |
| Manage Windows Defender Firewall rules | C03-L16 |

## 3. Learning objectives

After this lesson you will be able to:

- Configure RDP with NLA and limit access to Domain Admins using the Remote Desktop Users group
- Enable WinRM with HTTPS transport and use `Enter-PSSession` and `Invoke-Command` securely
- Install and configure OpenSSH Server on Windows Server for key-based authentication
- Explain the security profile of each protocol and choose the right one for a given scenario

## 4. Conceptual explanation

### RDP — Remote Desktop Protocol

RDP (port 3389) gives a full graphical session. Network Level Authentication (NLA) requires the client to authenticate before the session is created, preventing unauthenticated RDP handshakes. Access is controlled by membership in the Remote Desktop Users group (or local Administrators). RDP should be restricted to a management VLAN or VPN.

### WinRM — Windows Remote Management

WinRM (port 5985 HTTP, 5986 HTTPS) is the Microsoft implementation of WS-Management. It powers PowerShell remoting (`Enter-PSSession`, `Invoke-Command`) and CIM sessions (remote hardware/software inventory). For production, use HTTPS transport with a valid certificate. For lab/domain environments, HTTP is acceptable if the domain provides mutual authentication via Kerberos.

### OpenSSH on Windows

Since Windows Server 2019, OpenSSH Server is a Windows optional feature. It provides an `ssh` server on port 22. When configured for key-based authentication, it is the preferred method for CI/CD pipelines, Linux admins, and automation tools that do not speak WinRM. Keys are managed in `~/.ssh/authorized_keys` for regular users and `%ProgramData%\ssh\administrators_authorized_keys` for administrators.

### Key terms

| Term | Definition |
|---|---|
| NLA | Network Level Authentication — requires auth before RDP session is created |
| WinRM | Windows Remote Management — the WS-Management service (HTTP/HTTPS) |
| PowerShell remoting | `Enter-PSSession` / `Invoke-Command` over WinRM |
| OpenSSH Server | The sshd daemon available as a Windows optional feature since WS2019 |
| Authorized keys | SSH public keys stored server-side that allow key-based login |

## 5. Architecture and working principles

```mermaid
%% C03-D14
graph LR
    CL["Admin client\n(Windows/Linux/macOS)"]
    SRV["Windows Server\n(Server Core or Desktop Experience)"]
    RDP["RDP :3389\n(GUI session, NLA)"]
    WRM["WinRM :5985/:5986\n(PowerShell / CIM)"]
    SSH["OpenSSH :22\n(shell, file copy, CI/CD)"]
    CL -->|"mstsc.exe / Remote Desktop"| RDP
    CL -->|"Enter-PSSession / Invoke-Command"| WRM
    CL -->|"ssh / scp / sftp"| SSH
    RDP --> SRV
    WRM --> SRV
    SSH --> SRV
```

## 6. Real-world engineering examples

**WinRM for mass management:** The operations team needed to push a configuration change (disable a registry key) to 40 Windows servers at 02:00 on a Saturday. Using `Invoke-Command -ComputerName (Get-Content servers.txt) -ScriptBlock { ... }`, the entire fleet was updated in parallel in under two minutes. With RDP, the same task would have taken hours of manual sessions.

**OpenSSH for CI/CD:** The Brewbase deployment pipeline runs on a Linux CI server. After configuring OpenSSH Server on APP01 and placing the CI runner's public key in `administrators_authorized_keys`, the pipeline can run PowerShell commands over SSH (`ssh admin@app01 "powershell -Command Start-IISSite BrewInventory"`) without storing Windows credentials in the pipeline.

## 7. Technical demonstration

### Configure RDP with NLA

```powershell
# Enable RDP and require NLA
Set-ItemProperty -Path "HKLM:\System\CurrentControlSet\Control\Terminal Server" `
    -Name "fDenyTSConnections" -Value 0
Set-ItemProperty -Path "HKLM:\System\CurrentControlSet\Control\Terminal Server\WinStations\RDP-Tcp" `
    -Name "UserAuthentication" -Value 1

# Allow RDP through firewall
Enable-NetFirewallRule -DisplayGroup "Remote Desktop"

# Add a user to Remote Desktop Users (not making them an admin)
Add-LocalGroupMember -Group "Remote Desktop Users" -Member "CORP\helpdesk-team"
```

### Enable WinRM with HTTPS

```powershell
# Enable WinRM (creates HTTP listener on 5985 — domain only)
Enable-PSRemoting -Force

# For HTTPS: create a self-signed cert and add HTTPS listener
$cert = New-SelfSignedCertificate -DnsName (hostname) -CertStoreLocation Cert:\LocalMachine\My
New-Item -Path "WSMan:\localhost\Listener" -Transport HTTPS -Address * `
    -CertificateThumbprint $cert.Thumbprint -Force

# Allow WinRM HTTPS through firewall
New-NetFirewallRule -Name "WinRM-HTTPS" -DisplayName "WinRM HTTPS" `
    -Direction Inbound -Protocol TCP -LocalPort 5986 -Action Allow -Profile Domain

# Test from another machine
Enter-PSSession -ComputerName DC01 -UseSSL -SessionOption (New-PSSessionOption -SkipCACheck)
```

### Install and configure OpenSSH Server

```powershell
# Install OpenSSH Server feature
Add-WindowsCapability -Online -Name OpenSSH.Server~~~~0.0.1.0

# Start and configure auto-start
Start-Service sshd
Set-Service -Name sshd -StartupType Automatic

# Allow SSH through firewall (rule is auto-created)
Get-NetFirewallRule -Name "OpenSSH-Server-In-TCP"

# Configure key-based auth for administrators
# Place the CI runner's public key in:
$adminKeysPath = "$env:ProgramData\ssh\administrators_authorized_keys"
"ssh-ed25519 AAAA... ci-runner@brewbase" | Add-Content $adminKeysPath

# Set correct permissions on authorized_keys (remove inherited permissions)
icacls $adminKeysPath /inheritance:r /grant "SYSTEM:(F)" /grant "Administrators:(F)"
```

### Remote commands

```powershell
# PowerShell remoting
Enter-PSSession -ComputerName APP01
Invoke-Command -ComputerName APP01 -ScriptBlock { Get-Service -Name W3SVC }

# SSH
ssh admin@app01.corp.brewbase.test "powershell -Command Get-Service W3SVC"
```

## 8. Hands-on lab

**Lab C03-LAB17:** PowerShell remoting and SSH are both broken on APP01.

See `labs/LAB17_PowerShell_remoting_and_SSH_are_broken_on_APP01/README.md`.

**Goal:** Enable and test RDP, WinRM, and OpenSSH on APP01. A fault script stops WinRM, removes the SSH firewall rule, and disables NLA on RDP. Diagnose and fix each; validation confirms all three channels work from CLIENT01.

## 9. Common mistakes and troubleshooting

| Mistake | Symptom | Fix |
|---|---|---|
| WinRM not enabled | Cannot connect with Enter-PSSession | `Enable-PSRemoting -Force` on the server |
| Firewall blocking 5985/5986 | WinRM connection refused | Add inbound rule for 5985 or 5986 |
| NLA disabled on RDP | Credential prompt shown to unauthenticated user | Set UserAuthentication registry value to 1 |
| Wrong admin_authorized_keys permissions | SSH key auth fails | `icacls` to restrict to SYSTEM and Administrators only |
| CredSSP delegation required | Cannot access network resources inside PSSession | Use Kerberos delegation or CredSSP (carefully) |

## 10. Best practices

- Use WinRM HTTPS or Kerberos-authenticated HTTP (domain only); never use WinRM HTTP on untrusted networks
- Restrict RDP to a management VLAN; never expose port 3389 to the internet
- Prefer key-based SSH authentication over passwords for all automated access
- Audit RDP logons with Event ID 4624 (Logon Type 10) and failed attempts with Event ID 4625

## 11. Knowledge check

1. What is Network Level Authentication (NLA) in RDP and why is it important?
2. What two ports does WinRM use for HTTP and HTTPS transport?
3. What cmdlet enables PowerShell remoting on a Windows Server?
4. What command opens an interactive remote PowerShell session on APP01?
5. Where are SSH authorized keys stored for administrator accounts on Windows?
6. What firewall rule group covers Remote Desktop connections in Windows Firewall?
7. What cmdlet runs a command on multiple remote computers in parallel?
8. What is the minimum group membership required for RDP access (without making users admins)?

## 12. Practical assignment

1. Enable RDP on APP01 with NLA required.
2. Enable WinRM on APP01 and test `Enter-PSSession -ComputerName APP01` from CLIENT01.
3. Install OpenSSH Server on APP01 and place your public key in `administrators_authorized_keys`.
4. From CLIENT01, run `ssh admin@app01.corp.brewbase.test "hostname"` and confirm it returns APP01.

## 13. Lesson summary

Windows Server offers three remote administration channels: RDP (GUI, port 3389), WinRM (PowerShell remoting and CIM, ports 5985/5986), and OpenSSH (SSH text sessions, port 22). NLA protects RDP by requiring authentication before the session is created. WinRM is used for PowerShell remoting and mass management with `Invoke-Command`. OpenSSH provides Linux-compatible remote access and is the preferred channel for CI/CD pipelines. All three require appropriate firewall rules and should be restricted to management networks or VPNs in production.

## 14. Further learning

- Microsoft: PowerShell remoting — learn.microsoft.com/powershell/scripting/learn/remoting
- Microsoft: OpenSSH on Windows — learn.microsoft.com/windows-server/administration/openssh
- Lesson C03-L03: Server Manager, Windows Admin Center, and RSAT
