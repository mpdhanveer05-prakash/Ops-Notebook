# L07 Knowledge Check — Solutions

1. The System log. Event sources in the System log include "Service Control Manager" (service events 7034, 7036), "Microsoft-Windows-Kernel-Power" (event 41 — dirty shutdown), "EventLog" (event 6008 — unexpected shutdown, 6006 — clean shutdown), and hardware-related sources. Application errors go to the Application log; logon events go to the Security log.

2. Event IDs 6008 and 41 together confirm an unexpected shutdown. 6008 (from source EventLog) says "The previous system shutdown at HH:MM on date was unexpected." Event 41 (Kernel-Power, critical level) says "The system has rebooted without cleanly shutting down first." If event 1074 (initiated by) appears before them, the shutdown was planned by an administrator or Windows Update. Absence of 1074 combined with 6008 and 41 strongly suggests a crash, power failure, or hard reset.

3. Get-EventLog reads from: System, Application, Security, and Setup only. It cannot read any "Applications and Services Logs" channel (AD DS, DNS, PowerShell, IIS, etc.). Get-WinEvent reads all channels from both Windows Event Log (new channels) and the classic event log API. It also performs server-side filtering, returning only matching events rather than all events, which is critical for performance on busy servers with millions of events in the Security log.

4. FilterHashtable keys: LogName (string or array), Id (integer or array of IDs), Level (1=Critical through 5=Verbose), StartTime (DateTime), EndTime (DateTime), ProviderName (event source name), Data (event data values). The event log service evaluates the filter before transferring data, so only matching events cross the wire. This is equivalent to an SQL WHERE clause evaluated at the database rather than in the application.

5. `auditpol /set /subcategory:"Logon" /success:enable /failure:enable`. Subcategory names are case-insensitive but must match exactly. Run `auditpol /list /subcategory:*` to see all available subcategory names. In Group Policy, the same setting is under: Computer Configuration → Policies → Windows Settings → Security Settings → Advanced Audit Policy Configuration → Account Logon and Logon/Logoff → Audit Logon → Configure: Success, Failure.

6. Event ID 4624 in the Security log. Logon type 2 = interactive (local keyboard), 3 = network (net use, SMB), 10 = RemoteInteractive (RDP), 4 = Batch (scheduled tasks). The TargetUserName field names the account that logged on. The IpAddress field gives the client IP for type 3 and 10 logons.

7. `wevtutil sl System /ms:134217728 /rt:false /ab:false`. Explanation: `sl` = set log, `/ms:` = maximum size in bytes, `/rt:false` = do not retain (overwrite when full), `/ab:false` = do not auto-backup before overwriting. For the Security log on a busy DC, 1 GB (1073741824 bytes) or more is recommended. Verify: `wevtutil gl System | Select-String "maxSize"`.

8. WorkstationName — present in the event message as "Workstation Name: CLIENT01". In the event XML it is `<Data Name="WorkstationName">CLIENT01</Data>`. Access it in PowerShell: for a 4625 event object, `$event.Properties[13].Value` (the index varies; using the event XML is more reliable). The IpAddress field provides the IP address for network logon attempts; some tools record the IP instead of the hostname when DNS reverse lookup fails.
