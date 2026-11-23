# L06 Knowledge Check — Answers

1. **What partition table format should you use for a new data disk on Windows Server 2025?**
   GPT (GUID Partition Table). GPT supports disks larger than 2 TB, more than four primary partitions, and is required for UEFI boot. MBR (Master Boot Record) is the legacy format and should only be used for compatibility with older systems that require it.

2. **What is the difference between NTFS permissions and share permissions?**
   NTFS permissions are enforced by the file system on every access — local or network. Share permissions are enforced only when a file is accessed over the network through an SMB share. Local users and processes are never subject to share permissions. The effective access for a network user is the intersection (more restrictive) of share permissions and NTFS permissions.

3. **Why is it best practice to set share permissions to Everyone:Full Control?**
   Because managing two overlapping permission sets (share and NTFS) is complex and error-prone, and NTFS permissions are always enforced regardless of access method. By giving share permissions full control to Everyone, you remove the share layer from the equation and manage all access through the well-understood NTFS ACL, which applies consistently to both local and network access.

4. **What cmdlet creates an SMB share with encryption enabled?**
   `New-SmbShare -Name "Managers" -Path "D:\Managers" -EncryptData $true`. The -EncryptData parameter requires the client to negotiate SMB 3.x encryption for the session. Access is denied if the client does not support SMB 3 encryption.

5. **What does Access-Based Enumeration do?**
   ABE hides files and folders in a share from users who do not have at least Read permission on those items. Without ABE, a user can see the names of all files and folders in a share even if they cannot open them. Enable with `-FolderEnumerationMode AccessBased` on New-SmbShare.

6. **How do you verify that SMB1 is disabled on a server?**
   `Get-SmbServerConfiguration | Select-Object EnableSMB1Protocol` — the value should be False. Also check: `Get-WindowsOptionalFeature -Online -FeatureName SMB1Protocol` — State should be Disabled. On Windows Server 2025, SMB1 is disabled by default and the feature is not installed.

7. **What is the purpose of Volume Shadow Copies?**
   VSS creates point-in-time, block-level snapshots of a volume that allow users to recover previous versions of files and folders without administrator assistance (via the "Previous Versions" tab in File Explorer). Shadow copies are stored on the same volume in a hidden system folder and are created on a schedule (typically twice daily).

8. **What are the three Storage module cmdlets needed to prepare a raw disk for use?**
   Initialize-Disk (writes the GPT partition table), New-Partition (creates one or more partitions), and Format-Volume (applies a file system such as NTFS or ReFS and assigns a label). The Get-Disk cmdlet is used first to identify the disk number, making it a fourth essential cmdlet in practice.
