# L05 Knowledge Check — Hints

1. The four startup types are listed in sconfig and in the Services MMC snap-in. One of them has two variants sharing the same base name.

2. LocalSystem is not a "user account" — it is a special identity. What happens when any code running as the most privileged identity on the machine is compromised?

3. Open Event Viewer → Windows Logs → System and filter by Source "Service Control Manager". Look for event IDs in the 7000 range.

4. sc.exe is the Service Control command-line tool. The `qc` subcommand stands for "query configuration."

5. The "G" in gMSA stands for "group" because multiple computers can be authorised to retrieve the account's password. What problem does automatic password management solve for service accounts?

6. Get-ScheduledTask returns task definitions; Get-ScheduledTaskInfo returns runtime information. Which one would have "last run" data?

7. `sc.exe failure` takes a list of actions separated by slashes. The format is action/delay_in_ms/action/delay_in_ms. Use "run" with a command= parameter for the alert action.

8. Think about the two paths: one goes through the SCM (which manages the service lifecycle); the other goes directly to the operating system process. Which is more graceful?
