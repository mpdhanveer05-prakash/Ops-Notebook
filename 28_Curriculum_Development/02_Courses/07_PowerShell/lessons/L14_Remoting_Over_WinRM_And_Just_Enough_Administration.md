---
id: C07-L14
course: C07
module: C07-M5
title: Remoting over WinRM and Just Enough Administration
level: intermediate
type: hands-on
estimated_minutes: 180
prerequisites: [C07-L07]
environment: local-vm
cost: "Free. No accounts and no paid services (Windows Server evaluation VMs from the C03 lab)."
tools: ["Windows PowerShell 5.1 or PowerShell 7 on a Windows client", "Two Windows Server 2025 evaluation VMs from the C03 lab domain (APP01 and a client or second server)", "Authoring machine: Windows 11, Windows PowerShell 5.1 build 5.1.26100.9711, not elevated, no lab VMs"]
diagrams: [C07-D06]
labs: [C07-LAB14]
deprecations: []
status: draft
last_reviewed: 2026-11-16
validated_on: null
---

# Remoting over WinRM and Just Enough Administration

## 1. Lesson introduction

The Brewbase platform now has several Windows servers: an application server `APP01`, a build host, a jump box. At 02:00 the on-call engineer needs to know which of them is running the stale `BrewApi` service, restart it, and move a config file. Logging into each server with Remote Desktop works for three servers and not for thirty. Meanwhile the help-desk group is asking for the ability to restart Brewbase services, and the security team is asking why a help-desk account would need to be an administrator to do it.

**PowerShell remoting** solves the first problem: you run commands on many computers at once from one prompt, with results returned as objects. **Just Enough Administration (JEA)** solves the second: it lets a user connect to a *restricted* endpoint where only the commands you allow exist, and the work is done under a temporary privileged identity the user never holds. Together they are the standard Windows answer to "automate and delegate without handing out administrator rights".

This lesson covers the WinRM stack and its ports, `Invoke-Command` fan-out, persistent sessions, file copy and implicit remoting, authentication choices and their traps (TrustedHosts, the double-hop problem, why CredSSP is discouraged), and then JEA: session configuration files, role capability files, virtual accounts and transcripts. The target is the C03 lab domain (built in C03-L09); the lab uses `APP01`.

**The problem this lesson solves:** administering many Windows servers by hand does not scale, and giving staff full administrator rights to do small tasks is an unacceptable risk; remoting plus JEA gives scalable, auditable, least-privilege remote administration.

## 2. Prerequisites

- C07-L07: advanced functions and error handling, because remote code returns objects and errors you must handle.
- C03-L09 (the lab domain with `APP01`, a client and a `HelpDesk` group) for the lab. Without the VMs you can read and run the file-generation steps only.
- Basic networking: what a TCP port is and what a firewall rule does (C04).

**Self-check:**
1. What is a TCP listener, and what is the default HTTPS port?
2. What is a Kerberos ticket used for, in one sentence?
3. What is a security group and why do administrators grant rights to groups rather than people?

## 3. Learning objectives

After this lesson you will be able to:

1. **Configure** WinRM remoting and run commands on many servers with `Invoke-Command` and persistent sessions.
2. **Explain** the authentication options (Kerberos, NTLM, CredSSP, certificates), TrustedHosts and the double-hop problem.
3. **Copy** files and **import** commands across sessions.
4. **Build** a JEA endpoint that lets a help-desk group run only approved commands.

## 4. Conceptual explanation

### 4.1 WS-Management, WinRM and the listeners

**WS-Management (WS-Man)** is a standard protocol for managing computers over HTTP-style messages. **Windows Remote Management (WinRM)** is Microsoft's implementation: a Windows service that listens for WS-Man requests. **PowerShell remoting** is a layer on top: it asks WinRM for a *PowerShell session* (a runspace on the remote machine), sends commands, and gets serialized objects back.

WinRM listens on:

| Transport | Port | Notes |
|---|---|---|
| HTTP | **5985** | Default. The *transport* is plain HTTP, but PowerShell remoting encrypts the message payload at the protocol level when the authentication is Kerberos or NTLM |
| HTTPS | **5986** | Needs a server certificate; TLS protects the whole channel and lets the client verify the server |

On the authoring machine the service existed and was running (`Get-Service WinRM`: Status Running, StartType Automatic). A local identity probe worked without any special rights:

