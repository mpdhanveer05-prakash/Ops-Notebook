# C07-LAB15 Remoting worked yesterday

> Lesson: [C07-L15 Remoting over SSH across Windows and Linux](../../lessons/L15_Remoting_Over_SSH_Across_Windows_And_Linux.md) · Tier: `local-vm` · Cost: free · About 150 minutes · Status: draft · **Manual, broken-start lab**

## Objective

Configure remoting to an Ubuntu VM (SSH) and a Windows Server VM (WinRM, optionally SSH), run one inventory command across both, then repair a remoting setup that a fault script has broken in four places, diagnosing each fault from error messages and service and firewall state.

## Environment and cost

- Client: PowerShell 7 on Windows or Linux with an OpenSSH client.
- `ubu1`: Ubuntu Server 24.04 VM with `openssh-server` and PowerShell 7 (C07-L01). User `brew` with sudo.
- `win1`: Windows Server 2025 evaluation VM with PowerShell 7 and WinRM (a member of the C03 lab domain, or a workgroup host with a TrustedHosts entry).
- Free. **Nothing in this lab was run by the author.** Only `ssh -V`, `ssh-keygen`, two failing `ssh` calls and a syntax check of the scripts were done on a Windows 11 machine without PowerShell 7.

## Prerequisites

C07-L14, C07-L15 sections 4 to 7, an SSH key pair on the client (`ssh-keygen -t ed25519`).

## Tools and versions

PowerShell 7 current LTS (record your exact version); OpenSSH 9.x; files in `files/`: `Invoke-BrewInventory.ps1`, `break-linux.sh`, `break-windows.ps1`, `restore.ps1`.

## What you will build

```text
client                         ubu1 (SSH, port 22)            win1 (WinRM 5985 or SSH)
  Invoke-BrewInventory.ps1  -->  Subsystem powershell ... -->   WinRM listener
  FINDINGS.md                    authorized_keys                 firewall rules
```

## Steps

**Part 1: build it and prove it works.**

1. **Linux target.** On `ubu1`: `command -v pwsh`; add `Subsystem powershell /usr/bin/pwsh -sshs -NoLogo -NoProfile` (adjust the path) to `/etc/ssh/sshd_config`; `sudo sshd -t && sudo systemctl restart ssh`. From the client: `ssh-copy-id brew@ubu1`.
2. **Prove SSH works without PowerShell.** `ssh -i ~/.ssh/id_ed25519 brew@ubu1 hostname` should print `ubu1`.
3. **Prove the PowerShell subsystem.**

   ```powershell
   $s = New-PSSession -HostName ubu1 -UserName brew -KeyFilePath ~/.ssh/id_ed25519
   Invoke-Command $s { $PSVersionTable.PSVersion.ToString(); $IsLinux }
   Remove-PSSession $s
   ```

   Expected: your PowerShell 7 version and `True`.
4. **Windows target.** Confirm `Test-WSMan win1` answers (run `Enable-PSRemoting -Force` on `win1` if not). Optional SSH path: install OpenSSH Server and add the subsystem line from lesson 4.3.
5. **Run the inventory.**

   ```powershell
   pwsh ./files/Invoke-BrewInventory.ps1 -LinuxHost ubu1 -LinuxUser brew -WindowsHost win1 -WindowsUser Administrator -KeyFile ~/.ssh/id_ed25519
   ```

   Expected: a two-row table (`PSComputerName`, `Host`, `OS`, `PSVersion`, `UptimeHours`), one Linux row and one Windows row.

**Part 2: break it and diagnose.**

6. **Inject faults.** On `ubu1`: `bash files/break-linux.sh`. On `win1` (elevated): `.\files\break-windows.ps1`. Do **not** read the scripts first if you want the real exercise.
7. **Rerun the inventory.** It fails. For each failure, work bottom-up (lesson 5.1) and record in `FINDINGS.md`: layer, command, exact output, fix. There are four faults.
8. **Fix and retest one fault at a time** until the inventory shows both rows again.

## Validation

Manual, by a reviewer: (1) the inventory returns both hosts; (2) `FINDINGS.md` names four faults with the correct layer and real output for each; (3) `Test-BrewRemoting` (assignment) returns structured results; (4) cleanup has been done. There is no `check.sh`; `broken_start: true` in `lab.yaml` refers to the fault scripts.

## Troubleshooting

| Symptom | Cause | Fix |
|---|---|---|
| `Permission denied (publickey)` before any fault is injected | Key not copied, or wrong permissions | `ssh-copy-id`; modes 700 / 600 on the server |
| `subsystem request failed` right after step 1 | Wrong `pwsh` path or `sshd` not restarted | `command -v pwsh`; `sudo sshd -t`; restart |
| `-HostName` not recognised | Running Windows PowerShell 5.1 | Use `pwsh` |
| Windows row works but Linux row fails with a profile or banner error | Output before the protocol starts | Keep `-NoProfile`; remove login banners |
| `WinRM cannot process the request ... TrustedHosts` | Workgroup Windows target | Domain-join, HTTPS listener, or TrustedHosts for `win1` only (lab) |

## Cleanup

1. Windows (elevated): `.\files\restore.ps1`.
2. Linux: restore `/etc/ssh/sshd_config.lab15.bak` and `~/.ssh/authorized_keys.lab15.bak` if you want the original state, and remove the lab public key from `authorized_keys`; `sudo systemctl restart ssh`.
3. Remove any TrustedHosts entry (`Set-Item WSMan:\localhost\Client\TrustedHosts -Value '' -Force`), lab keys (`ssh-add -d`, delete the key files) and stale `known_hosts` lines (`ssh-keygen -R ubu1`).

## Stretch goals

1. Run the inventory with `-WindowsTransport SSH` after enabling the Windows subsystem line.
2. Restrict the lab key on `ubu1` to one source address with `from="..."` in `authorized_keys`.
3. Make `Test-BrewRemoting` check the `Subsystem powershell` line by running `ssh host "grep -i '^Subsystem' /etc/ssh/sshd_config"` and report a missing line as its own layer.
