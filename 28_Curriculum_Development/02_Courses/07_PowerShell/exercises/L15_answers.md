# C07-L15 Remoting over SSH across Windows and Linux: knowledge check answers

1. **b.** SSH remoting needs PowerShell 7 or later as client and on the target, an OpenSSH server, and the `Subsystem powershell` line. Windows PowerShell 5.1 cannot do it (a), no domain is needed (c), and WinRM is a different transport (d).

2. **b) `C:\ProgramData\ssh\administrators_authorized_keys`**, with permissions limited to SYSTEM and Administrators. For administrators the per-user `authorized_keys` file is ignored by default (a). Standard users use their own `.ssh\authorized_keys`.

3. The client starts the system `ssh` program, connects to `sshd` on `ubu1` as `brew` using the private key `k`, and requests the `powershell` subsystem, which `sshd` launches as `pwsh -sshs`; PowerShell remoting then runs over that SSH channel. To test without PowerShell run `ssh -i k brew@ubu1 hostname` (add `-v` for detail): if that fails the problem is below PowerShell (name, network, service, host key, authentication).

4. Layer 7, the endpoint or subsystem: SSH itself (name, network, service, keys) works. Likely cause: the `Subsystem powershell` line is missing, has the wrong `pwsh` path, or PowerShell 7 is not installed on the target. Fix: add `Subsystem powershell /usr/bin/pwsh -sshs -NoLogo -NoProfile` (check the path with `command -v pwsh`), test with `sshd -t`, restart `sshd`.

5. *Timed out*: packets get no answer: a firewall dropping traffic, a wrong network or route, or the host being down. Check firewall rules on the path and the target, routing, and that the host is up. *Refused*: the host answered but nothing listens on that port: `sshd` (or WinRM) is stopped or listening elsewhere; check the service and the port it listens on. Credit the distinction.

6. (a) **WinRM with JEA**: JEA is available only over WinRM, the servers are domain joined so Kerberos works. (b) **SSH**: mostly Linux, runs from a CI agent with a dedicated key; Windows can be reached with SSH too (or WinRM in the same call). (c) **WinRM**: the 5.1-only module needs Windows PowerShell 5.1, which does not support SSH remoting, and domain Kerberos suits the servers. Credit justification over the choice.

7. Model answer:

   ```powershell
   $key = "$HOME/.ssh/id_ed25519"
   $targets = @(
       @{ HostName = 'ubu1'; UserName = 'brew';          KeyFilePath = $key }
       @{ HostName = 'win1'; UserName = 'Administrator'; KeyFilePath = $key }
   )
   Invoke-Command -SSHConnection $targets -ScriptBlock {
       [pscustomobject]@{
           Host = [Environment]::MachineName
           OS   = [System.Runtime.InteropServices.RuntimeInformation]::OSDescription
       }
   } | Select-Object PSComputerName, Host, OS
   ```

8. `if ($IsLinux) { B } else { A }`: on 5.1 `$IsLinux` is undefined (falsy), so the code takes the Windows branch, which is correct because 5.1 exists only on Windows. (Equivalent: `$PSVersionTable.PSEdition -eq 'Desktop'` identifies 5.1.)

9. `/etc/ssh/sshd_config` was probably replaced by the package default, removing the `Subsystem powershell` line. Make it durable by putting the line in a drop-in file under `/etc/ssh/sshd_config.d/` (if your `sshd_config` includes that folder) or managing the file with configuration management, and adding a post-patch remoting test on every host.

10. It disables verification of the server's identity, so an impersonator or man-in-the-middle is accepted silently, which is the exact attack `known_hosts` prevents. The warning usually has a legitimate cause (rebuilt host); the right fix is to confirm the change and replace the `known_hosts` entry (`ssh-keygen -R`, or distribute known keys), not to switch the check off.