```powershell
Test-WSMan localhost
```

```text
wsmid           : http://schemas.dmtf.org/wbem/wsman/identity/1/wsmanidentity.xsd
ProtocolVersion : http://schemas.dmtf.org/wbem/wsman/1/wsman.xsd
ProductVendor   : Microsoft Corporation
ProductVersion  : OS: 0.0.0 SP: 0.0 Stack: 3.0
```

`Test-WSMan` is the first diagnostic: if it answers, the service and a listener are alive and reachable.

To make a machine accept remoting commands you run, in an **elevated** session:

```powershell
Enable-PSRemoting -Force
```

It starts the WinRM service and sets it to start automatically, creates the HTTP listener, opens the firewall rule for port 5985, and registers the default **session configurations** (the "endpoints" clients connect to; `Microsoft.PowerShell` is the default). It refuses on a network profile of Public unless you add `-SkipNetworkProfileCheck`, which is a deliberate safety. On Windows Server it is already enabled for local administrators. PowerShell 7 registers its own endpoint (`PowerShell.7`) when you run `Enable-PSRemoting` from `pwsh`, so each edition can be targeted.

Who may connect to the default endpoint? Members of the local **Administrators** group (and, on servers, the *Remote Management Users* group for some tasks). A normal user gets "Access is denied". That is the point where JEA changes the picture (4.7).

On the authoring machine, a non-elevated attempt shows how this looks:

```powershell
Invoke-Command -ComputerName localhost -ScriptBlock { 1 }
```

```text
Connecting to remote server localhost failed with the following error message : Access is denied. For more information, see the about_Remote_Troubleshooting Help topic.
```

Without elevation the account is not an administrator for the remoting endpoint; `winrm enumerate winrm/config/listener` also returned `Access is denied. Error number: -2147024891 0x80070005`. Remember this text: "Access is denied" is the most common remoting error and nearly always means *authorisation*, not networking.

### 4.2 Fan-out with `Invoke-Command`

```powershell
$servers = 'APP01', 'BUILD01', 'JUMP01'
Invoke-Command -ComputerName $servers -ScriptBlock {
    Get-Service -Name BrewApi, BrewWorker | Select-Object Name, Status
}
```

`Invoke-Command` connects to every listed computer in parallel, runs the script block on each, and streams the results back. Each returned object carries an extra property, **`PSComputerName`**, so you can group and sort by server. Key parameters:

| Parameter | Purpose |
|---|---|
| `-ComputerName` | One or more targets (names; not IP addresses with Kerberos, see 4.4) |
| `-ScriptBlock` / `-FilePath` | The code to run; `-FilePath` runs a local `.ps1` remotely |
| `-ThrottleLimit` | Maximum simultaneous connections (default **32**); lower it to protect a network or a slow target |
| `-AsJob` | Run in the background and return a job (`Get-Job`, `Receive-Job`); long operations that should not block your prompt |
| `-Credential` | Alternate account |
| `-ArgumentList`, `$using:` | Pass local values into the block |
| `-Session` | Reuse an existing session instead of connecting each time |
| `-UseSSL`, `-Port`, `-Authentication`, `-ConfigurationName` | Transport and endpoint choices |

**Local variables do not exist remotely.** The script block runs in another process:

```powershell
$name = 'BrewApi'
Invoke-Command -ComputerName APP01 -ScriptBlock { Get-Service -Name $using:name }   # works
Invoke-Command -ComputerName APP01 -ScriptBlock { Get-Service -Name $name }          # $name is empty remotely
```

**Results are deserialized.** Objects travel as XML, so what you receive is a *snapshot* with its properties but **without methods**: a `Service` object comes back as `Deserialized.System.ServiceProcess.ServiceController`, and calling `.Stop()` on it fails. Do the work *inside* the block (`Restart-Service`), and return only the data you need. Errors arrive as error records; a target that cannot be reached produces a `PSRemotingTransportException` for that computer while the others still return.

### 4.3 Sessions, `Enter-PSSession`, file copy and implicit remoting

Connecting costs time (authentication, runspace creation). A **persistent session** is created once and reused, and it keeps state between commands:

```powershell
$s = New-PSSession -ComputerName APP01
Invoke-Command -Session $s -ScriptBlock { $count = (Get-Service).Count }
Invoke-Command -Session $s -ScriptBlock { $count }      # variable survived in the session
Enter-PSSession -Session $s                              # interactive prompt: [APP01]: PS C:\>
Exit-PSSession
Remove-PSSession $s
```

