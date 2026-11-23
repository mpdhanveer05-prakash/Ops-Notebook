# LAB11 — The till lockdown policy is not applying

## Goal

Create GPOs for shop tills (locked-down desktop, drive map, firewall rules) and a password policy. Link them, verify with gpresult. Then a fault script moves objects, adds a conflicting security filter, and disables a link. Use gpresult and the Group Policy operational log to find and fix each cause.

## Prerequisites

- corp.brewbase.test domain built (LAB09)
- Users and OUs from LAB10 exist
- GPMC installed on CLIENT01 or APP01 (from RSAT LAB03)

## Parts

### Part 1 — Create the GPOs

```powershell
# Password policy (linked to domain)
$passgpo = New-GPO -Name "Corp-PasswordPolicy"
Set-GPRegistryValue -Name "Corp-PasswordPolicy" `
    -Key "HKLM\System\CurrentControlSet\Services\Netlogon\Parameters" `
    -ValueName "MinimumPasswordLength" -Type DWord -Value 12
New-GPLink -Name "Corp-PasswordPolicy" -Target "DC=corp,DC=brewbase,DC=test"

# Till lockdown
$tillgpo = New-GPO -Name "Shops-TillLockdown" -Comment "Kiosk settings for shop tills"
Set-GPRegistryValue -Name "Shops-TillLockdown" `
    -Key "HKCU\Software\Microsoft\Windows\CurrentVersion\Policies\System" `
    -ValueName "DisableTaskMgr" -Type DWord -Value 1
New-GPLink -Name "Shops-TillLockdown" -Target "OU=Shops,DC=corp,DC=brewbase,DC=test"
```

### Part 2 — Verify GPO application

On CLIENT01 (logged on as a Shops user):

```powershell
gpupdate /force
gpresult /r
# Confirm "Shops-TillLockdown" appears in "Applied Group Policy Objects"
gpresult /h C:\Reports\gpreport.html /f
```

### Part 3 — Fault injection

The fault script does one or more of the following (provided by instructor):
- **Fault A:** Moves a Shops user to a different OU (outside the Shops OU)
- **Fault B:** Removes Authenticated Users from the till lockdown GPO security filter
- **Fault C:** Disables the GPO link on the Shops OU

### Part 4 — Diagnose the faults

```powershell
# From CLIENT01 as the affected user:
gpresult /r
# Look for "Shops-TillLockdown" in "The following GPOs were not applied because they were filtered out"
# Note the reason column

# Check the Group Policy operational log
Get-WinEvent -LogName "Microsoft-Windows-GroupPolicy/Operational" -MaxEvents 100 |
  Where-Object Message -match "Shops-TillLockdown|filtered|denied" |
  Select-Object TimeCreated, Id, Message | Format-List
```

**Fault A fix:** Move the user back to the correct OU: `Move-ADObject -Identity (Get-ADUser username) -TargetPath "OU=North,OU=Shops,DC=corp,DC=brewbase,DC=test"`

**Fault B fix:** Restore security filter in GPMC: add Authenticated Users with Read + Apply Group Policy.

**Fault C fix:** `Set-GPLink -Name "Shops-TillLockdown" -Target "OU=Shops,DC=corp,DC=brewbase,DC=test" -LinkEnabled Yes`

### Part 5 — Verify repair

```powershell
gpupdate /force
gpresult /r   # Confirm GPO is listed in Applied GPOs again
```

## Validation

```powershell
# GPO is linked and enabled
(Get-GPLink -Name "Shops-TillLockdown" | Where-Object GpoId -eq (Get-GPO "Shops-TillLockdown").Id).Enabled

# RSoP shows GPO applied (run from CLIENT01 as a Shops user)
gpresult /scope user /v | Select-String "Shops-TillLockdown"
```

## Cleanup

The GPOs are used in later labs (L16 adds firewall rules via GPO). Do not delete them. Remove any test objects created during fault injection diagnosis.

## Review checklist

- [ ] Corp-PasswordPolicy GPO created and linked to domain root
- [ ] Shops-TillLockdown GPO created with DisableTaskMgr setting
- [ ] GPO link to Shops OU verified with gpresult /r
- [ ] All three faults identified using gpresult evidence
- [ ] All three faults fixed and GPO applying again after gpupdate /force
