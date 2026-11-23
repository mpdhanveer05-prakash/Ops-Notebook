---
id: C03-L06
title: "Disks, volumes and SMB file shares"
course: C03
module: C03-M2
lesson_number: 6
status: draft
validated_on: null
level: beginner
type: hands-on
estimated_minutes: 150
---

# Disks, volumes and SMB file shares

## 1. Lesson introduction

Windows Server file services underpin shared storage for every Brewbase office: the Managers share for daily reports, the till transaction backup folder, and the logs written by the inventory API. This lesson covers the full stack from raw disk to accessible share: initialising and formatting disks with the Storage module, applying NTFS permissions, creating SMB shares, and enabling shadow copies for self-service file recovery. You will also verify that SMB1 is absent — a critical security check.

## 2. Prerequisites

| You need to be able to... | Taught in |
|---|---|
| Use PowerShell to filter and select objects | C03-L04 |
| Understand what NTFS is as a file system | C03-L01 |

## 3. Learning objectives

After this lesson you will be able to:

- Initialise, partition, and format disks with Storage module cmdlets and choose between NTFS and ReFS
- Create SMB shares and combine share and NTFS permissions for the intended effective access
- Configure SMB signing and encryption and verify that SMB1 is absent
- Enable Volume Shadow Copies for user-level file recovery

## 4. Conceptual explanation

### Disk management

A new data disk appears as "raw" with no partition table. The workflow: Get-Disk to discover → Initialize-Disk to write a GPT partition table → New-Partition to create a partition → Format-Volume to apply a file system. Use the -UseMaximumSize switch on New-Partition for a single partition spanning the whole disk.

### NTFS vs ReFS

| Feature | NTFS | ReFS |
|---|---|---|
| Permissions and ACLs | Yes | Yes |
| Compression | Yes | No |
| Encryption (EFS) | Yes | No |
| Checksumming | No | Yes |
| Self-healing | No | Yes |
| Boot volume | Yes | No |
| Recommended use | General purpose | Large volumes, Storage Spaces |

### NTFS permissions and effective access

NTFS permissions are set on files and folders: Full Control, Modify, Read & Execute, Read, Write. Inheritance flows from parent to child. Use icacls for scripted permission management or Get-Acl and Set-Acl for PowerShell scripts.

### Share permissions vs NTFS permissions

Share permissions apply when a file is accessed over the network; NTFS permissions apply always (network and local). The effective access is the intersection (more restrictive) of the two. Best practice: set share permissions to "Everyone — Full Control" and control access entirely with NTFS permissions.

### Key terms

| Term | Definition |
|---|---|
| GPT | GUID Partition Table; modern partition format required for disks > 2 TB and UEFI boot |
| SMB | Server Message Block; the network file-sharing protocol used by Windows |
| ACL | Access Control List; the list of permissions on a file or folder |
| VSS | Volume Shadow Copy Service; enables point-in-time snapshots for recovery |
| ABE | Access-Based Enumeration; hides share contents that the user cannot access |

## 5. Architecture and working principles

```mermaid
%% C03-D05
graph TD
    NET[Network Client]
    SHARE[SMB Share\nShare Permissions]
    NTFS[NTFS Folder\nNTFS Permissions]
    FILE[File]
    NET -->|"Network access:\nshare permission evaluated first"| SHARE
    SHARE -->|"Most restrictive of\nshare AND NTFS"| NTFS
    NTFS --> FILE
    LOCAL[Local User\nLocal access]
    LOCAL -->|"NTFS only —\nshare permissions skipped"| NTFS
```

## 6. Real-world engineering examples

**Managers share:** The Brewbase Managers security group needs Modify on the `\\APP01\Managers` share. Regular staff should not see the share contents at all. Solution: share permissions = Everyone:Full Control, NTFS permissions = Managers:Modify, System:Full Control, Administrators:Full Control. Enable Access-Based Enumeration so staff cannot list the share.

**SMB1 audit:** A Brewbase security scan flagged SMB1 enabled on an old file server. SMB1 is used by WannaCry and NotPetya. Verification: `Get-SmbServerConfiguration | Select-Object EnableSMB1Protocol`. It should be False on all Windows Server 2025 systems (SMB1 is disabled by default).

## 7. Technical demonstration

### Initialise and format a data disk

```powershell
# Identify the new raw disk
Get-Disk | Where-Object PartitionStyle -eq RAW

# Initialise, partition, and format (disk number 1)
Initialize-Disk -Number 1 -PartitionStyle GPT
$part = New-Partition -DiskNumber 1 -UseMaximumSize -AssignDriveLetter
Format-Volume -DriveLetter $part.DriveLetter -FileSystem NTFS -NewFileSystemLabel "Data" -Confirm:$false

# Verify
Get-Volume -DriveLetter $part.DriveLetter
```

### Set NTFS permissions

