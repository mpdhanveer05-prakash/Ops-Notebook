---
id: C07-L15
course: C07
module: C07-M5
title: Remoting over SSH across Windows and Linux
level: intermediate
type: hands-on
estimated_minutes: 150
prerequisites: [C07-L14]
environment: local-vm
cost: "Free. No accounts and no paid services."
tools: ["PowerShell 7 current LTS on the client and on every target (not installed on the authoring machine, so nothing in this lesson that needs it was executed)", "OpenSSH client and server (authoring machine: OpenSSH_for_Windows_9.5p2, LibreSSL 3.8.2; client only)", "Ubuntu Server 24.04 VM and a Windows Server 2025 VM"]
diagrams: []
labs: [C07-LAB15]
deprecations: []
status: draft
last_reviewed: 2026-11-16
validated_on: null
---

# Remoting over SSH across Windows and Linux

## 1. Lesson introduction

Last lesson you ran commands on Windows servers over WinRM. Brewbase also runs Linux: the `orders-api` host, the build agents, the log collectors. WinRM does not exist on Linux, so for those machines you would use SSH from a shell, and for the Windows ones you would use PowerShell remoting, and the two toolsets never meet. A single report "which machines are up, how long, which OS" needs two scripts, two credential stories and two ways of reading errors.

PowerShell 7 added **remoting over SSH**: the same `Invoke-Command`, `New-PSSession` and `Enter-PSSession` you already know, but carried by the SSH protocol, so one session can reach Windows and Linux (and macOS) alike. It authenticates with SSH keys, which suit automation, and it needs only port 22. This lesson sets up the PowerShell subsystem in OpenSSH on both platforms, runs a mixed fan-out, compares SSH and WinRM so you can choose between them, and teaches the diagnosis order for failed connections, because "remoting worked yesterday" is the call you will receive most often.

**The problem this lesson solves:** a mixed Windows and Linux estate needs one remoting approach with one credential model, and when it breaks you need a method to find which of several layers failed.

## 2. Prerequisites

- C07-L14 (WinRM remoting, sessions, `PSComputerName`) and C07-L01 (installing PowerShell 7 on Windows and Ubuntu).
- C04-L16, the SSH refresher: public-key authentication, the `known_hosts` file, host keys, port 22. A short recap is in 4.2.
- A Windows Server VM and the Ubuntu Server VM from earlier labs, both with PowerShell 7.

**Self-check:**
1. What is the difference between a public key and a private key, and which one goes on the server?
2. What does the `known_hosts` file protect you from?
3. Name the file in which an OpenSSH server on Linux lists the public keys allowed to log in as a user.

## 3. Learning objectives

After this lesson you will be able to:

1. **Configure** OpenSSH on Windows and Linux to host the PowerShell subsystem.
2. **Run** commands on mixed Windows and Linux machines from one session with `-HostName` and key authentication.
3. **Compare** SSH and WinRM remoting and choose one for a scenario.
4. **Diagnose** failed remoting connections from error messages and service and firewall state.

## 4. Conceptual explanation

### 4.1 How PowerShell remoting rides on SSH

With WinRM, the PowerShell client talks WS-Management to the WinRM service. With SSH remoting the client starts the system `ssh` program, which connects to `sshd` on the target and asks for a **subsystem** called `powershell`. A subsystem is a named program that `sshd` is configured to launch for a request. For `powershell` that program is `pwsh -sshs`, PowerShell 7 started in "SSH server mode", which speaks the PowerShell remoting protocol over the SSH channel.

```text
Client:  pwsh --> ssh --(TCP 22, encrypted)--> sshd --> Subsystem "powershell" --> pwsh -sshs  (the remote runspace)
```

Requirements, for **both** client and target:

- **PowerShell 7 or later.** Windows PowerShell 5.1 cannot use SSH remoting as client or target.
- An OpenSSH **client** (`ssh`) on the machine you work from and an OpenSSH **server** (`sshd`) on every target.
- A `Subsystem powershell` line in the server's `sshd_config`.
- A way to authenticate: keys (best) or passwords (prompted interactively).

