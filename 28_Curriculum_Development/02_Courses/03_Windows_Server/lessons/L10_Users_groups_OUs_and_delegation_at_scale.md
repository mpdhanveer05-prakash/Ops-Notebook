---
id: C03-L10
title: "Users, groups, OUs and delegation at scale"
course: C03
module: C03-M3
lesson_number: 10
status: draft
validated_on: null
level: intermediate
type: hands-on
estimated_minutes: 180
---

# Users, groups, OUs and delegation at scale

## 1. Lesson introduction

A domain is useless without users, groups, and an OU structure that makes administration manageable. This lesson teaches you to create and manage AD objects at scale using PowerShell: bulk user creation from CSV, the AGDLP group-nesting pattern for access control, OU-level delegation so the help desk can reset passwords without being domain admins, and diagnosing the four most common reasons a user cannot log on.

## 2. Prerequisites

| You need to be able to... | Taught in |
|---|---|
| Explain AD objects, OUs, and forests | C03-L08 |
| Use the PowerShell pipeline and CIM cmdlets | C03-L04 |
| Have a working domain corp.brewbase.test | C03-L09 |

## 3. Learning objectives

After this lesson you will be able to:

- Create and manage users, groups, and OUs with the ActiveDirectory PowerShell module including bulk creation from CSV
- Apply group scopes and the AGDLP pattern to grant access to resources
- Delegate password-reset rights on an OU to a help-desk group without making it a domain admin
- Diagnose why a user cannot log on (disabled, locked, expired, wrong OU, time skew)

## 4. Conceptual explanation

### Group types and scopes

| Scope | Membership | Use case |
|---|---|---|
| Domain Local | Any principal from any domain | Assign permissions on a resource |
| Global | Same domain only | Collect users sharing the same role |
| Universal | Any domain in the forest | Cross-domain group membership |

**AGDLP:** Accounts → Global groups → Domain Local groups → Permissions. This pattern keeps access management consistent across multi-domain forests.

### Delegation

The Delegation of Control Wizard (and dsacls command-line tool) allows granular permission assignment on OUs. A common delegation: grant the HelpDesk global group the right to Reset Password and Unlock Account on user objects in the Shops OU. This eliminates the need for the help desk to be Domain Admins.

### Diagnosing logon failures

| Symptom | Likely cause | PowerShell check |
|---|---|---|
| "Account is disabled" | Account disabled in AD | Get-ADUser -Identity user -Properties Enabled |
| "Account is locked out" | Too many bad passwords | Search-ADAccount -LockedOut; event 4740 on DC |
| "Password has expired" | Password past max age | Get-ADUser -Identity user -Properties PasswordExpired |
| "Logon hours" | Restricted logon hours | Get-ADUser -Identity user -Properties LogonHours |

### Key terms

| Term | Definition |
|---|---|
| AGDLP | Accounts-Global-DomainLocal-Permissions; group nesting pattern |
| gMSA | Group Managed Service Account; auto-rotating password for services |
| Protected Users | A security group that restricts authentication; members cannot use NTLM |
| AD Recycle Bin | Optional feature that keeps deleted objects restorable for 180 days |
| Fine-grained password policy | Per-group password policy (overrides domain default) |

## 5. Architecture and working principles

```mermaid
%% C03-D09
graph LR
    USR["User Accounts\n(CORP\\alice, CORP\\bob)"]
    GG["Global Group\n(GG-Managers)"]
    DLG["Domain Local Group\n(DL-Managers-Share-Modify)"]
    PERM["NTFS Permission\nModify on D:\\Managers"]
    USR -->|Member of| GG
    GG -->|Member of| DLG
    DLG -->|Assigned| PERM
```

AGDLP separates role (who you are — Global group) from resource access (what you can do — Domain Local group assigned to a resource).

## 6. Real-world engineering examples

**Brewbase onboarding:** When a new region opens, the IT team imports 40 staff from the HR CSV export. The script validates each row (required fields, duplicate check), creates the user in the correct OU, adds them to the appropriate Global groups, and logs the results. Manual creation would take hours; the script runs in under two minutes.

**Help desk delegation:** The regional help desk team can reset passwords for Shops OU users without touching Domain Admins. When a barista is locked out, the help desk unlocks the account and resets the password directly — no escalation needed.

## 7. Technical demonstration

### Create OUs and bulk import users from CSV

```powershell
# Create OU structure
New-ADOrganizationalUnit -Name "Shops"       -Path "DC=corp,DC=brewbase,DC=test"
New-ADOrganizationalUnit -Name "Head Office" -Path "DC=corp,DC=brewbase,DC=test"
New-ADOrganizationalUnit -Name "Servers"     -Path "DC=corp,DC=brewbase,DC=test"

# CSV columns: FirstName,LastName,Username,Department,OU
Import-Csv "C:\Scripts\brewbase_staff.csv" | ForEach-Object {
    $params = @{
        Name              = "$($_.FirstName) $($_.LastName)"
        SamAccountName    = $_.Username
        UserPrincipalName = "$($_.Username)@corp.brewbase.test"
        GivenName         = $_.FirstName
        Surname           = $_.LastName
        Department        = $_.Department
        Path              = $_.OU
        AccountPassword   = (ConvertTo-SecureString "Welcome@2026!" -AsPlainText -Force)
        ChangePasswordAtLogon = $true
        Enabled           = $true
    }
    New-ADUser @params
    Write-Output "Created: $($_.Username)"
}
```

