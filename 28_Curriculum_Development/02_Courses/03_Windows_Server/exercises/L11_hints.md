# L11 Knowledge Check — Hints

1. The letters spell out the four scopes where GPOs can be linked. Each later scope can override the previous one.

2. These are two opposites. One blocks policies from flowing down; the other forces policies to flow down regardless.

3. Think about NTFS permissions on the GPO object itself. What two permissions must a principal have to receive and apply a GPO?

4. gpresult generates an RSoP report. The /h switch creates an HTML report. The /r switch gives a text summary.

5. The command is two words separated by a space. /force applies all policies, not just changed ones.

6. SYSVOL is the shared folder on every domain controller used for Group Policy file distribution. The GPT lives inside a GUID-named folder.

7. "Loopback" suggests the policy loops back to the computer rather than following the user. When would you want the computer's location to determine what the user sees?

8. Account policies (password, lockout) are special — they are only domain-wide effective when set in a GPO linked to the domain root itself. What GPO is linked there by default?