Cmdlets and parameters reuse the same verbs. The difference is that you name a **host and user** instead of a computer name:

```powershell
New-PSSession -HostName ubu1 -UserName brew -KeyFilePath ~/.ssh/id_ed25519
Invoke-Command -HostName ubu1 -UserName brew -KeyFilePath ~/.ssh/id_ed25519 -ScriptBlock { uname -a }
Enter-PSSession -HostName win1 -UserName Administrator -KeyFilePath ~/.ssh/id_ed25519
```

`-HostName` selects SSH automatically; the `-SSHTransport` switch exists to force the SSH parameter set when a command could be read either way. `-Port` selects a non-standard port. `-KeyFilePath` names the **private** key. Over SSH there is no `-Credential` with a stored password: authentication is by key, or by a password that ssh prompts for.

### 4.2 SSH refresher (from C04-L16)

- **Host key**: each server has a key pair identifying it. The first time you connect, `ssh` shows its fingerprint and stores it in `known_hosts`. If it changes later you get a loud warning (`REMOTE HOST IDENTIFICATION HAS CHANGED`), which protects against impersonation, and which also appears innocently when you rebuild a VM with the same name. Fix by removing the old entry (`ssh-keygen -R ubu1`) *after* you are sure the change is expected.
- **User key pair**: you create one with `ssh-keygen`; the **private** key stays on the client, the **public** key is listed on the server for the account.
- **Authorised keys**: on Linux `~/.ssh/authorized_keys` for the target user; permissions matter (`~/.ssh` mode 700, the file 600) or `sshd` ignores the key.
- **Port 22** (TCP). A firewall in between must allow it.

On the authoring machine, which has the OpenSSH client but no PowerShell 7, these were recorded:

```powershell
ssh -V
ssh-keygen -t ed25519 -N '""' -C brewops-lab -f $env:TEMP\id_lab
ssh-keygen -lf $env:TEMP\id_lab.pub
```

```text
OpenSSH_for_Windows_9.5p2, LibreSSL 3.8.2
Generating public/private ed25519 key pair.
Your identification has been saved in C:\...\id_lab
Your public key has been saved in C:\...\id_lab.pub
256 SHA256:YZ/OoIEozHQwURfiLqTzw5y2uvIXMBhKceBvf7y2cqc brewops-lab (ED25519)
```

`-N '""'` set an empty passphrase for this throwaway lab key. **For real keys use a passphrase and an agent** (4.4). The line beginning `256 SHA256:` is the key's fingerprint, the short identifier you compare when someone asks "is this the same key?". The key was created in a temporary folder and deleted; do not reuse lab keys.

### 4.3 Configuring the PowerShell subsystem

**On Linux (Ubuntu 24.04), as root or with `sudo`:**

