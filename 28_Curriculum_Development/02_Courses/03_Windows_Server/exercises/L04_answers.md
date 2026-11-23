# L04 Knowledge Check — Answers

1. **What does the PowerShell pipeline pass between commands?**
   Objects — structured .NET objects with named properties and methods. No text parsing is needed. Each cmdlet receives the upstream objects, optionally processes them, and emits new or modified objects to the next cmdlet in the pipeline.

2. **What is the difference between Select-Object and Where-Object?**
   Where-Object filters rows — it keeps only objects that match a condition. Select-Object filters columns — it keeps only the named properties of each object (and can also limit the number of objects with -First/-Last). They can be combined: Where-Object first to narrow the rows, then Select-Object to narrow the properties.

3. **Which cmdlet replaces WMIC for querying Windows system information?**
   Get-CimInstance. It queries WMI classes using the CIM standard and supports both local queries and remote queries via -ComputerName. It also supports CIM sessions for efficiency when querying multiple properties from the same machine.

4. **What command downloads the latest PowerShell help files?**
   `Update-Help` run from an elevated PowerShell prompt. It downloads help files from the internet for all installed modules. Use `Update-Help -UICulture en-US` to force English help if the system locale differs.

5. **Why is Get-WmiObject deprecated in PowerShell 7?**
   Get-WmiObject uses the DCOM transport, which is Windows-only and has interoperability issues. In PowerShell 7, Microsoft replaced it with Get-CimInstance, which uses WS-Management (WinRM) for remote queries and is cross-platform. Get-WmiObject still works in Windows PowerShell 5.1 but not in PowerShell 7 on Linux or macOS.

6. **What flag on Export-Csv prevents the type annotation from appearing as the first row?**
   `-NoTypeInformation`. Without it, the first row of the CSV file is a comment line showing the full .NET type name of the objects, which breaks most CSV importers.

7. **Why should Format-Table output never be piped to another cmdlet?**
   Format-Table converts objects to formatted text strings for display. Once converted, the downstream cmdlet receives text, not the original objects. Any attempt to filter, sort, or export those results will fail or produce garbled output because the type information and property names are lost.

8. **When must you still use Windows PowerShell 5.1 instead of PowerShell 7 on a server?**
   When a module requires the .NET Framework or uses Windows-specific COM automation that is not available in PowerShell 7. Some Active Directory module functions that depend on ADSI (AD Service Interfaces) or specific Windows-only features may not work in PowerShell 7. Check module compatibility with `Import-Module <name> -UseWindowsPowerShell` as a workaround.
