function Get-BrewDiskInfo {
    <#
    .SYNOPSIS
        Returns total size, free space and free percentage for the drive that holds a path. Wrapped so tests can mock it.
    #>
    [CmdletBinding()]
    param([string]$Path = [IO.Path]::GetTempPath())
    $root = [IO.Path]::GetPathRoot([IO.Path]::GetFullPath($Path))
    $drive = New-Object System.IO.DriveInfo -ArgumentList $root
    [pscustomobject]@{
        Root        = $root
        TotalBytes  = $drive.TotalSize
        FreeBytes   = $drive.AvailableFreeSpace
        FreePercent = [math]::Round(100 * $drive.AvailableFreeSpace / $drive.TotalSize, 1)
    }
}
