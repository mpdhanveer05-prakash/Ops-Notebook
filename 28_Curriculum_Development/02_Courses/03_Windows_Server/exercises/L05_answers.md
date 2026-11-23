# L05 Knowledge Check — Answers

1. **What are the four common service startup types?**
   Automatic (starts at boot), Automatic (Delayed Start) (starts 60-120 seconds after boot to reduce contention), Manual (starts only when requested by another service or an administrator), and Disabled (the SCM refuses all start requests).

2. **Why is LocalSystem a poor choice for most service accounts?**
   LocalSystem is equivalent to the SYSTEM account — it has the highest privileges on the local machine and acts as the computer account on the network. A compromised service running as LocalSystem can read any file, modify any registry key, install drivers, and authenticate to other network services as the computer. The principle of least privilege requires using a low-privilege account with only the rights the service actually needs.

3. **What event ID in the System log indicates a service failed to start?**
   Event ID 7000 (service failed to start) and 7041 (logon failure — wrong account credentials) are the primary indicators. Event 7001 (a service dependent on this one failed) also appears when a dependency failure cascades to other services.

4. **How do you view the binary path and account of a service?**
   `sc.exe qc <ServiceName>` shows the service type, start type, error control, binary path, load order group, tag, service dependencies, and service start name (the account). In PowerShell: `Get-CimInstance Win32_Service -Filter "Name='<ServiceName>'" | Select-Object PathName, StartName`.

5. **What is a Group Managed Service Account (gMSA) and why is it preferred?**
   A gMSA is a domain account for which Active Directory automatically generates and rotates the password on a schedule (typically every 30 days). The password is stored in AD and retrieved by authorised servers at service start time — no administrator ever knows or sets the password. This eliminates the most common service startup failure (expired password) and removes the security risk of shared passwords.

6. **What command shows the last run time and result code of a scheduled task?**
   `Get-ScheduledTaskInfo -TaskName "TaskName"` returns LastRunTime, NextRunTime, LastTaskResult, and NumberOfMissedRuns. A LastTaskResult of 0 means success; any other value is a Windows error code.

7. **How do you set recovery actions so the service restarts on the first two failures and alerts on the third?**
   Use sc.exe: `sc.exe failure <ServiceName> reset= 86400 actions= restart/5000/restart/10000/run/60000 command= "C:\Scripts\Alert.cmd"`. The `run` action on the third failure executes a script that sends an alert. Reset failure count after 86400 seconds so the counter resets daily.

8. **What is the difference between Stop-Process and Stop-Service for a managed service?**
   Stop-Service sends a stop control message to the Service Control Manager, which asks the service to shut down gracefully (saves state, closes connections). The SCM waits for the service to signal stopped. Stop-Process terminates the process immediately without notifying the SCM or giving the service a chance to clean up. Use Stop-Service for managed services; Stop-Process only as a last resort when the service does not respond.
