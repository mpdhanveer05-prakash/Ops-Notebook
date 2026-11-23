# L10 Knowledge Check — Answers

1. **What is the AGDLP pattern and why does it simplify access management?**
   AGDLP (Accounts → Global groups → Domain Local groups → Permissions) is a group nesting strategy. Users are added to Global groups that represent their role. Global groups are nested in Domain Local groups that are assigned to specific resources. To add a new user to a resource, you only add them to the Global group — no resource ACLs change. To grant a role group access to a new resource, you nest the Global group in the resource's Domain Local group. This decouples role membership from resource permissions and scales cleanly.

2. **What is the difference between a Global group and a Domain Local group?**
   A Global group can only contain members from the same domain. It represents a role or organisational category. A Domain Local group can contain members from any domain in the forest (and from trusted forests). It is assigned permissions on resources. Global groups are nested inside Domain Local groups to implement AGDLP.

3. **How do you bulk-create AD users from a CSV file?**
   `Import-Csv "users.csv" | ForEach-Object { New-ADUser -SamAccountName $_.Username -Name "$($_.FirstName) $($_.LastName)" -Path $_.OU -AccountPassword (ConvertTo-SecureString "TempP@ss!" -AsPlainText -Force) -Enabled $true }`. The CSV must have columns matching the property names used in the script. Add validation (check for duplicates with Get-ADUser -Identity) and logging around each New-ADUser call.

4. **What PowerShell cmdlet unlocks a locked AD user account?**
   `Unlock-ADAccount -Identity "username"`. Verify the unlock: `(Get-ADUser -Identity "username" -Properties LockedOut).LockedOut` should return False. To find all locked accounts: `Search-ADAccount -LockedOut`.

5. **What event ID on a domain controller indicates an account lockout?**
   Event ID 4740 in the Security log on the domain controller. The event includes the locked account name, the domain controller that processed the lockout (TargetDomainName), and critically the CallerComputerName field which shows which machine sent too many bad passwords.

6. **What does the AD Recycle Bin feature allow you to do?**
   It preserves deleted AD objects (users, groups, OUs, computers) with all their attributes intact for the tombstone lifetime (default 180 days). Objects can be restored with `Restore-ADObject` without losing group memberships or other attributes. Without the Recycle Bin, deleted objects become tombstones that lose most attributes and cannot be fully restored — only recreated manually.

7. **How do you delegate password reset rights to a group on a specific OU without using dsacls GUI?**
   Use dsacls from the command line: `dsacls "OU=Shops,DC=corp,DC=brewbase,DC=test" /G "CORP\HelpDesk:CA;Reset Password;user"` grants the Reset Password control access right. Or use the ActiveDirectory module's `Set-Acl` with an `ActiveDirectoryAccessRule` object targeting the HelpDesk group, the ResetPassword extended right, and the user object class.

8. **What cmdlet finds all accounts with expired passwords?**
   `Search-ADAccount -PasswordExpired | Select-Object Name, SamAccountName`. Also useful: `Search-ADAccount -AccountDisabled` and `Search-ADAccount -AccountExpired`. These cmdlets query AD for the account state without requiring a password filter on Get-ADUser.
