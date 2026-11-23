# L06 Knowledge Check — Hints

1. The two partition table formats are GPT and MBR. Which one is required for disks larger than 2 TB and for UEFI systems?

2. Think about where each type of permission is checked. One is always checked; the other only applies when accessing through the network.

3. If share permissions are the more restrictive set, they complicate access control. What happens if you remove them from the equation by making them fully permissive?

4. New-SmbShare creates a share. Look at its parameters for data protection options.

5. "Enumeration" means listing. "Access-Based" means based on what the user can access. What would hiding items do for a user who cannot read them?

6. Get-SmbServerConfiguration returns SMB server settings as an object. SMB1 is a legacy protocol with a named property in that object.

7. "Shadow" copies are like a shadow of the volume at a point in time. The Windows feature that enables file version history is in the VSS family. How does it help end users?

8. The four steps are: discover the disk (Get-*), write the partition table (Initialize-*), create a partition (New-*), and apply a file system (Format-*).
