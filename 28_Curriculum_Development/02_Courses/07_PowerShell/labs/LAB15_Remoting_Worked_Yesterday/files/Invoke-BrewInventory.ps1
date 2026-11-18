# Runs one inventory command on every target and prints one row per host. Needs PowerShell 7 on the client.
# Linux is reached over SSH; Windows over WinRM (default) or SSH (-WindowsTransport SSH). One Invoke-Command covers both session types.
# Usage: pwsh ./Invoke-BrewInventory.ps1 -LinuxHost ubu1 -LinuxUser brew -WindowsHost win1 -WindowsUser Administrator -KeyFile ~/.ssh/id_ed25519
param(
    [Parameter(Mandatory)][string]$LinuxHost, [Parameter(Mandatory)][string]$LinuxUser,
    [Parameter(Mandatory)][string]$WindowsHost, [Parameter(Mandatory)][string]$WindowsUser,
    [Parameter(Mandatory)][string]$KeyFile,
    [ValidateSet('WinRM', 'SSH')][string]$WindowsTransport = 'WinRM'
)
$ErrorActionPreference = 'Stop'
$sessions = @(
    New-PSSession -HostName $LinuxHost   -UserName $LinuxUser   -KeyFilePath $KeyFile
    if ($WindowsTransport -eq 'SSH') { New-PSSession -HostName $WindowsHost -UserName $WindowsUser -KeyFilePath $KeyFile }
    else { New-PSSession -ComputerName $WindowsHost }
)
try {
    Invoke-Command -Session $sessions -ScriptBlock {
        [pscustomobject]@{
            Host       = [Environment]::MachineName
            OS         = [System.Runtime.InteropServices.RuntimeInformation]::OSDescription
            PSVersion  = $PSVersionTable.PSVersion.ToString()
            Uptime     = if ($IsLinux) { [timespan]::FromSeconds([double]((Get-Content /proc/uptime) -split ' ')[0]) } else { (Get-Date) - (Get-CimInstance Win32_OperatingSystem).LastBootUpTime }   # $IsLinux, not $IsWindows: a WinRM session may be 5.1, where neither exists
        }
    } | Select-Object PSComputerName, Host, OS, PSVersion, @{ n = 'UptimeHours'; e = { [math]::Round($_.Uptime.TotalHours, 1) } } | Format-Table -AutoSize
} finally {
    $sessions | Remove-PSSession
}
