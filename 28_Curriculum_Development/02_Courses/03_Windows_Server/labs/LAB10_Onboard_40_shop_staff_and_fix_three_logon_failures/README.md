# LAB10 — Onboard 40 shop staff and fix three logon failures

## Goal

Import 40 Brewbase staff from a CSV into an OU structure by region and role. Create AGDLP groups for the Managers share. Delegate password resets to a HelpDesk group. Then a fault script breaks three accounts in different ways; diagnose and fix each using PowerShell evidence.

## Prerequisites

- corp.brewbase.test domain built (LAB09 complete)
- L10 lesson completed

## Parts

### Part 1 — Create OU structure

```powershell
$base = "DC=corp,DC=brewbase,DC=test"
"Shops","Head Office","Servers","Service Accounts" | ForEach-Object {
    New-ADOrganizationalUnit -Name $_ -Path $base -ProtectedFromAccidentalDeletion $true
}
New-ADOrganizationalUnit -Name "North" -Path "OU=Shops,$base"
New-ADOrganizationalUnit -Name "South" -Path "OU=Shops,$base"
```

### Part 2 — Create the CSV and import users

Create `C:\Scripts\brewbase_staff.csv` with 40 rows (use a spreadsheet or the sample provided). Required columns: FirstName, LastName, Username, Department, Region.

```powershell
Import-Csv "C:\Scripts\brewbase_staff.csv" | ForEach-Object {
    $ou = "OU=$($_.Region),OU=Shops,DC=corp,DC=brewbase,DC=test"
    New-ADUser -SamAccountName $_.Username -Name "$($_.FirstName) $($_.LastName)" `
        -GivenName $_.FirstName -Surname $_.LastName -Department $_.Department `
        -Path $ou -AccountPassword (ConvertTo-SecureString "Welcome@2026!" -AsPlainText -Force) `
        -ChangePasswordAtLogon $true -Enabled $true
}

# Verify count
(Get-ADUser -Filter * -SearchBase "OU=Shops,DC=corp,DC=brewbase,DC=test").Count
```

### Part 3 — AGDLP groups and Managers share access

```powershell
$ho = "OU=Head Office,DC=corp,DC=brewbase,DC=test"
New-ADGroup -Name "GG-Managers" -GroupScope Global -GroupCategory Security -Path $ho
New-ADGroup -Name "DL-Managers-Share-Modify" -GroupScope DomainLocal -GroupCategory Security -Path $ho
New-ADGroup -Name "GG-HelpDesk" -GroupScope Global -GroupCategory Security -Path $ho

# Add managers to GG-Managers (use two of your imported usernames)
Add-ADGroupMember -Identity "GG-Managers" -Members "user01","user02"
Add-ADGroupMember -Identity "DL-Managers-Share-Modify" -Members "GG-Managers"
```

### Part 4 — Delegate password reset to HelpDesk

```powershell
# Add a helpdesk user
New-ADUser -SamAccountName "helpdesk1" -Name "HelpDesk User1" -Path $ho `
    -AccountPassword (ConvertTo-SecureString "P@ss2026!" -AsPlainText -Force) -Enabled $true
Add-ADGroupMember -Identity "GG-HelpDesk" -Members "helpdesk1"

# Delegate password reset on the Shops OU
dsacls "OU=Shops,DC=corp,DC=brewbase,DC=test" /G "CORP\GG-HelpDesk:CA;Reset Password;user"
dsacls "OU=Shops,DC=corp,DC=brewbase,DC=test" /G "CORP\GG-HelpDesk:WP;lockoutTime;user"
```

### Part 5 — Fault injection and diagnosis

The instructor or scenario script breaks three accounts:
- **Fault A:** One account is disabled
- **Fault B:** One account is locked out
- **Fault C:** One account has an expired password

Diagnose:

```powershell
# Find disabled accounts in Shops OU
Get-ADUser -Filter {Enabled -eq $false} -SearchBase "OU=Shops,DC=corp,DC=brewbase,DC=test"

# Find locked accounts
Search-ADAccount -LockedOut | Where-Object DistinguishedName -match "Shops"

# Find expired passwords
Search-ADAccount -PasswordExpired | Where-Object DistinguishedName -match "Shops"
```

Fix each fault:
```powershell
Enable-ADAccount -Identity "fault_a_user"
Unlock-ADAccount -Identity "fault_b_user"
Set-ADAccountPassword -Identity "fault_c_user" -Reset -NewPassword (ConvertTo-SecureString "NewP@ss2026!" -AsPlainText -Force)
Set-ADUser -Identity "fault_c_user" -ChangePasswordAtLogon $true
```

## Validation

```powershell
# 40 users imported
(Get-ADUser -Filter * -SearchBase "OU=Shops,DC=corp,DC=brewbase,DC=test").Count -eq 40

# Groups exist
Get-ADGroup -Filter "Name -like 'GG-*' -or Name -like 'DL-*'" | Select-Object Name, GroupScope

# All three faults fixed
(Get-ADUser -Filter {Enabled -eq $false} -SearchBase "OU=Shops,DC=corp,DC=brewbase,DC=test").Count -eq 0
(Search-ADAccount -LockedOut | Where-Object DistinguishedName -match "Shops").Count -eq 0
```

## Cleanup

The users and groups created in this lab are used in subsequent lessons. Keep them. The lab is complete when all three logon failures are fixed and the validation script passes.

## Review checklist

- [ ] OU structure created: Shops/North, Shops/South, Head Office, Servers, Service Accounts
- [ ] 40 users imported from CSV into correct OUs
- [ ] GG-Managers, DL-Managers-Share-Modify, GG-HelpDesk groups created
- [ ] HelpDesk delegation verified on Shops OU
- [ ] All three account faults diagnosed and fixed
- [ ] Validation shows 0 disabled/locked/expired accounts in Shops OU