`Enter-PSSession` is for interactive one-to-one work, `Invoke-Command` for automation. Always remove sessions you create (`Remove-PSSession`), because each holds a process on the remote machine; `Get-PSSession` lists what you hold.

**Copy files** over a session, without file shares:

```powershell
Copy-Item -Path .\brewapi.json -Destination C:\Brewbase\config\ -ToSession $s
Copy-Item -Path C:\Brewbase\logs\api.log -Destination .\logs\ -FromSession $s
```

**Implicit remoting** brings remote commands into your local session as if they were local:

```powershell
Import-Module ActiveDirectory -PSSession $s            # or: Import-PSSession $s -Module ActiveDirectory
Get-ADUser -Filter 'Name -like "alex*"'               # runs on the remote machine, returns objects locally
```

The imported commands are thin local proxies; useful when a module (such as the AD tools) is installed only on a management server. They can feel slow because every call crosses the network and the results are deserialized.

### 4.4 Authentication

Remoting needs to answer two questions: *who are you?* and *is that really the server I meant?*

| Method | How it works | Where it fits | Cautions |
|---|---|---|---|
| **Kerberos** (default in a domain; via **Negotiate**) | Domain controller issues tickets; client and server prove identity to each other (**mutual authentication**) | Computers in the same AD domain, connecting by **host name** | Needs a correct name and SPN; connecting by IP address falls back to NTLM |
| **NTLM** | Challenge-response with the password hash; no mutual authentication | Workgroup machines, IP addresses, cross-domain without trust | Server identity is not verified; weaker; requires **TrustedHosts** on the client for non-domain targets |
| **CredSSP** | Delegates your *actual credentials* to the remote machine so it can use them onward | Historically used to solve double-hop | The remote server holds a reusable copy of your password-equivalent. If that server is compromised the attacker gets your credentials. **Discouraged**; disabled by default |
| **Certificate** | Client presents a certificate mapped to a local user | Automation across workgroups | Certificate lifecycle to manage |
| **Basic** | User name and password in Base64 | Only over HTTPS and only if unavoidable | Off by default |

**TrustedHosts** (`WSMan:\localhost\Client\TrustedHosts`) is a client setting that says "allow me to connect to these non-domain computers even though I cannot verify who they are". Using `*` means *any* machine, so an attacker who answers on that name receives your authentication attempt. Prefer specific names, prefer an HTTPS listener (the client then verifies the server certificate and TrustedHosts is not needed), and treat TrustedHosts as a lab convenience.

```powershell
# Lab workgroup example only
Set-Item WSMan:\localhost\Client\TrustedHosts -Value 'APP01' -Concatenate -Force
```

**HTTPS listener.** Create or obtain a certificate whose subject matches the server name, then create a listener on 5986, open the firewall for it and connect with `-UseSSL`. For a lab, `New-SelfSignedCertificate` is enough; in production use a certificate from your internal CA.

### 4.5 The double-hop problem

You connect from your laptop (hop 1) to `APP01` and inside that session try to open a file share on `FILE01` (hop 2). It fails with "Access is denied", although your account has access. Reason: with Kerberos the ticket proves who you are to `APP01`, but `APP01` is not given your credentials, so it cannot present *you* to `FILE01`. The remote session ends up trying as an anonymous or machine identity.

Solutions, in order of preference:

1. **Avoid the second hop.** Run the work from the machine that needs it; copy the data over the session instead.
2. **Resource-based Kerberos constrained delegation (RBKCD).** The *target* (`FILE01`) says which servers may delegate users to it (`Set-ADComputer FILE01 -PrincipalsAllowedToDelegateToAccount APP01$`). Narrow, set on the resource, works across domains (concept here; configuration is in the AD lessons).
3. **Pass a credential into the block** (`$using:cred`) and use it explicitly for the second connection; simple but you must handle the secret carefully (C07-L11).
4. **JEA with a RunAs account** whose own rights cover the second resource.
5. CredSSP: it works, and is the one to avoid, for the reason in the table.

### 4.6 What the lab domain gives you

The C03 lab domain (built in C03-L09) provides `APP01` (the target), a domain-joined client, a `HelpDesk` security group (`BREWBASE\HelpDesk`) and Kerberos, so connecting by name just works, with no TrustedHosts. All steps in the lab use host names, not IP addresses, for exactly that reason.

