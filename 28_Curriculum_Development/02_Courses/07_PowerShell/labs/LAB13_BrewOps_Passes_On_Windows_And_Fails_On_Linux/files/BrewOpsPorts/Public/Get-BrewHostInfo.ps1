function Get-BrewHostInfo {
    [CmdletBinding()]
    param()
    # FAULT: Get-WmiObject exists only in Windows PowerShell 5.1
    $os = Get-WmiObject -Class Win32_OperatingSystem
    [pscustomobject]@{ OS = $os.Caption; Name = $env:COMPUTERNAME }
}