```powershell
$path = "D:\Managers"
New-Item -ItemType Directory -Path $path
# Grant Managers group Modify; revoke default inheritance
$acl = Get-Acl $path
$acl.SetAccessRuleProtection($true, $false)   # Disable inheritance; don't copy existing rules
$rule = New-Object System.Security.AccessControl.FileSystemAccessRule("CORP\Managers","Modify","ContainerInherit,ObjectInherit","None","Allow")
$acl.AddAccessRule($rule)
$acl.AddAccessRule((New-Object System.Security.AccessControl.FileSystemAccessRule("SYSTEM","FullControl","ContainerInherit,ObjectInherit","None","Allow")))
$acl.AddAccessRule((New-Object System.Security.AccessControl.FileSystemAccessRule("Administrators","FullControl","ContainerInherit,ObjectInherit","None","Allow")))
Set-Acl -Path $path -AclObject $acl
```

### Create an SMB share

```powershell
New-SmbShare -Name "Managers" -Path "D:\Managers" -EncryptData $true -FolderEnumerationMode AccessBased
Grant-SmbShareAccess -Name "Managers" -AccountName "Everyone" -AccessRight Full -Force

# Verify
Get-SmbShare -Name "Managers"
Get-SmbShareAccess -Name "Managers"
```

### Verify SMB1 is disabled

```powershell
Get-SmbServerConfiguration | Select-Object EnableSMB1Protocol  # Should be False
Get-WindowsOptionalFeature -Online -FeatureName SMB1Protocol    # Should be Disabled
```

### Enable Volume Shadow Copies

```powershell
# Enable VSS on D:
$vol = Get-WmiObject -Class Win32_Volume -Filter "DriveLetter='D:'"
$schedule = "SCHTASKS /Create /SC WEEKLY /D MON,WED,FRI /ST 07:00 /TN ShadowCopy_D /TR "
# Simpler — use the VSSAdmin or the WAC Storage panel:
vssadmin create shadow /for=D:
vssadmin list shadows /for=D:
```

## 8. Hands-on lab

**Lab C03-LAB06:** A shared drive for shop managers.

See `labs/LAB06_A_shared_drive_for_shop_managers/README.md`.

**Goal:** Add a data disk to APP01, format it, create a Managers share with encryption, apply group-based NTFS permissions, and enable shadow copies. Verify that a manager can write, a staff member can only read, and a deleted file can be recovered.

## 9. Common mistakes and troubleshooting

| Mistake | Symptom | Fix |
|---|---|---|
| Share permissions too restrictive | Users get "Access denied" despite NTFS allowing access | Set share to Everyone:Full Control; use NTFS for access control |
| Disabling inheritance without copying rules | Administrators locked out | Copy existing ACEs before disabling inheritance: SetAccessRuleProtection($true, $true) |
| SMB encryption required but client does not support it | "Cannot connect to share" | Verify client OS supports SMB 3.x encryption; set RequireSecuritySignature as a step |
| Formatting with wrong allocation unit size | Performance issues for SQL or Hyper-V | Use 64 KB allocation units for SQL data volumes; default 4 KB for general use |
| Not enabling ABE | Hidden data visible to all | Set -FolderEnumerationMode AccessBased on New-SmbShare |

## 10. Best practices

- Set share permissions to Everyone:Full Control and control access entirely with NTFS ACLs
- Always enable SMB encryption (-EncryptData $true) on shares containing sensitive data
- Confirm SMB1 is disabled on every server: `Get-SmbServerConfiguration | Select-Object EnableSMB1Protocol`
- Enable Access-Based Enumeration to hide shares from users who cannot access them
- Schedule shadow copies at least twice a day; keep at least seven days of copies

## 11. Knowledge check

1. What partition table format should you use for a new data disk on Windows Server 2025?
2. What is the difference between NTFS permissions and share permissions?
3. Why is it best practice to set share permissions to Everyone:Full Control?
4. What cmdlet creates an SMB share with encryption enabled?
5. What does Access-Based Enumeration do?
6. How do you verify that SMB1 is disabled on a server?
7. What is the purpose of Volume Shadow Copies?
8. What are the three Storage module cmdlets needed to prepare a raw disk for use?

## 12. Practical assignment

1. Add a 20 GB virtual disk to APP01 and format it as NTFS with label "Data" on drive letter D.
2. Create a folder D:\Managers and apply the NTFS permissions described in the lesson (Managers:Modify, Administrators:Full Control, SYSTEM:Full Control, no other access).
3. Create the Managers SMB share with encryption enabled and Access-Based Enumeration.
4. Test access from CLIENT01 as a Managers group member (once you have AD in L09, revisit this lab).

## 13. Lesson summary

The Storage module cmdlets (Get-Disk, Initialize-Disk, New-Partition, Format-Volume) replace the Disk Management GUI for scripted storage provisioning. NTFS permissions control local and network access; share permissions apply only to network access. The effective access is the intersection of both. SMB encryption protects data in transit; SMB1 must be absent. Volume Shadow Copies enable user-level file recovery without administrator involvement.

## 14. Further learning

- Microsoft: Storage documentation — learn.microsoft.com/windows-server/storage
- Microsoft: SMB security enhancements — learn.microsoft.com/windows-server/storage/file-server/smb-security
- Course C24: Storage Spaces Direct and enterprise storage (advanced)
