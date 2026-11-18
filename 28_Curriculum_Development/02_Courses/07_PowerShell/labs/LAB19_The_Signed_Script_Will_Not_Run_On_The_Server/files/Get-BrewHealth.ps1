#Requires -Version 5.1
# Lab script 1: reports the machine name and free space on the system drive. Read-only.
[CmdletBinding()]
param()
$drive = Get-PSDrive -Name ($env:SystemDrive.TrimEnd(':'))
[pscustomobject]@{
    Host         = [Environment]::MachineName
    FreeGB       = [math]::Round($drive.Free / 1GB, 1)
    CheckedAtUtc = (Get-Date).ToUniversalTime().ToString('s')
}
