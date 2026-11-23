# L07 Knowledge Check — Hints

1. The System log is for system components. Which component manages services and would record their crashes? Which component records power and shutdown state?

2. Event IDs in the 6000 range often relate to the event log service itself and system lifecycle. Event 41 is from Kernel-Power.

3. Think about what "classic logs" means. What about role-specific logs like AD DS events or the PowerShell log? Can Get-EventLog read those?

4. "HashTable" is a PowerShell dictionary. "-Filter" suggests filtering. Consider: does the filter run on the server or on your machine? Why does that matter?

5. The audit policy command-line tool is auditpol. It has a /set verb and /subcategory to target specific audit categories.

6. Event IDs in the 4600s range are logon-related security events. 4625 is failed logon; the successful variant is a nearby number.

7. wevtutil sl means "set log". The /ms parameter sets maximum size. 128 MB in bytes = 128 × 1024 × 1024.

8. The event message text names several fields about the source of the attempt. Look for the field that identifies the client machine's name rather than its IP address.