1. Install and enable the server: `sudo apt install -y openssh-server` (usually present), `sudo systemctl enable --now ssh`.
2. Install PowerShell 7 (C07-L01) and find its path: `command -v pwsh` (commonly `/usr/bin/pwsh`).
3. Add this line to `/etc/ssh/sshd_config` (or a file in `/etc/ssh/sshd_config.d/`; check your distribution's include rules):

   ```text
   Subsystem powershell /usr/bin/pwsh -sshs -NoLogo -NoProfile
   ```

4. Enable key authentication if it is off: `PubkeyAuthentication yes`.
5. Test the file and restart: `sudo sshd -t && sudo systemctl restart ssh`.

**On Windows Server 2025:**

1. Install the OpenSSH server (an optional Windows feature): `Add-WindowsCapability -Online -Name OpenSSH.Server~~~~0.0.1.0`. Start and enable: `Start-Service sshd; Set-Service sshd -StartupType Automatic`. The feature creates a firewall rule for port 22 (`OpenSSH-Server-In-TCP`); verify with `Get-NetFirewallRule -Name *OpenSSH*`.
2. In `C:\ProgramData\ssh\sshd_config` add (note the **short 8.3 path**, because the subsystem command does not tolerate spaces):

   ```text
   Subsystem powershell c:/progra~1/powershell/7/pwsh.exe -sshs -NoLogo -NoProfile
   ```

3. Optional: make PowerShell the default shell for SSH logins, so `ssh win1` opens `pwsh` instead of `cmd`:

   ```powershell
   New-ItemProperty -Path HKLM:\SOFTWARE\OpenSSH -Name DefaultShell -Value 'C:\Program Files\PowerShell\7\pwsh.exe' -PropertyType String -Force
   ```

4. Restart: `Restart-Service sshd`.
5. **Keys for administrators.** If the target account is a member of **Administrators**, OpenSSH on Windows ignores `~\.ssh\authorized_keys` and reads `C:\ProgramData\ssh\administrators_authorized_keys` instead, and that file must be writable only by SYSTEM and Administrators:

   ```powershell
   icacls C:\ProgramData\ssh\administrators_authorized_keys /inheritance:r /grant "SYSTEM:F" /grant "BUILTIN\Administrators:F"
   ```

   Non-administrator accounts use `C:\Users\<name>\.ssh\authorized_keys`. This difference is the single most common reason that "my key works on Linux and not on Windows".

(The two blocks above were **not executed**; the authoring machine had neither an SSH server nor PowerShell 7. They follow the documented procedure and must be validated in the lab.)

### 4.4 Key authentication and `ssh-agent` on Windows

Create a key on the client, copy the **public** half to each target, and keep the private half on the client:

```powershell
ssh-keygen -t ed25519 -C brewops-admin             # asks for a passphrase: set one
type $env:USERPROFILE\.ssh\id_ed25519.pub | ssh brew@ubu1 "cat >> ~/.ssh/authorized_keys"
```

(On Linux clients use `ssh-copy-id brew@ubu1`.) With a passphrase, you do not want to type it for every connection, so use an **agent**, a process that holds the unlocked key in memory for your session. On Windows the **ssh-agent** service ships disabled: the authoring machine showed `ssh-agent  Stopped  Disabled`. Enable it once (elevated), then add your key:

```powershell
Set-Service ssh-agent -StartupType Manual
Start-Service ssh-agent
ssh-add $env:USERPROFILE\.ssh\id_ed25519
ssh-add -l
```

Use `-KeyFilePath` or rely on the agent; both work with PowerShell remoting. For **unattended** jobs the private key must be readable by the job's account without a passphrase, which puts the same trade-offs on the table as in C07-L11: restrict the file's permissions (`icacls` on Windows, mode 600 on Linux), use a dedicated account and a dedicated, narrowly authorised key, and prefer a secret store or short-lived certificate where you can.

### 4.5 Mixed fan-out and platform differences

To reach several machines with different users in one command use `-SSHConnection`, an array of hashtables:

```powershell
$targets = @(
    @{ HostName = 'ubu1'; UserName = 'brew';          KeyFilePath = "$HOME/.ssh/id_ed25519" }
    @{ HostName = 'win1'; UserName = 'Administrator'; KeyFilePath = "$HOME/.ssh/id_ed25519" }
)
Invoke-Command -SSHConnection $targets -ScriptBlock {
    [pscustomobject]@{
        Host      = [Environment]::MachineName
        OS        = [System.Runtime.InteropServices.RuntimeInformation]::OSDescription
        PSVersion = $PSVersionTable.PSVersion.ToString()
    }
} | Select-Object PSComputerName, Host, OS, PSVersion
```

The same `PSComputerName` and deserialization rules from C07-L14 apply. The new problem is **platform differences** in what the remote code can do. Inside the block, the remote platform decides:

| Need | Windows target | Linux target | Portable choice |
|---|---|---|---|
| OS description | `Get-CimInstance Win32_OperatingSystem` | `/etc/os-release` | `[RuntimeInformation]::OSDescription` |
| Host name | `$env:COMPUTERNAME` | `$env:HOSTNAME` (may be empty) | `[Environment]::MachineName` |
| Uptime | `Get-CimInstance Win32_OperatingSystem` (`LastBootUpTime`) | `/proc/uptime` | Branch on `$IsWindows` |
| Services | `Get-Service` | `systemctl` | Wrapper function per platform |
| Paths | `C:\...` | `/var/...` | `Join-Path`, `[IO.Path]` |

Inside a remote block running on PowerShell 7, `$IsWindows` and `$IsLinux` exist, so you can branch. Careful: a WinRM session to the default `Microsoft.PowerShell` endpoint runs **Windows PowerShell 5.1**, where those variables do not exist, so test `$IsLinux` and treat "not Linux" as Windows (or connect to the `PowerShell.7` endpoint). Return the same object *shape* from both branches (same property names and units), so the combined result sorts and exports cleanly.

### 4.6 SSH or WinRM?

| Question | WinRM | SSH |
|---|---|---|
| Platforms | Windows (target); client on Windows and PowerShell 7 elsewhere | Windows, Linux, macOS, as target and client |
| PowerShell version | Windows PowerShell 5.1 and 7 | **PowerShell 7 only** |
| Port | 5985 / 5986 | 22 |
| Authentication | Kerberos (domain), NTLM, certificates, CredSSP | Keys (or password) |
| Single sign-on in a domain | Yes (Kerberos) | Not by default |
| Delegated administration (JEA) | **Yes** | No JEA endpoints over SSH |
| Firewall and network | Dedicated ports, often managed centrally | Port 22 usually already open |
| Reconnect and disconnected sessions | Supported | Not supported |
| Credential story | Group Policy, domain accounts | Key distribution and rotation |
| Best for | Domain-joined Windows fleets, JEA, 5.1-era scripts | Mixed estates, Linux hosts, workgroup or cloud machines, CI agents |

A rule of thumb: **domain-joined Windows with JEA or Windows PowerShell 5.1 modules: WinRM. Anything with Linux, or machines outside the domain: SSH.** In a mixed estate it is normal to use both, one script with a connection-builder function that picks the transport per host.

## 5. Architecture and working principles

### 5.1 The layers a remoting connection crosses

A failed connection is easiest to diagnose if you think in layers and test them from the bottom up. Each layer can fail with its own recognisable symptom:

| Layer | Question | Test | Typical failure text |
|---|---|---|---|
| 1. Name | Does the name resolve? | `Resolve-DnsName ubu1` | `ssh: Could not resolve hostname ...` |
| 2. Network and firewall | Can I reach the port? | `Test-NetConnection ubu1 -Port 22` (or 5985) | `Connection timed out` (blocked or no route); `Connection refused` (reachable, nothing listening) |
| 3. Service | Is the server process running? | `Get-Service sshd` / `systemctl status ssh` / `Get-Service WinRM` | refused connection |
| 4. Host identity | Do I trust the server? | `known_hosts`, TrustedHosts, certificate | `REMOTE HOST IDENTIFICATION HAS CHANGED`; WinRM TrustedHosts error |
| 5. Authentication | Does the server accept my proof? | `ssh -v`, key path, permissions | `Permission denied (publickey)`; `Access is denied` |
| 6. Authorisation | May this account use this endpoint? | group membership, `AllowUsers`, endpoint permissions | `Access is denied` after authenticating |
| 7. Endpoint or subsystem | Does the PowerShell endpoint exist? | `Subsystem powershell` line, `Get-PSSessionConfiguration` | `subsystem request failed on channel 0`; WinRM "cannot find the session configuration" |
| 8. Shell and profile | Does anything the server prints break the protocol? | default shell, profile output | session closes immediately; garbage before the protocol starts |

Recorded on the authoring machine (Windows 11, OpenSSH client only):

```text
ssh: Could not resolve hostname nosuchhost.invalid: No such host is known.
ssh: connect to host 192.0.2.1 port 22: Connection timed out
```

The first is layer 1 (192.0.2.1 is in a documentation address block that is never routed, so the second is a clean example of layer 2). A connection to a reachable host with no `sshd` running prints `connect to host X port 22: Connection refused` instead; the difference between *timed out* and *refused* is useful: timed out means packets vanish (firewall, wrong network, host down), refused means the host answered "nothing here".

### 5.2 Why bottom-up works

Every lower layer can hide a higher one. A stopped WinRM service (layer 3) and a blocked firewall (layer 2) can both end with "cannot connect", but the fixes differ, and testing with `Test-NetConnection` first tells them apart. Do not edit `sshd_config` when the real fault is a firewall rule. Change **one thing at a time** and retest the same command.

### 5.3 What the PowerShell client does under the hood

`New-PSSession -HostName ubu1 -UserName brew -KeyFilePath k` launches roughly `ssh -i k -l brew ubu1 -s powershell`. That means you can test the transport **without PowerShell**: run `ssh -i k brew@ubu1` in a normal shell. If a plain `ssh` login works but `New-PSSession` fails with a subsystem error, the problem is the subsystem line (layer 7), not the network or keys. If `ssh` itself fails, fix that first.

## 6. Real-world engineering examples

**Scenario A: one report for the whole estate.** The Brewbase platform team's nightly report lists uptime and OS for the Windows build host and three Linux hosts. It uses `Invoke-Command -SSHConnection` with a key held by a CI service account. Each remote block returns the same four properties from both platforms. One script replaced two (a PowerShell one and a Bash one) and one set of tests.

**Scenario B: the workgroup box.** A Windows host in a perimeter network is not domain joined, so Kerberos and WinRM-by-name are not available, and the security team does not want a TrustedHosts entry. The team enables OpenSSH, restricts access to a single key, and manages it with SSH remoting. Delegated restart rights (JEA) are not possible over SSH, so the help-desk case stays on the domain-joined servers with WinRM.

**Scenario C: "it worked yesterday".** After a patch weekend, SSH remoting to three Linux servers fails with `subsystem request failed on channel 0`. The `sshd_config` was replaced by the vendor's default file during an upgrade, so the `Subsystem powershell` line is gone. A configuration-management run restores it; the lasting fix is to put the line in a drop-in file under `/etc/ssh/sshd_config.d/` and to add a post-patch check that runs a one-line remoting test on every host.

**Scenario D: the key that works on Linux only.** A new Windows target accepts `ssh` with the key from the user's laptop for a standard account but rejects the same approach for the local administrator. The administrator's key must be in `C:\ProgramData\ssh\administrators_authorized_keys` with restricted permissions (4.3); the engineer had put it in the user's own `.ssh` folder, which `sshd` ignores for administrators.

## 7. Technical demonstration

PowerShell 7, an SSH server and the VMs were not available on the authoring machine. What follows is a **plan with illustrative output**, except where marked recorded.

### 7.1 Confirm the transport first (recorded parts and plan)

Recorded on the authoring machine:

```powershell
Get-Service ssh-agent | Select-Object Name, Status, StartType
Get-Command ssh, ssh-keygen, ssh-agent | Select-Object Name, Source
```

```text
Name       Status StartType
----       ------ ---------
ssh-agent Stopped  Disabled

Name           Source
----           ------
ssh.exe        C:\WINDOWS\System32\OpenSSH\ssh.exe
ssh-keygen.exe C:\WINDOWS\System32\OpenSSH\ssh-keygen.exe
ssh-agent.exe  C:\WINDOWS\System32\OpenSSH\ssh-agent.exe
```

(The same commands show `Get-Service sshd` returning nothing on this machine: no server installed.) Plan on the lab machines:

```bash
ssh -i ~/.ssh/id_ed25519 brew@ubu1 hostname
```

Expected: the Linux host name. Then the PowerShell subsystem test:

```powershell
$s = New-PSSession -HostName ubu1 -UserName brew -KeyFilePath ~/.ssh/id_ed25519
Invoke-Command -Session $s -ScriptBlock { $PSVersionTable.PSVersion.ToString(); $IsLinux }
Remove-PSSession $s
```

Expected: the PowerShell 7 version string and `True`.

### 7.2 Mixed fan-out (plan, illustrative output)

Using the `-SSHConnection` block from 4.5, saved as `Invoke-BrewInventory.ps1` in the lab:

```text
PSComputerName Host     OS                                    PSVersion
-------------- ----     --                                    ---------
ubu1           ubu1     Ubuntu 24.04.x LTS                    7.x.y
win1           WIN1     Microsoft Windows 10.0.26100          7.x.y
```

(Version numbers are placeholders: record the exact versions you install.) Note that the Windows row shows `Microsoft Windows 10.0...` even on Windows Server 2025, because the build number family still begins with 10.0.

### 7.3 Faults and what they look like (illustrative messages)

| Fault injected | Layer | What you will see |
|---|---|---|
| `Subsystem powershell` line removed from Linux `sshd_config` | 7 | `subsystem request failed on channel 0` and `The SSH client session has ended with error message` while plain `ssh` still logs in |
| WinRM stopped on the Windows target | 3 | `New-PSSession -ComputerName win1` fails with a "cannot connect... verify that the WinRM service is running" style message; `Test-WSMan win1` fails |
| Firewall rule blocking 5985 (or 22) | 2 | `Connection timed out` from `Test-NetConnection` and `ssh` |
| Authorised key removed | 5 | `Permission denied (publickey)` |

The exact wording varies by version; learn to read the layer, not to memorise the text. Use `ssh -v` (verbose; `-vvv` for more) to see which keys the client offers and why the server refuses them.

## 8. Hands-on lab

**C07-LAB15: Remoting worked yesterday.** Tier `local-vm`, free, about 150 minutes. This is a **broken-start** lab.

1. Configure SSH remoting to the Ubuntu VM and a Windows Server VM (4.3, 4.4).
2. Run `Invoke-BrewInventory.ps1` (Linux over SSH, Windows over WinRM, in one `Invoke-Command`) and see one row for each host.
3. Run the fault scripts: `break-linux.sh` on the Ubuntu VM and `break-windows.ps1` on the Windows VM. Together they remove the Linux subsystem line, empty the Linux authorised keys, stop and disable WinRM on Windows and add a firewall rule blocking port 5985.
4. From the client, rerun the inventory and diagnose each failure bottom-up (5.1). Write each finding into `FINDINGS.md` as layer, evidence (command and output), fix.
5. Fix all four faults and rerun the inventory until both rows return.
6. Clean up with `restore.ps1` and by removing your test keys.

**Automation level: manual.** The lab needs PowerShell 7, two VMs, elevation and the ability to break and repair services, so it cannot run in CI or on the authoring machine. The fault and inventory scripts were syntax-checked only (Bash `-n`, PowerShell parser). See [LAB15](../labs/LAB15_Remoting_Worked_Yesterday/README.md).

## 9. Common mistakes and troubleshooting

| Symptom | Layer and cause | Fix |
|---|---|---|
| `Could not resolve hostname` | 1: DNS or typo | Fix the name; test `Resolve-DnsName`; use an FQDN or hosts entry |
| `Connection timed out` | 2: firewall, wrong network, host down | `Test-NetConnection host -Port 22`; open the rule (`Get-NetFirewallRule`, `ufw status`) |
| `Connection refused` | 2/3: reachable but `sshd`/WinRM not listening | `systemctl status ssh` / `Get-Service sshd` / `Get-Service WinRM`; start and enable the service |
| `REMOTE HOST IDENTIFICATION HAS CHANGED` | 4: host key differs from `known_hosts` | If the rebuild is expected, `ssh-keygen -R host`; if not, **stop**: it may be an impersonation |
| `Permission denied (publickey)` | 5: key not offered or not authorised | `ssh -v`; correct `-KeyFilePath`; check the public key is in the right file with the right permissions (Linux 700/600; Windows administrators_authorized_keys ACL) |
| Works for a standard Windows user, fails for an administrator | 5: administrators use `administrators_authorized_keys` | Put the key there and fix the ACL |
| `subsystem request failed on channel 0` | 7: no `Subsystem powershell` line, wrong path or no PowerShell 7 on the target | Add the line (4.3), correct the `pwsh` path (`command -v pwsh`), restart `sshd` |
| Windows subsystem line present but still fails | 7: path with spaces | Use the 8.3 short path `c:/progra~1/powershell/7/pwsh.exe` |
| Session opens then closes immediately; strange characters | 8: default shell or profile prints output | `-NoProfile` in the subsystem line; use PowerShell or a plain shell as the SSH default shell; remove banners that print before the protocol |
| `Access is denied` over WinRM | 6: not a member of Administrators or the endpoint group | Group membership, endpoint permissions (L14) |
| WinRM to a workgroup host fails on TrustedHosts | 4: NTLM to unverified host | HTTPS listener, or TrustedHosts for named hosts only in a lab |
| Works from your laptop, not from the CI agent | 5/6: different user, key path or agent | Run `ssh -v` as the same account on the agent; key permissions; `known_hosts` for that account |
| Mixed fan-out returns an error for one platform only | Remote code is platform-specific | Branch on `$IsLinux`; use .NET APIs; return the same object shape |
| Windows PowerShell 5.1 cannot use `-HostName` | SSH remoting needs PowerShell 7 | Use `pwsh` as the client |

**Debugging approach.** Bottom-up (5.1). First prove the transport without PowerShell (`ssh -v user@host hostname`), then the subsystem (`New-PSSession -HostName ...`), then your script. Compare with a host that works: diff `sshd_config`, group membership, firewall rules. Keep the exact error text and the layer in your notes; "remoting is broken" is not a diagnosis.

## 10. Best practices

- **Choose by need, not habit**: WinRM + Kerberos for domain Windows (and JEA); SSH for Linux and mixed estates.
- **Keys over passwords.** Passphrase on interactive keys with `ssh-agent`; a dedicated key and account for automation, readable only by that account.
- **Least privilege on targets.** A non-administrator account for read-only checks; restrict what the key may do server-side (`command=` and `from=` restrictions in `authorized_keys`, `AllowUsers`, `Match` blocks) where possible.
- **Verify host keys.** Do not set `StrictHostKeyChecking no` in automation to "make it work"; distribute `known_hosts` entries instead.
- **Put the `Subsystem powershell` line in configuration management** (drop-in file) and add a post-patch remoting test.
- **Return the same shape from every platform** in a mixed fan-out, and test the remote block on both.
- **Do not leave test keys or lab fault rules behind**; remove lab keys and firewall rules.
- **Log connections** (`sshd` logs, Windows event logs) and review them.
- **Pin PowerShell versions** on targets so the subsystem path and behaviour stay stable.

## 11. Knowledge check

Answers are in `exercises/L15_answers.md`.

1. **Multiple choice.** Which is required for PowerShell remoting over SSH?
   a) Windows PowerShell 5.1 on both ends  b) PowerShell 7 on both ends and a `Subsystem powershell` line on the server  c) A domain  d) An open WinRM listener
