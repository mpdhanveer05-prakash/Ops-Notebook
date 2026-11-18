# C07-LAB14 A help-desk endpoint that can only restart Brewbase services

> Lesson: [C07-L14 Remoting over WinRM and Just Enough Administration](../../lessons/L14_Remoting_Over_WinRM_And_Just_Enough_Administration.md) · Tier: `local-vm` · Cost: free · About 150 minutes · Status: draft · **Manual lab**

## Objective

From a client, fan out an inventory command to the lab servers, copy a file over a session, then register a JEA endpoint on `APP01` so that members of `BREWBASE\HelpDesk` can only read and restart the Brewbase services. Prove that other commands are refused and that transcripts are written.

## Environment and cost

The C03 lab domain (C03-L09): a domain controller, `APP01` (Windows Server 2025 evaluation), a domain-joined client, a `HelpDesk` security group with at least one test user (`alex`), and two services named `BrewApi` and `BrewWorker` on `APP01` (the Brewbase services from the C03 lab). If you have none, pick two harmless demand-start Windows services you can restart safely and change the names in `BrewHelpDesk.psrc` to match (the names in the `ValidateSet` must be the exact service names). Free; evaluation licences only.

**Not runnable on the authoring machine.** Only Part A was run, on Windows 11 with Windows PowerShell 5.1 and no elevation.

## Prerequisites

C07-L14 sections 4 to 7; C03-L09 finished; remoting names resolve (`Resolve-DnsName APP01`).

## Tools and versions

Windows PowerShell 5.1 or PowerShell 7 on the client and `APP01`. All files are in `files/`: `BrewHelpDesk.pssc`, `BrewHelpDesk.psrc`, `Register-BrewJea.ps1`.

## What you will build

```text
APP01
  C:\Program Files\WindowsPowerShell\Modules\BrewHelpDesk\RoleCapabilities\BrewHelpDesk.psrc
  PSSessionConfiguration "BrewHelpDesk"   (virtual account, transcripts)
  C:\ProgramData\JEAConfiguration\Transcripts\*.txt
```

## Steps

1. **Part A (any Windows machine, not elevated): validate the files.**

   ```powershell
   Test-PSSessionConfigurationFile .\files\BrewHelpDesk.pssc
   (Import-PowerShellDataFile .\files\BrewHelpDesk.psrc).VisibleCmdlets.Count
   ```

   Expected (recorded on Windows PowerShell 5.1):

   ```text
   True
   2
   ```

2. **Check remoting from the client.**

   ```powershell
   Test-NetConnection APP01 -Port 5985
   Test-WSMan APP01
   ```

   Expected: `TcpTestSucceeded : True`, then the `wsmid ... ProductVendor : Microsoft Corporation` block. If it fails, on `APP01` (elevated) run `Enable-PSRemoting -Force`.

3. **Fan out an inventory.** From the client (as a domain admin):

   ```powershell
   $servers = 'APP01', 'DC01'     # all lab servers you have
   Invoke-Command -ComputerName $servers -ScriptBlock {
       [pscustomobject]@{ OS = (Get-CimInstance Win32_OperatingSystem).Caption; Uptime = [math]::Round(((Get-Date) - (Get-CimInstance Win32_OperatingSystem).LastBootUpTime).TotalHours, 1) }
   } | Select-Object PSComputerName, OS, Uptime | Format-Table -AutoSize
   ```

   Expected: one row per server. Try `-ThrottleLimit 1` and `-AsJob` (`Get-Job | Receive-Job -Wait`).

4. **Sessions and file copy.**

   ```powershell
   $s = New-PSSession -ComputerName APP01
   'x' | Set-Content .\probe.txt
   Copy-Item .\probe.txt -Destination C:\Windows\Temp\ -ToSession $s
   Invoke-Command -Session $s { Get-Item C:\Windows\Temp\probe.txt | Select-Object Name, Length }
   Remove-PSSession $s
   ```

5. **Register the JEA endpoint on `APP01`.** Copy the three files to `APP01`, open an **elevated** PowerShell there and run:

   ```powershell
   .\Register-BrewJea.ps1
   ```

   Expected: `Register-PSSessionConfiguration` output with `Name : BrewHelpDesk` and a `Permission` line; the WinRM service restarts briefly. (Not run by the author.)

6. **Test as `alex`** (a `HelpDesk` member), from the client signed in as `alex` or using `-Credential`:

   ```powershell
   Enter-PSSession -ComputerName APP01 -ConfigurationName BrewHelpDesk
   Get-Command
   Restart-Service -Name BrewApi
   Get-Process
   Restart-Service -Name Spooler
   Set-Content C:\x.txt 1
   Exit-PSSession
   ```

   Expected: `Get-Command` shows a short list; the `BrewApi` restart works; `Get-Process` and `Set-Content` report that the term is not recognised; `Spooler` is rejected by the parameter validation. Note that `Get-Service` with no `-Name` still lists every service (the `ValidateSet` limits only values you give): write down this gap and the fix from the solution file (a function instead of the raw cmdlet).

7. **Audit.**

   ```powershell
   Get-PSSessionCapability -ConfigurationName BrewHelpDesk -Username BREWBASE\alex
   Get-ChildItem C:\ProgramData\JEAConfiguration\Transcripts     # on APP01
   ```

   Expected: the command list matches the role; one transcript file per session containing the commands from step 6, including the refused ones.

## Validation

Manual. A reviewer checks: the endpoint exists on `APP01`; as `alex` the restart works and the three refused commands are refused; a transcript exists; `alex` is not a member of Administrators; and `EVIDENCE.md` (assignment) contains real output and two residual risks. There is no `check.sh`.

## Troubleshooting

| Symptom | Cause | Fix |
|---|---|---|
| `Access is denied` when connecting as `alex` | `alex` not in `HelpDesk`, or the endpoint permission excludes the group | Add to the group (new logon needed), or `Set-PSSessionConfiguration -Name BrewHelpDesk -ShowSecurityDescriptorUI` |
| Connection works but every command is "not recognized" | Role not found: wrong folder or name | Module path and `RoleCapabilities\BrewHelpDesk.psrc` exactly |
| `Register-PSSessionConfiguration` fails with a path or schema error | `.pssc` invalid | Rerun `Test-PSSessionConfigurationFile` |
| Restart works for `BrewApi` but fails with an access error | Services need rights for the virtual account | Check service permissions; virtual account is local admin on member servers by default |
| `Test-NetConnection` fails | Firewall or service | `Enable-PSRemoting -Force` on APP01 |

## Cleanup

On `APP01` (elevated):

```powershell
Unregister-PSSessionConfiguration -Name BrewHelpDesk -Force
Remove-Item 'C:\Program Files\WindowsPowerShell\Modules\BrewHelpDesk' -Recurse -Force
Remove-Item C:\ProgramData\JEAConfiguration -Recurse -Force
```

Remove any dummy services you created (`sc.exe delete BrewApi`) and any TrustedHosts entry you added.

## Stretch goals

1. Replace the raw `Get-Service` rule with the `Get-BrewServiceStatus` function and show that listing other services is impossible.
2. Add a second group `BREWBASE\BrewAuditors` with a read-only role.
3. Configure an HTTPS listener on `APP01` with a self-signed certificate and connect with `-UseSSL`.
