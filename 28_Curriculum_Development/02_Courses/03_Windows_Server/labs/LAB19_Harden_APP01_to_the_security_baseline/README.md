# LAB19 — Harden APP01 to the security baseline

## Goal

Apply a security hardening checklist to APP01: enable LAPS, disable SMBv1, require SMB signing, disable the Print Spooler, and enable audit policy. A validation script checks each control and reports pass/fail.

## Prerequisites

- corp.brewbase.test domain built (LAB09)
- APP01 joined to the domain
- Schema Admin access for LAPS schema update (run as the lab domain admin)

## Parts

### Part 1 — Enable Windows LAPS

```powershell
# On DC01 (run once per domain — requires Schema Admins)
Update-LapsADSchema

# Grant APP01 permission to write its own LAPS password
Set-LapsADComputerSelfPermission -Identity "OU=Servers,DC=corp,DC=brewbase,DC=test"

# Grant the lab admin permission to read LAPS passwords
Set-LapsADReadPasswordPermission -Identity "OU=Servers,DC=corp,DC=brewbase,DC=test" -AllowedPrincipals "CORP\Domain Admins"

# Create LAPS GPO (Computer Config → Admin Templates → System → LAPS)
$gpo = New-GPO -Name "Servers-LAPS"
New-GPLink -Name "Servers-LAPS" -Target "OU=Servers,DC=corp,DC=brewbase,DC=test"
# Configure in GPMC: Back up to Active Directory, 20-char password, 30-day rotation
```

### Part 2 — Apply to APP01

```powershell
# On APP01 — force GPO refresh to apply LAPS
gpupdate /force

# Force LAPS to generate a password immediately
Invoke-LapsPolicyProcessing

# Read the password from DC01
Get-LapsADPassword -Identity APP01 -AsPlainText
```

### Part 3 — Disable SMBv1 and require SMB signing

```powershell
# On APP01
Set-SmbServerConfiguration -EnableSMB1Protocol $false -Force
Set-SmbServerConfiguration -RequireSecuritySignature $true -Force
Set-SmbClientConfiguration -RequireSecuritySignature $true -Force

# Verify
Get-SmbServerConfiguration | Select-Object EnableSMB1Protocol, RequireSecuritySignature
```

### Part 4 — Disable Print Spooler

```powershell
# On APP01
Stop-Service -Name Spooler -Force
Set-Service -Name Spooler -StartupType Disabled

# Verify
Get-Service -Name Spooler | Select-Object Status, StartType
```

### Part 5 — Enable audit policy

```powershell
# On APP01
auditpol /set /subcategory:"Logon" /success:enable /failure:enable
auditpol /set /subcategory:"Account Lockout" /success:enable /failure:enable
auditpol /set /subcategory:"Logoff" /success:enable
auditpol /set /subcategory:"Privilege Use" /failure:enable

# Verify
auditpol /get /category:* | Select-String "Logon|Lockout|Privilege"
```

### Part 6 — Validation

```powershell
# Run from DC01 or APP01

Write-Host "--- APP01 Security Hardening Checklist ---"

# Check LAPS password exists
$laps = Get-LapsADPassword -Identity APP01 -AsPlainText -ErrorAction SilentlyContinue
if ($laps) { Write-Host "[PASS] LAPS password exists: $($laps.Password.Substring(0,4))..." }
else        { Write-Warning "[FAIL] LAPS password not found" }

# Check SMBv1 disabled
$smb1 = Invoke-Command -ComputerName APP01 -ScriptBlock { (Get-SmbServerConfiguration).EnableSMB1Protocol }
if (-not $smb1) { Write-Host "[PASS] SMBv1 disabled" }
else             { Write-Warning "[FAIL] SMBv1 still enabled" }

# Check SMB signing required
$sign = Invoke-Command -ComputerName APP01 -ScriptBlock { (Get-SmbServerConfiguration).RequireSecuritySignature }
if ($sign) { Write-Host "[PASS] SMB signing required" }
else        { Write-Warning "[FAIL] SMB signing not required" }

# Check Print Spooler disabled
$spool = Invoke-Command -ComputerName APP01 -ScriptBlock { (Get-Service Spooler).Status }
if ($spool -eq "Stopped") { Write-Host "[PASS] Print Spooler stopped" }
else                       { Write-Warning "[FAIL] Print Spooler running" }

# Check audit policy
$audit = Invoke-Command -ComputerName APP01 -ScriptBlock { auditpol /get /subcategory:"Logon" }
if ($audit -match "Success and Failure") { Write-Host "[PASS] Logon auditing enabled (success and failure)" }
else                                      { Write-Warning "[FAIL] Logon auditing not fully enabled" }
```

## Review checklist

- [ ] AD schema updated for Windows LAPS
- [ ] LAPS GPO created and linked to Servers OU
- [ ] APP01 LAPS password retrievable from DC01
- [ ] SMBv1 disabled on APP01
- [ ] SMB signing required on APP01 (server and client)
- [ ] Print Spooler stopped and disabled on APP01
- [ ] Logon audit policy enabled (success and failure)
- [ ] Validation script shows all PASS
