# C07-L14 Remoting over WinRM and Just Enough Administration: knowledge check answers

1. **b) 5985 and 5986.** HTTP listener 5985, HTTPS listener 5986. 80/443 are web ports, 22 is SSH (L15) and 3389 is Remote Desktop.

2. **c) `PSComputerName`.** `Invoke-Command` adds it to every returned object. The other names are not added by remoting (though some objects have their own `Source` or `MachineName` property).

3. Objects are serialized to XML for the trip and rebuilt locally as `Deserialized.*` snapshots: properties survive, methods do not, because the live object and its code stay on the remote machine. To stop a remote service call `Stop-Service` (or `Restart-Service`) **inside** the script block, and return only the data you need.

4. With an IP address Kerberos cannot be used (it needs a name and a service principal name), so authentication falls back to NTLM, which for a non-trusted target requires the address in TrustedHosts or an HTTPS listener. Fixes: connect by host name (best, Kerberos); or add the specific name or address to TrustedHosts (lab only); or use an HTTPS listener with a certificate and `-UseSSL` (the client verifies the server). Credit explaining that the error is about authentication method, not connectivity.

5. Double hop: you authenticate to server A with Kerberos, but A is not given your credentials, so when code in your session tries to reach server B (a share, another API), B sees no usable identity and denies access. Solutions: avoid the second hop (push files with `Copy-Item -ToSession`, run from where the data is), use resource-based Kerberos constrained delegation (B states which servers may delegate users to it), or pass an explicit credential with `$using:`. Better than CredSSP: RBKCD or avoiding the hop. CredSSP gives the remote server a reusable copy of your credentials; if that server is compromised the attacker can impersonate you anywhere, so it is discouraged and off by default.

6. `*` tells the client to connect to any machine without verifying its identity, so anyone who can answer on a name (DNS spoofing, a rogue host) receives the authentication attempt, which for NTLM can be relayed or cracked. Instead: connect by name in the domain with Kerberos, or create an HTTPS listener so the server certificate is verified, and if TrustedHosts is truly needed list the specific names.

7. Model answer:

   ```powershell
   $s = New-PSSession -ComputerName APP01
   try {
       Copy-Item -Path .\brewapi.json -Destination C:\Brewbase\config\ -ToSession $s
       Invoke-Command -Session $s -ScriptBlock { Restart-Service -Name BrewApi -ErrorAction Stop }
   } finally {
       Remove-PSSession $s
   }
   ```

8. With no parameter restriction `Restart-Service` can restart any service (including ones that disrupt the server), and `Set-Content` can write any file the virtual account can reach, which allows overwriting scripts or configuration and escalating. The role is far more than "just enough". Fix: restrict `Restart-Service` and `Get-Service` with `ValidateSet` on `-Name` for the two Brewbase services, remove `Set-Content`, and if a file write is needed provide a function that writes one fixed file with validated content.

9. Constrained endpoint: the session contains only the commands you chose and has no general language, so the user cannot improvise. Role: defines exactly which commands and parameter values each group gets, so different groups can have different rights. Virtual account: gives the commands the privileges needed on that server without giving the user any standing rights, and the account disappears with the session. (Transcripts add accountability.)

10. In order: (1) is the user in the group named in `RoleDefinitions`, and does the endpoint permit that group to connect (`Get-PSSessionConfiguration`)? (2) is the role file in a `RoleCapabilities` folder of a module on `PSModulePath` and spelled exactly as in the `.pssc`? (3) `Get-PSSessionCapability -ConfigurationName BrewHelpDesk -Username <user>`: is `Restart-Service` listed with a `Name` that permits `BrewApi`? (4) the service name and `ValidateSet` values match exactly, and the virtual account has the rights to restart that service; check the transcript and the event logs.