### 4.7 Just Enough Administration (JEA)

Normal remoting gives an administrator everything. JEA applies **least privilege** to remote administration through three ideas:

1. **A constrained endpoint.** A dedicated session configuration (an endpoint with its own name, for example `BrewHelpDesk`). Connecting to it gives a session in **`RestrictedRemoteServer`** mode, where only a tiny set of built-in commands exists (`Get-Command`, `Exit-PSSession`, `Select-Object`, ...), plus what you add. The language mode is `NoLanguage`: no variables, no script blocks, no `.NET` calls.
2. **Roles.** A **role capability file** (`.psrc`) lists the commands, functions, aliases and external programs a role may use, and can restrict parameters and parameter values.
3. **A virtual account.** The user connects with their own identity, but the commands run as a **temporary local account** that exists only for that session. It can be an administrator on that server, the user never is, and it vanishes afterwards. Every session can be **transcribed** to a folder for audit.

**Two files:**

| File | Extension | Created with | Lives | Content |
|---|---|---|---|---|
| Session configuration | `.pssc` | `New-PSSessionConfigurationFile` | anywhere; registered once | Session type, virtual account, transcript folder, and `RoleDefinitions`: which **group** gets which **role** |
| Role capability | `.psrc` | `New-PSRoleCapabilityFile` | in the **`RoleCapabilities` folder of a PowerShell module** on the target | Visible cmdlets, functions, external commands, with parameter restrictions |

Here is the pair for the lab, as files validated on Windows PowerShell 5.1 (`Test-PSSessionConfigurationFile` returned `True` and `Import-PowerShellDataFile` parsed the role file with two visible cmdlets):

```powershell
# BrewHelpDesk.pssc
@{
    SchemaVersion = '2.0.0.0'
    GUID = '2d5e6a3c-7a3b-4c52-8f1d-6c1f0b7e9a22'
    Author = 'Brewbase Ops'
    SessionType = 'RestrictedRemoteServer'
    RunAsVirtualAccount = $true
    TranscriptDirectory = 'C:\ProgramData\JEAConfiguration\Transcripts'
    RoleDefinitions = @{
        'BREWBASE\HelpDesk' = @{ RoleCapabilities = 'BrewHelpDesk' }
    }
}
```

```powershell
# BrewHelpDesk.psrc  (stored as ...\BrewHelpDesk\RoleCapabilities\BrewHelpDesk.psrc)
@{
    GUID = '8c1f0b7e-3f0e-4a0a-9a3b-5a8a1d1b0a11'
    Author = 'Brewbase Ops'
    Description = 'Help desk: read status of and restart the Brewbase services only'
    VisibleCmdlets = @(
        @{ Name = 'Get-Service';     Parameters = @{ Name = 'Name'; ValidateSet = 'BrewApi', 'BrewWorker' } },
        @{ Name = 'Restart-Service'; Parameters = @{ Name = 'Name'; ValidateSet = 'BrewApi', 'BrewWorker' } }
    )
    VisibleFunctions = @()
    VisibleExternalCommands = @()
}
```

Register on the target, in an elevated session (the lab script `Register-BrewJea.ps1` does these steps):

```powershell
Register-PSSessionConfiguration -Name BrewHelpDesk -Path .\BrewHelpDesk.pssc -Force
```

A help-desk user then connects with the endpoint name:

```powershell
Enter-PSSession -ComputerName APP01 -ConfigurationName BrewHelpDesk
[APP01]: PS> Restart-Service -Name BrewApi         # allowed
[APP01]: PS> Get-Process                           # refused
```

```text
The term 'Get-Process' is not recognized as the name of a cmdlet, function, script file, or operable program.
```

(That text is the standard PowerShell message for a command that is not visible; it was **not recorded** from a JEA session on the authoring machine. The lab shows what it looks like on APP01.)

**Design rules for roles.**

