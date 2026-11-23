# L04 Knowledge Check — Solutions

1. PowerShell pipelines pass .NET objects. Each object has typed properties (strings, integers, DateTime values, arrays) and methods. Because properties have names and types, cmdlets downstream in the pipeline can access them reliably without splitting strings or using regular expressions — the approach required by bash pipes which carry plain text.

2. Where-Object is a row filter: `Where-Object Status -eq Running` discards every object whose Status property is not "Running". Select-Object is a column picker: `Select-Object Name, Status` retains the Name and Status properties but discards all other properties from each object. Use Where-Object before Select-Object in the pipeline so filtering happens on the full objects before properties are discarded.

3. `Get-CimInstance -ClassName Win32_OperatingSystem` retrieves OS information using the CIM standard over WS-Management. For remote queries: `Get-CimInstance -ComputerName DC01 -ClassName Win32_OperatingSystem`. CIM sessions (`New-CimSession`) are more efficient when querying several properties from the same target.

4. `Update-Help -Force` downloads and installs the latest help files. The `-Force` flag updates even if help was recently updated. Run this in an elevated PowerShell session on each server after installation, and periodically to keep help current. Offline environments can use `Save-Help` to download to a share and `Update-Help -SourcePath` to install from it.

5. Get-WmiObject uses DCOM (Distributed Component Object Model), which requires Windows-specific COM infrastructure. PowerShell 7 runs on Linux and macOS where DCOM is not available. CIM cmdlets use WS-Management (the same WinRM transport that PSRemoting uses), which is an open standard supported on all platforms. For this reason, Microsoft deprecated Get-WmiObject in PS7 and recommends Get-CimInstance for all new code.

6. `-NoTypeInformation` suppresses the `#TYPE System.Management.Automation.PSCustomObject` header line. Example: `Get-Service | Select-Object Name, Status | Export-Csv services.csv -NoTypeInformation`. In PowerShell 7, `-NoTypeInformation` is the default for Export-Csv; in Windows PowerShell 5.1 it must be specified explicitly.

7. Format-Table (and Format-List, Format-Wide) produce Microsoft.PowerShell.Commands.Internal.Format.FormatStartData objects — internal rendering objects that display as text in the console. If you pipe these to Export-Csv, you get CSV rows describing the formatting instructions, not the original data. Always keep Format-* cmdlets as the last command in a pipeline, used only for display purposes.

8. The ActiveDirectory module for AD DS management, the Group Policy module, and certain security audit cmdlets depend on Windows-specific COM objects or ADSI. Run `Import-Module ActiveDirectory -UseWindowsPowerShell` in PowerShell 7 to redirect those calls through a compatibility shim to Windows PowerShell 5.1. This works for most administrative tasks but adds latency and is a workaround, not a permanent solution.