### AGDLP setup

```powershell
New-ADGroup -Name "GG-Managers" -GroupScope Global -GroupCategory Security -Path "OU=Head Office,DC=corp,DC=brewbase,DC=test"
New-ADGroup -Name "DL-Managers-Share-Modify" -GroupScope DomainLocal -GroupCategory Security -Path "OU=Head Office,DC=corp,DC=brewbase,DC=test"
Add-ADGroupMember -Identity "GG-Managers" -Members "alice","bob"
Add-ADGroupMember -Identity "DL-Managers-Share-Modify" -Members "GG-Managers"
# Then assign DL-Managers-Share-Modify Modify NTFS permission on D:\Managers
```

### Diagnose logon failures

```powershell
# Check account state
Get-ADUser -Identity "alice" -Properties Enabled, LockedOut, PasswordExpired, AccountExpirationDate

# Unlock an account
Unlock-ADAccount -Identity "alice"

# Reset password
Set-ADAccountPassword -Identity "alice" -Reset -NewPassword (ConvertTo-SecureString "NewP@ss2026!" -AsPlainText -Force)
Set-ADUser -Identity "alice" -ChangePasswordAtLogon $true

# Find all locked accounts
Search-ADAccount -LockedOut | Select-Object Name, SamAccountName, LockedOut
```

## 8. Hands-on lab

**Lab C03-LAB10:** Onboard 40 shop staff and fix three logon failures.

See `labs/LAB10_Onboard_40_shop_staff_and_fix_three_logon_failures/README.md`.

**Goal:** Import Brewbase staff from CSV into an OU structure, create AGDLP groups for the Managers share, delegate password resets to HelpDesk, then diagnose and fix three accounts broken by a fault script.

## 9. Common mistakes and troubleshooting

| Mistake | Symptom | Fix |
|---|---|---|
| Forgetting -ChangePasswordAtLogon $true | Imported users log on with generic password forever | Add -ChangePasswordAtLogon to New-ADUser |
| Wrong group scope in AGDLP | Access denied even though user is in the group | Use Global for role groups, Domain Local for resource groups |
| Delegation not working | Help desk still cannot reset passwords | Use dsacls to verify the ACE exists on the OU |
| AD Recycle Bin not enabled | Accidentally deleted users unrecoverable | Enable-ADOptionalFeature before first user creation |

## 10. Best practices

- Enable the AD Recycle Bin immediately after domain creation: `Enable-ADOptionalFeature 'Recycle Bin Feature' -Scope ForestOrConfigurationSet -Target "corp.brewbase.test"`
- Validate CSV data before creating accounts (check for duplicates, required fields)
- Never add individual user accounts directly to Domain Local resource groups — use AGDLP
- Document all OU delegations in a delegation register; audit quarterly with Get-Acl on the OU

## 11. Knowledge check

1. What is the AGDLP pattern and why does it simplify access management?
2. What is the difference between a Global group and a Domain Local group?
3. How do you bulk-create AD users from a CSV file?
4. What PowerShell cmdlet unlocks a locked AD user account?
5. What event ID on a domain controller indicates an account lockout?
6. What does the AD Recycle Bin feature allow you to do?
7. How do you delegate password reset rights to a group on a specific OU without using dsacls GUI?
8. What cmdlet finds all accounts with expired passwords?

## 12. Practical assignment

1. Create the OU structure for Brewbase: Shops, Head Office, Servers, Service Accounts.
2. Create a CSV with 5 fictitious staff (FirstName, LastName, Username, Department, OU path) and import them.
3. Create GG-Managers (Global) and DL-Managers-Share-Modify (Domain Local). Add two users to GG-Managers and nest it in the DL group.
4. Lock one of the imported accounts by trying to log on with the wrong password 5 times. Then unlock it with Unlock-ADAccount.

## 13. Lesson summary

The ActiveDirectory PowerShell module (New-ADUser, Get-ADUser, New-ADGroup, etc.) handles bulk provisioning from CSV efficiently. The AGDLP pattern keeps access management clean: Global groups collect users by role; Domain Local groups are assigned to resources; role groups are nested into resource groups. OU delegation gives the help desk only the rights they need. The four common logon failures — disabled, locked, expired, wrong OU — each have a specific PowerShell diagnostic command.

## 14. Further learning

- Microsoft: ActiveDirectory module reference — learn.microsoft.com/powershell/module/activedirectory
- Microsoft: AGDLP best practices — search "AGDLP best practices Microsoft"
- Course C07: Advanced PowerShell for scripting bulk AD operations