- **Allow the narrowest verb on the narrowest object.** Restricting `Restart-Service -Name` with `ValidateSet` limits *which* services. Leaving a restricted cmdlet without a parameter restriction (`Restart-Service` for everything) lets the role restart any service.
- **Beware of commands that can run other commands or write anywhere**: `Invoke-Expression`, `Start-Process`, `Set-Content`, `Add-Content`, `Out-File`, `New-PSDrive`, `Import-Module`, and external programs like `cmd.exe` or `powershell.exe`. A role containing one of them is not constrained any more. Wrapping an operation in a small **function** you write (`VisibleFunctions`) with a fixed behaviour is safer than exposing a general cmdlet.
- **Audit what a user can actually do:** `Get-PSSessionCapability -ConfigurationName BrewHelpDesk -Username BREWBASE\alex` lists the commands available to that user. Run it after every role change.
- **Transcripts record everything**, so protect the folder: only administrators and the auditing system should read it. Transcripts can contain data that the user saw.
- **JEA is for administrative tasks, not for confining an attacker who is already local administrator.** It reduces what a legitimate but over-privileged account can do.

## 5. Architecture and working principles

### 5.1 The remoting and JEA flow

```mermaid
%% C07-D06 WinRM remoting and JEA session flow
%% Used in: C07-L14. Alt text: A client connects to the WinRM service on a server over HTTP 5985 or HTTPS 5986, authenticates with Kerberos or NTLM, and picks a session configuration. For a normal endpoint the commands run as the caller; for a JEA endpoint the help-desk user is mapped to a role, the session is constrained to the allowed commands, and the work runs under a temporary virtual account while a transcript is written.
sequenceDiagram
    autonumber
    participant C as Client (HelpDesk user)
    participant W as WinRM service on APP01
    participant A as Authentication (Kerberos / NTLM)
    participant S as Session configuration BrewHelpDesk
    participant V as Constrained runspace (virtual account)
    participant T as Transcript folder
    C->>W: Connect on 5985 (HTTP) or 5986 (HTTPS), ask for BrewHelpDesk
    W->>A: Validate the caller
    A-->>W: Identity BREWBASE\alex
    W->>S: Is this identity allowed to connect?
    S-->>W: Yes, group HelpDesk maps to role BrewHelpDesk
    W->>V: Start a constrained session as a virtual account
    V->>T: Start transcript
    C->>V: Restart-Service -Name BrewApi
    V-->>C: Allowed command runs, output returns
    C->>V: Get-Process
    V-->>C: Error: term is not recognised (not visible in this role)
    V->>T: Record both commands
```

*Figure C07-D06: one JEA session from connection to transcript.*

1. The client connects to the WinRM service on port 5985 or 5986 and names the endpoint (`-ConfigurationName BrewHelpDesk`).
2. WinRM hands the credentials to the authentication layer.
3. Kerberos or NTLM validates the caller.
4. WinRM asks the named session configuration whether this identity may connect.
5. The configuration looks up the caller's group in `RoleDefinitions` and finds the role.
6. WinRM starts a constrained runspace under a temporary virtual account.
7. The transcript starts.
8. The user runs `Restart-Service -Name BrewApi`, which the role allows.
9. The command runs with the virtual account's rights and returns output.
10. The user tries `Get-Process`, which is not in the role.
11. The session answers that the term is not recognised.
12. The transcript records both commands, allowed and refused.

**Alt text:** A client connects to WinRM, authenticates, and picks a session configuration. For a JEA endpoint the help-desk user is mapped to a role, the session is constrained to the allowed commands and runs under a temporary virtual account, and a transcript records every command.

### 5.2 Principles

- **Authorisation is separate from authentication.** Kerberos says who you are; the endpoint's permissions and the role say what you may do.
- **The endpoint is the unit of trust.** The default endpoint is "administrator can do anything"; each JEA endpoint is a purpose-built, auditable door.
- **Remote results are data, not live objects.** Design remote code to return what the caller needs.
- **Fail visibly.** Use `try`/`catch` and `-ErrorAction Stop` inside blocks, and check each computer's result, because some targets fail while others succeed.
- **Least privilege has two halves:** who may connect (group on the endpoint) and what they may do (the role).

## 6. Real-world engineering examples

**Scenario A: the stale service sweep.** The on-call engineer checks 30 servers with one `Invoke-Command -ComputerName $servers -ThrottleLimit 16`, grouping output by `PSComputerName`. Two servers are unreachable; the engineer sees two `PSRemotingTransportException` lines, investigates those two separately and continues. With RDP this is 30 logins.

**Scenario B: the help desk.** Today help-desk staff are domain admins "to restart a service". After JEA, the `BREWBASE\HelpDesk` group connects to `BrewHelpDesk`, can restart only `BrewApi` and `BrewWorker`, and cannot browse the file system, read other services or start a shell. A transcript shows who restarted what and when. The security team removes the help desk from the admin groups.