2. **Multiple choice.** On Windows OpenSSH, where must the public key of a user who is a member of Administrators be placed?
   a) `~\.ssh\authorized_keys`  b) `C:\ProgramData\ssh\administrators_authorized_keys`  c) `C:\Windows\System32\config`  d) The registry
3. **Conceptual.** What does `New-PSSession -HostName ubu1 -UserName brew -KeyFilePath k` cause the client to do, and how can you test the SSH layer without PowerShell?
4. **Scenario.** Plain `ssh brew@ubu1` works, but `New-PSSession -HostName ubu1 ...` fails with `subsystem request failed on channel 0`. Name the layer, the likely cause, and the fix.
5. **Scenario.** Connections to a server print `Connection timed out` while connections to another print `Connection refused`. What does each tell you and what do you check next?
6. **Choose.** Pick SSH or WinRM and justify: (a) help-desk staff must restart only two services on domain-joined Windows servers; (b) nightly inventory of five Linux hosts and one Windows host from a CI agent; (c) an old script that depends on a Windows PowerShell 5.1-only module on domain servers.
7. **Practical.** Write the `Invoke-Command` call that fans out to `ubu1` (user `brew`) and `win1` (user `Administrator`) over SSH using one key, returning host name and OS description.
8. **Practical.** Windows PowerShell 5.1 does not define `$IsLinux`. Rewrite `if ($IsWindows) { A } else { B }` so it is safe in a remote block that may run on 5.1.
9. **Scenario.** After a vendor upgrade of OpenSSH on Linux, remoting fails everywhere. What file do you suspect and how would you make the fix durable?
10. **Conceptual.** Why is `StrictHostKeyChecking no` a poor way to fix a `known_hosts` warning in automation?

