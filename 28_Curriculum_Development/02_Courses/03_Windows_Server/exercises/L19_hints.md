# L19 Knowledge Check — Hints

1. The problem LAPS solves is about what happens when every server shares the same password. Where does LAPS store the unique password so authorized admins can retrieve it?

2. The SCT is a collection of recommended configuration files for Windows. Its name has three words: Security, Compliance, and a word meaning set of tools.

3. The cmdlet starts with Get-Laps. It retrieves the managed password stored in AD.

4. The cmdlet starts with Set-Smb and targets the server configuration. It has a parameter for enabling or disabling version 1.

5. Think about which high-profile ransomware attacks exploited the Print Spooler. If a server does not print, what does it gain from running that service?

6. The subcategory name matches the event it records: when a user logs on. Failed logons generate a specific event ID in the Security log.

7. The audit policy command-line tool is `auditpol`. Combine with `/get /category:*` to see all categories and their state.

8. "Signing" in networking means cryptographically authenticating each packet. What SMB configuration setting requires this for all connections?