**Scenario C: the workgroup build agent.** A build host is not domain joined. The team sets up an HTTPS listener with a certificate from the internal CA and connects with `-UseSSL`; no TrustedHosts entry is needed, and the client verifies the server certificate. The earlier `TrustedHosts = *` entry on the engineers' laptops is removed.

**Scenario D: the double hop.** A script run through remoting copies a release from `FILE01` to `APP01` and fails with "Access is denied". The team first tries CredSSP, then replaces it with a push: the script runs from the jump box and copies *to* `APP01` with `Copy-Item -ToSession`, so there is no second hop.

## 7. Technical demonstration

Everything that needs two machines, elevation or the domain is shown as **commands with illustrative output, not recorded**. Recorded runs were limited to what Windows PowerShell 5.1 could do non-elevated on the authoring machine.

### 7.1 Recorded: the checks you can make anywhere

```powershell
Get-Service WinRM | Select-Object Status, StartType
Test-WSMan localhost
```

```text
 Status StartType
 ------ ---------
Running Automatic
```

followed by the `Test-WSMan` identity block shown in 4.1. And the refused local connection (4.1) which proves the difference between "the service works" and "my account is authorised".

### 7.2 Recorded: generating and validating the JEA files

```powershell
New-PSRoleCapabilityFile -Path .\HelpDesk.psrc -VisibleCmdlets 'Get-Service' `
    -VisibleExternalCommands 'C:\Windows\System32\whoami.exe'
New-PSSessionConfigurationFile -Path .\HelpDesk.pssc -SessionType RestrictedRemoteServer -RunAsVirtualAccount `
    -TranscriptDirectory C:\ProgramData\JEATranscripts `
    -RoleDefinitions @{ 'BREWBASE\HelpDesk' = @{ RoleCapabilities = 'HelpDesk' } }
