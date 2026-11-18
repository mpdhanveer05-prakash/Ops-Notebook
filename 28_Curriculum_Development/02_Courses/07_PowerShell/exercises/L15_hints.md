# C07-L15 Diagnose and fix broken remoting: assignment hints

Open one hint at a time, only after a real attempt.

<details>
<summary>Hint 1: start at the bottom</summary>

For each host run, in order: `Resolve-DnsName host`; `Test-NetConnection host -Port 22` (Linux) or `-Port 5985` (Windows); then `ssh -v -i key user@host hostname` for Linux and `Test-WSMan host` for Windows; only then `New-PSSession`. Stop at the first failing step: that is your layer.
</details>

<details>
<summary>Hint 2: telling the four faults apart</summary>

Two of them are on Linux and two on Windows. On Linux, one fault lets `ssh` log in but not start the PowerShell session; the other stops key login altogether, and `ssh -v` shows your key being offered and refused. On Windows, one fault makes the port unreachable (timed out) even though the service might be fine; the other is the service itself. Fix and retest one at a time, otherwise one fault hides another.
</details>

<details>
<summary>Hint 3: the Linux fixes</summary>

Missing subsystem: add `Subsystem powershell /usr/bin/pwsh -sshs -NoLogo -NoProfile` to `/etc/ssh/sshd_config`, run `sudo sshd -t`, then `sudo systemctl restart ssh`. Missing key: restore from the backup (`~/.ssh/authorized_keys.lab15.bak`) or append the public key again; keep permissions at 700 for `.ssh` and 600 for the file.
</details>

<details>
<summary>Hint 4: the Windows fixes</summary>

`Set-Service WinRM -StartupType Automatic; Start-Service WinRM` for the service. For the firewall: `Get-NetFirewallRule -DisplayName 'LAB15*'` then remove the block rule (or run `restore.ps1`). Check the rule direction and the port before deleting.
</details>

<details>
<summary>Hint 5: Test-BrewRemoting</summary>

For each host build an object with properties `Host`, `Name`, `Port`, `Handshake`, `Session`, `FailingLayer`. Use `Resolve-DnsName -ErrorAction SilentlyContinue`, `Test-NetConnection -InformationLevel Quiet`, and a `try`/`catch` around `New-PSSession` followed by `Remove-PSSession`. Set `FailingLayer` to the first property that is not `Pass`.
</details>

<details>
<summary>Hint 6: CHOICE.md</summary>

Use criteria from the comparison table: platform, PowerShell version needed, authentication and single sign-on, JEA, firewall, session features. Say what would change the answer, for example "if the help desk needed delegated restarts on this server I would keep WinRM for JEA".
</details>
