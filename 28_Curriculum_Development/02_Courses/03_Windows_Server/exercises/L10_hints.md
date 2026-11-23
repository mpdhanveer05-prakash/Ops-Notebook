# L10 Knowledge Check — Hints

1. The letters in AGDLP stand for each layer. Think about how changing the role of a user (which group) is decoupled from which resources that role can access (which permissions).

2. "Global" suggests it represents something within the domain. "Domain Local" suggests it is used to control access to local resources. Which one can have members from other domains?

3. Import-Csv reads a CSV into objects. ForEach-Object iterates over them. New-ADUser creates each user. The key is mapping CSV column names to New-ADUser parameters.

4. "Unlock" is a verb; "ADAccount" is the noun. This cmdlet targets a user account that is locked.

5. Lockout events are in the Security log on the domain controller that processed the lockout. The event ID is in the 4700s range (not to be confused with 4625 for failed logon).

6. "Recycle Bin" suggests you can recover deleted items. The question is: what gets preserved that wouldn't be preserved without it?

7. dsacls is the command-line equivalent of the Delegation of Control Wizard. It modifies the DACL on an OU. The /G switch grants rights; CA stands for Control Access (extended rights like Reset Password).

8. Search-ADAccount is designed for finding accounts in specific states. The parameter name is similar to "password expired."