## 12. Practical assignment

**Diagnose and fix broken remoting.** After the fault scripts have run on the lab machines:

1. For each of the four faults, write in `FINDINGS.md`: the layer, the exact command you ran, its exact output, and the fix you applied.
2. Fix all four so that `Invoke-BrewInventory.ps1` returns one row for the Ubuntu VM and one for the Windows VM.
3. Add a `Test-BrewRemoting` function that, for each host in a list, reports each layer (name, port, SSH or WinRM handshake, PowerShell session) as `Pass`/`Fail` with the failing layer named, and returns objects (not text).
4. Write `CHOICE.md` (at least 120 words) arguing for SSH or WinRM for the Windows server in this estate, using three criteria from 4.6.

**Acceptance criteria:** the inventory shows both hosts; `FINDINGS.md` identifies the four faults by the correct layer and not by guesswork; `Test-BrewRemoting` returns structured results and names the failing layer for a deliberately unreachable host; `CHOICE.md` uses at least three criteria and notes what would change the answer. Hints: `exercises/L15_hints.md`. Solution: `exercises/L15_solution.md`.

## 13. Lesson summary

- SSH remoting runs the same PowerShell remoting cmdlets over `ssh`, using `-HostName`, `-UserName` and `-KeyFilePath`; it needs **PowerShell 7** on both ends and `Subsystem powershell ... pwsh -sshs` in `sshd_config`.
- On Windows, use the 8.3 path for the subsystem, remember `administrators_authorized_keys` for administrators, and enable `ssh-agent` (disabled by default).
- Mixed fan-out uses `-SSHConnection` (and sessions of either type) and needs remote code that handles platform differences and returns one object shape.
- Choose WinRM for domain Windows, JEA and 5.1-only modules; choose SSH for Linux, mixed and non-domain machines.
- Diagnose bottom-up: name, network, service, host identity, authentication, authorisation, subsystem or endpoint, shell. *Timed out* and *refused* mean different things.
- Test the SSH layer without PowerShell first; change one thing at a time.

**Next:** C07-L16 puts unattended automation on schedules with logging, locking and correct exit codes.

## 14. Further learning

- PowerShell documentation (Microsoft): the SSH remoting pages for PowerShell, and the OpenSSH for Windows pages. https://learn.microsoft.com/en-us/powershell/
- Windows Server documentation (Microsoft): installing and configuring OpenSSH Server on Windows Server. https://learn.microsoft.com/en-us/windows-server/
- PowerShell 101 (free online book): the basics behind the remote commands. https://learn.microsoft.com/en-us/powershell/scripting/learn/ps101/00-introduction