Test-PSSessionConfigurationFile .\HelpDesk.pssc
```

```text
True
```

The generated `.pssc` contained (comments removed):

```text
@{
SchemaVersion = '2.0.0.0'
GUID = '16b69c0c-a59d-4bf9-9ef3-1e7f11be381d'
Author = 'Brewbase Ops'
SessionType = 'RestrictedRemoteServer'
TranscriptDirectory = 'C:\ProgramData\JEATranscripts'
RunAsVirtualAccount = $true
RoleDefinitions = @{
    'BREWBASE\HelpDesk' = @{
        'RoleCapabilities' = 'HelpDesk' } }
}
```

Note that `Test-PSSessionConfigurationFile` checks the **syntax and schema of the file**; it does not check that the role `HelpDesk` exists on the target or that the group exists. Those errors appear only at connection time.

### 7.3 Not recorded: fan-out, sessions, JEA on APP01

From the client, in the C03 domain, with the VMs running:

```powershell
$servers = 'APP01', 'BUILD01'
Invoke-Command -ComputerName $servers -ScriptBlock {
    [pscustomobject]@{
        Host   = $env:COMPUTERNAME
        OS     = (Get-CimInstance Win32_OperatingSystem).Caption
        Uptime = [math]::Round(((Get-Date) - (Get-CimInstance Win32_OperatingSystem).LastBootUpTime).TotalHours, 1)
    }
} | Select-Object PSComputerName, OS, Uptime | Sort-Object PSComputerName | Format-Table -AutoSize
```

Expected: one row per server with `PSComputerName`, OS caption and uptime hours. Then registering and testing JEA on APP01 is the lab.

## 8. Hands-on lab

**C07-LAB14: A help-desk endpoint that can only restart Brewbase services.** Tier `local-vm`, free, about 150 minutes.

You will:

1. Check WinRM on `APP01` and the client (`Test-WSMan APP01`, `Enable-PSRemoting`).
2. Fan out an inventory command from the client to all lab servers.
3. Create a persistent session, copy a config file to `APP01` and back.
4. Register the `BrewHelpDesk` JEA endpoint on `APP01` with the provided files and script.
5. As a member of `BREWBASE\HelpDesk`, connect to the endpoint, restart `BrewApi`, and prove that `Get-Process`, `Get-Service` for another service, and `Set-Content` are refused.
6. Show the transcript files written under `C:\ProgramData\JEAConfiguration\Transcripts`.

**Automation level: manual.** It needs the two Windows Server VMs, the domain, elevation and WinRM, none of which exist on a CI runner or the authoring machine. Step 4's files were generated and syntax-validated on Windows PowerShell 5.1; nothing else was run. See [LAB14](../labs/LAB14_A_Help_Desk_Endpoint_That_Can_Only_Restart_Brewbase_Services/README.md).

## 9. Common mistakes and troubleshooting

| Symptom | Cause | Fix |
|---|---|---|
| `Access is denied` connecting to a server | Account is not in the endpoint's allowed group (default: local Administrators), or the session is not elevated for localhost | Check group membership; for JEA, check the group in `RoleDefinitions` and `Get-PSSessionConfiguration` permissions |
| `WinRM cannot process the request... Kerberos authentication... the destination is an IP address` | Used an IP address; Kerberos needs a name | Use the host name, or HTTPS, or add the name to TrustedHosts (lab only) |
| `The WinRM client cannot process the request... TrustedHosts` | Non-domain target with NTLM and no TrustedHosts | Use an HTTPS listener, or `Set-Item WSMan:\localhost\Client\TrustedHosts` with the specific name |
| `Connecting to remote server X failed ... the specified computer name is valid, but cannot be reached` / timeout | Firewall blocking 5985/5986, service stopped, wrong name | `Test-NetConnection X -Port 5985`; `Test-WSMan X`; on the target `Get-Service WinRM`, `Enable-PSRemoting` |
| `WinRM firewall exception will not work since one of the network connection types on this machine is set to Public` | `Enable-PSRemoting` on a Public network profile | Change the profile to Private/Domain, or `-SkipNetworkProfileCheck` knowingly |
| Variable is empty in a script block | Local variable used remotely | `$using:name` or `-ArgumentList` |
| `Method invocation failed` on a returned object | Deserialized object has no methods | Call the method inside the block |
| Second hop `Access is denied` | Double-hop | 4.5: avoid it, RBKCD, or pass a credential |
| JEA: a command that should be allowed is "not recognized" | Role not mapped (group name wrong), role file not in a module's `RoleCapabilities` folder, or typo in the name | `Get-PSSessionCapability`, `Get-PSSessionConfiguration`; check module path and exact role name |
| JEA: user connects but "Access is denied" at the endpoint | User not in any group in `RoleDefinitions`, or endpoint permission (`Set-PSSessionConfiguration -ShowSecurityDescriptorUI`) missing | Add the group, or grant execute (invoke) permission to it |
| `Register-PSSessionConfiguration` asks to restart WinRM, connections drop | Registration restarts the WinRM service | Do it in a maintenance window; for a remote registration use the session carefully |

**Debugging approach.** (1) Reachability: `Test-NetConnection APP01 -Port 5985`. (2) Service and listener: `Test-WSMan APP01`. (3) Authorisation: does the account belong to the right group, is the shell elevated? (4) Authentication: name vs IP, domain vs workgroup, TrustedHosts. (5) Endpoint: `Get-PSSessionConfiguration` on the target. (6) Event logs: *Windows Remote Management* and *PowerShell* operational logs. Change one thing at a time.

## 10. Best practices

- **Remote by name, with Kerberos, in a domain.** Avoid IP addresses and TrustedHosts.
- **Prefer HTTPS listeners for workgroup or cross-boundary connections**, with certificates from a CA you control.
- **Never leave TrustedHosts as `*`.** Clean up after labs.
- **Avoid CredSSP.** Redesign to avoid the second hop or use RBKCD.
- **Use `-ThrottleLimit` deliberately** and handle per-computer failures; never assume all targets answered.
- **Do the work inside the block and return small, typed data.** Do not try to use methods on returned objects.
- **Always remove sessions** (`try`/`finally`).
- **Use JEA for delegated tasks**: groups not people, narrow roles, parameter restrictions, functions over raw cmdlets, virtual accounts, transcripts that someone reads.
- **Review roles after every change** with `Get-PSSessionCapability`, and version the `.pssc`/`.psrc` files in source control.
- **Log and alert** on use of administrative endpoints.
- **Secrets**: do not put passwords in scripts for `-Credential` (C07-L11).

## 11. Knowledge check

Answers are in `exercises/L14_answers.md`.

1. **Multiple choice.** Which ports do WinRM HTTP and HTTPS listeners use by default?
   a) 80 and 443  b) 5985 and 5986  c) 22 and 2222  d) 3389 and 5985
2. **Multiple choice.** What property tells you which computer produced each object returned by `Invoke-Command -ComputerName $servers`?
   a) `Source`  b) `Host`  c) `PSComputerName`  d) `MachineName`
3. **Conceptual.** Why do objects returned from a remote session lack methods, and what should you do if you need to stop a remote service?
4. **Scenario.** `Invoke-Command -ComputerName 10.0.0.12 -ScriptBlock {...}` fails in a domain where connecting by name works. Explain why and give two fixes.
5. **Conceptual.** Explain the double-hop problem and give two solutions, one of which is better than CredSSP. Why is CredSSP discouraged?
6. **Scenario.** A teammate sets `TrustedHosts` to `*` "to make remoting work". State the risk and what you would do instead.
7. **Practical.** Write the commands to create a persistent session to `APP01`, copy `.\brewapi.json` to `C:\Brewbase\config\` over it, run `Restart-Service BrewApi` inside it, and clean up.
8. **Scenario.** A JEA role exposes `Restart-Service` without a parameter restriction and `Set-Content`. Explain why this role is not "just enough" and how you would fix it.
9. **Conceptual.** What do the three JEA ideas (constrained endpoint, role, virtual account) each contribute to least privilege?
10. **Practical.** The help-desk user connects to the JEA endpoint and cannot run `Restart-Service -Name BrewApi`. List four checks in order.

## 12. Practical assignment

**Delegate service restarts without admin rights.** Produce, for the Brewbase lab domain:

1. `BrewHelpDesk.psrc` allowing `Restart-Service` and `Get-Service` for `BrewApi` and `BrewWorker` only, plus a function `Get-BrewServiceStatus` that returns name and status for those two services.
2. `BrewHelpDesk.pssc` with a virtual account, a transcript directory and `BREWBASE\HelpDesk` mapped to the role.
3. `Register-BrewJea.ps1` that installs the role module, validates and registers the endpoint, and prints the registered permissions.
4. `EVIDENCE.md` (at least 150 words) with the real output from `APP01`: a restart that works, three refused commands, the transcript file name and a short statement of what you would still worry about (for example `Get-Service` without `-Name`, the transcript folder permissions, the group membership process).

**Acceptance criteria:** the files pass `Test-PSSessionConfigurationFile` and `Import-PowerShellDataFile`; on `APP01` a `HelpDesk` member can restart `BrewApi`; `Get-Process`, `Set-Content` and `Restart-Service -Name Spooler` are refused; a transcript exists for the session; `EVIDENCE.md` discusses at least two residual risks. Hints: `exercises/L14_hints.md`. Solution: `exercises/L14_solution.md`.

## 13. Lesson summary

- WinRM (WS-Management) carries PowerShell remoting on **5985 (HTTP)** and **5986 (HTTPS)**; `Enable-PSRemoting` (elevated) turns it on, and `Test-WSMan` checks it.
- `Invoke-Command` fans out in parallel (`-ThrottleLimit`, `-AsJob`), results carry `PSComputerName` and are **deserialized** snapshots. Use `$using:` to pass local values.
- Sessions (`New-PSSession`, `Enter-PSSession`) persist state; `Copy-Item -ToSession/-FromSession` moves files; `Import-PSSession` brings remote commands local.
- Kerberos (by name, in a domain) is the default and best; NTLM needs TrustedHosts outside a domain and lacks server verification; HTTPS with certificates fixes that; CredSSP is discouraged.
- The double hop is solved by avoiding it, by resource-based constrained delegation, or by passing a credential, not by CredSSP.
- JEA = constrained endpoint + role capability + virtual account + transcripts; narrow parameter values, avoid exposing commands that can run arbitrary code, and audit with `Get-PSSessionCapability`.

**Next:** C07-L15 uses SSH instead of WinRM so one PowerShell session can reach both Windows and Linux machines.

## 14. Further learning

- PowerShell documentation (Microsoft): the remoting overview, about_Remote_Troubleshooting and the JEA pages. https://learn.microsoft.com/en-us/powershell/
- Windows Server documentation (Microsoft): WinRM, Kerberos delegation and group-managed service accounts. https://learn.microsoft.com/en-us/windows-server/
- Under the Wire (free PowerShell wargame): practise remoting-adjacent skills in a safe, themed environment. https://underthewire.tech/
