# L07 Knowledge Check — Answers

1. **Which Windows log records service crashes and unexpected reboots?**
   The System log. The Service Control Manager writes service events (IDs 7034, 7036) to the System log. Kernel power events (ID 41) and shutdown events (ID 6008 — unexpected shutdown) are also in the System log.

2. **What event ID indicates an unclean shutdown (the system did not shut down properly)?**
   Event ID 6008 from source EventLog: "The previous system shutdown was unexpected." Event ID 41 (Kernel-Power) is also written after an unexpected shutdown: "The system has rebooted without cleanly shutting down first." Both appear together after a power failure, BSOD, or hard reset.

3. **Why should you use Get-WinEvent instead of Get-EventLog?**
   Get-EventLog only reads classic Windows logs (System, Application, Security, Setup). Get-WinEvent reads all log channels including Applications and Services logs (AD DS events, PowerShell logs, DNS debug logs, etc.). Get-WinEvent also supports server-side filtering with -FilterHashtable and -FilterXPath, transferring only matching events across the network, whereas Get-EventLog transfers all events and filters client-side — much slower for large logs.

4. **What is the purpose of the -FilterHashtable parameter on Get-WinEvent?**
   It passes a hashtable of filter criteria (LogName, Id, StartTime, EndTime, Level, ProviderName) to the event log service on the source machine, which applies the filter before returning results. This is significantly faster than retrieving all events and filtering in PowerShell, especially for large logs queried over the network.

5. **What command enables logon audit success and failure on a Windows server?**
   `auditpol /set /subcategory:"Logon" /success:enable /failure:enable`. Verify with `auditpol /get /subcategory:"Logon"`. Alternatively, configure audit policy via Group Policy: Computer Configuration → Windows Settings → Security Settings → Advanced Audit Policy Configuration → Logon/Logoff → Audit Logon.

6. **What event ID records a successful logon to a Windows server?**
   Event ID 4624 in the Security log. The event includes the account name, logon type (2=interactive, 3=network, 10=remote interactive/RDP), source IP, and authentication package. Failed logons are event ID 4625.

7. **How do you increase the maximum size of the System event log to 128 MB using wevtutil?**
   `wevtutil sl System /ms:134217728` — the value is in bytes (134,217,728 = 128 × 1024 × 1024). Add `/rt:false /ab:false` to set the retention to "overwrite as needed". Verify with `wevtutil gl System`.

8. **What field in a Security event 4625 (failed logon) identifies which computer the attempt came from?**
   The WorkstationName field (Properties[13]) or CallerProcessId. In the event XML: `<Data Name="WorkstationName">CLIENT01</Data>`. When extracting in PowerShell: `$event.Properties[13].Value` for the workstation name or use `$event.Message` to read the formatted text. The IpAddress field is also populated for network logon attempts.
