# LAB06 — A shared drive for shop managers

## Goal

Add a data disk to APP01, format it NTFS, create a Managers share with encryption and ABE, apply group-based NTFS permissions, and enable shadow copies. Verify that a Managers group member can write, a regular staff member can only read, and a deleted file can be recovered from Previous Versions.

## Prerequisites

- Lab estate from LAB02 is running
- APP01 accessible as Administrator
- Note: Full access testing requires domain users (created in LAB09/LAB10). Record the NTFS ACLs now; test permissions after joining the domain.

## Parts

### Part 1 — Add and format a data disk on APP01

```powershell
# On the Hyper-V host: add a 20 GB disk to APP01
New-VHD -Path "C:\VMs\APP01-Data.vhdx" -SizeBytes 20GB -Dynamic
Add-VMHardDiskDrive -VMName "APP01" -Path "C:\VMs\APP01-Data.vhdx"
```

On APP01:

```powershell
$disk = Get-Disk | Where-Object PartitionStyle -eq RAW
Initialize-Disk -Number $disk.Number -PartitionStyle GPT
$part = New-Partition -DiskNumber $disk.Number -UseMaximumSize -DriveLetter D
Format-Volume -DriveLetter D -FileSystem NTFS -NewFileSystemLabel "Data" -Confirm:$false
Get-Volume -DriveLetter D
```

### Part 2 — Create the Managers folder and set NTFS permissions

```powershell
$path = "D:\Managers"
New-Item -ItemType Directory -Path $path

$acl = Get-Acl $path
$acl.SetAccessRuleProtection($true, $false)   # Disable inheritance; don't copy rules

$rules = @(
    [System.Security.AccessControl.FileSystemAccessRule]::new("BUILTIN\Administrators","FullControl","ContainerInherit,ObjectInherit","None","Allow"),
    [System.Security.AccessControl.FileSystemAccessRule]::new("NT AUTHORITY\SYSTEM","FullControl","ContainerInherit,ObjectInherit","None","Allow")
    # Note: add CORP\Managers after domain is joined (LAB10)
)
foreach ($rule in $rules) { $acl.AddAccessRule($rule) }
Set-Acl -Path $path -AclObject $acl
```

### Part 3 — Create the SMB share

```powershell
New-SmbShare -Name "Managers" -Path "D:\Managers" -EncryptData $true -FolderEnumerationMode AccessBased -CachingMode None
Grant-SmbShareAccess -Name "Managers" -AccountName "Everyone" -AccessRight Full -Force

# Verify
Get-SmbShare -Name "Managers" | Select-Object Name, Path, EncryptData, FolderEnumerationMode
Get-SmbShareAccess -Name "Managers"
```

### Part 4 — Verify SMB1 is disabled

```powershell
Get-SmbServerConfiguration | Select-Object EnableSMB1Protocol
# Expected: False
```

### Part 5 — Enable Volume Shadow Copies

```powershell
# Enable VSS schedule for D: (run as Administrator on APP01)
vssadmin add shadowstorage /for=D: /on=D: /maxsize=10%
# Create a manual shadow copy to test
vssadmin create shadow /for=D:
vssadmin list shadows /for=D:
```

### Part 6 — Test shadow copy recovery

```powershell
# Create a test file, then delete it
New-Item -Path "D:\Managers\test-recovery.txt" -Value "Important data" -Force
Remove-Item "D:\Managers\test-recovery.txt"

# List shadow copies and find the volume name
vssadmin list shadows /for=D:
# Note the shadow copy volume path (e.g. \\?\GLOBALROOT\Device\HarddiskVolumeShadowCopy1)

# Recover the file
$shadowPath = "\\?\GLOBALROOT\Device\HarddiskVolumeShadowCopy1"
Copy-Item "$shadowPath\Managers\test-recovery.txt" "D:\Managers\test-recovery-restored.txt"
```

## Validation

```powershell
# Share exists with encryption
(Get-SmbShare -Name "Managers").EncryptData -eq $true

# NTFS permissions set (Administrators have Full Control)
(Get-Acl "D:\Managers").Access | Where-Object IdentityReference -match "Administrators"

# SMB1 is disabled
-not (Get-SmbServerConfiguration).EnableSMB1Protocol

# Shadow copy exists
(vssadmin list shadows /for=D:) -match "Shadow Copy Volume"
```

## Cleanup

```powershell
Remove-SmbShare -Name "Managers" -Confirm:$false
Remove-Item "D:\Managers" -Recurse -Force -ErrorAction SilentlyContinue
# Leave the data disk formatted for use in later labs
```

## Review checklist

- [ ] D: volume formatted as NTFS with label "Data"
- [ ] Managers SMB share created with EncryptData = True and FolderEnumerationMode = AccessBased
- [ ] NTFS permissions: Administrators and SYSTEM have Full Control; no other default permissions
- [ ] SMB1 is disabled (EnableSMB1Protocol = False)
- [ ] At least one shadow copy created on D:
- [ ] File recovery from shadow copy demonstrated
