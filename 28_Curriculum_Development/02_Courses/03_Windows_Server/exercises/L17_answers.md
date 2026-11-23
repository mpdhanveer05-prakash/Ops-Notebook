# L17 Knowledge Check — Answers

1. NLA (Network Level Authentication) requires the client to authenticate with the server before the Remote Desktop session is established. Without NLA, the server creates a full RDP session object before authentication — a resource-heavy step that can be exploited by attackers (e.g. BlueKeep). With NLA, the connection is rejected if authentication fails, before any desktop is rendered. Enable NLA: set the `UserAuthentication` registry value to 1 at `HKLM:\System\CurrentControlSet\Control\Terminal Server\WinStations\RDP-Tcp`.

2. HTTP: port 5985. HTTPS: port 5986. In a domain environment, HTTP on 5985 is acceptable because WinRM uses Kerberos for mutual authentication. For non-domain or cross-domain scenarios, use HTTPS (5986) with a valid certificate to encrypt the transport and verify the server's identity.

3. `Enable-PSRemoting -Force`. This command: starts and sets the WinRM service to Automatic, creates an HTTP listener on port 5985, adds a firewall rule allowing WinRM inbound, and sets the service startup type. Run on the server as an administrator. Verify: `Test-WSMan -ComputerName localhost`.

4. `Enter-PSSession -ComputerName APP01`. This opens an interactive 1:1 remote session on APP01. The prompt changes to `[APP01]: PS C:\>`. All commands run remotely. Exit with `Exit-PSSession`. On a domain, authentication is automatic via Kerberos. Without a domain, add `-Credential (Get-Credential)`.

5. `$env:ProgramData\ssh\administrators_authorized_keys` (typically `C:\ProgramData\ssh\administrators_authorized_keys`). This file must have restricted permissions: only SYSTEM and the Administrators group should have Full Control; no inherited permissions. Set with: `icacls $adminKeysPath /inheritance:r /grant "SYSTEM:(F)" /grant "Administrators:(F)"`. Regular user authorized keys go to `%USERPROFILE%\.ssh\authorized_keys`.

6. The "Remote Desktop" firewall rule group. Enable with: `Enable-NetFirewallRule -DisplayGroup "Remote Desktop"`. This group contains rules for TCP 3389 (RDP) on the Domain and Private profiles. For security, modify the rule to restrict the source IP to a management subnet rather than using the default Any source.

7. `Invoke-Command -ComputerName (Get-Content servers.txt) -ScriptBlock { ... }`. WinRM runs the script block on all listed computers in parallel (using runspaces, up to `$PSSessionThrottle` concurrent connections, default 32). Results are returned as objects with a `PSComputerName` property. Use `-ThrottleLimit` to control parallelism for large server lists.

8. The Remote Desktop Users local group. Users added to this group can connect via RDP without being local administrators. Add: `Add-LocalGroupMember -Group "Remote Desktop Users" -Member "CORP\helpdesk-team"`. On domain machines, the group can be populated via Restricted Groups in Group Policy for consistent management across all servers.
