# L11 Knowledge Check — Answers

1. **What is the LSDOU order and why does it matter?**
   LSDOU: Local, Site, Domain, OU. GPOs are applied in this sequence; a setting in a later stage overrides the same setting from an earlier stage (last writer wins). The order matters because it determines which policy takes precedence when two GPOs configure the same setting differently. OU GPOs have the highest precedence, allowing administrators to tailor settings for specific groups of computers or users without affecting the rest of the domain.

2. **What is the difference between Enforced and Block Inheritance?**
   Block Inheritance on an OU prevents all GPOs from parent containers (site, domain, parent OUs) from applying to that OU and its children. Enforced (also called "No Override" in older documentation) on a GPO link forces the GPO to apply even when Block Inheritance is set on a child OU. Enforced always wins over Block Inheritance.

3. **How does security filtering control which users or computers receive a GPO?**
   GPOs apply to principals that have both "Read" and "Apply Group Policy" permissions on the GPO. By default, the built-in group "Authenticated Users" has these permissions, so the GPO applies to all authenticated users and computers in the linked scope. Removing Authenticated Users and adding a specific security group restricts the GPO to members of that group within the linked OU.

4. **What tool shows the Resultant Set of Policy for a specific user and computer?**
   `gpresult` shows the RSoP. `gpresult /r` gives a text summary showing applied and not-applied GPOs, the last time policy was processed, and slow link information. `gpresult /h report.html` generates a detailed HTML report. The Group Policy Management Console also has a "Group Policy Results" wizard for remote RSoP analysis.

5. **What command forces immediate Group Policy refresh on a domain member?**
   `gpupdate /force` refreshes both computer and user policy immediately. Without /force, only settings that have changed since the last refresh are reapplied. The background refresh interval is 90 minutes for computers, 90 minutes for users (with a 30-minute random offset). `gpupdate /target:computer` or `/target:user` refreshes only one of the two.

6. **Where are Group Policy Template files stored?**
   In the SYSVOL share: `\\corp.brewbase.test\SYSVOL\corp.brewbase.test\Policies\{GPO-GUID}\`. Each GPO has a Machine subdirectory (computer configuration) and a User subdirectory (user configuration). SYSVOL is replicated to all DCs using DFSR (Distributed File System Replication). The ADMX template files for policy definitions are stored in a central store at `\\domain\SYSVOL\domain\Policies\PolicyDefinitions\`.

7. **What is loopback processing and when would you use it?**
   Normally, user GPOs are applied based on the OU where the user object resides. Loopback processing changes this: it applies user configuration settings from GPOs linked to the computer's OU to any user who logs on to that computer, regardless of which OU the user is in. Use it for shared machines (tills, kiosks, lab computers) where the user experience must be controlled by the machine's role, not the user's department. Enable it in the GPO under Computer Configuration → Administrative Templates → System → Group Policy → Configure user Group Policy loopback processing mode.

8. **Which GPO settings control the domain-wide password policy?**
   The Default Domain Policy (linked to the domain root) controls the domain Account Policy: Minimum password length, Minimum password age, Maximum password age, Password history, Complexity requirements, and Account lockout settings. These settings only apply to domain accounts when set in a GPO linked to the domain root (not to any OU). Fine-Grained Password Policies (PSOs) override these settings for specific groups or users and are configured separately via ADAC or PowerShell (`New-ADFineGrainedPasswordPolicy`).
