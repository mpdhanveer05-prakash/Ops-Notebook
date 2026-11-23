---
id: C03-L04
title: "PowerShell for administrators"
course: C03
module: C03-M2
lesson_number: 4
status: draft
validated_on: null
level: beginner
type: hands-on
estimated_minutes: 150
---

# PowerShell for administrators

## 1. Lesson introduction

PowerShell is the administrative language of Windows Server. Every role you configure in this course — Active Directory, DNS, DHCP, IIS, Windows Defender Firewall — has a PowerShell module. GUI tools are often wrappers around PowerShell commands. This lesson covers the PowerShell skills you need to administer servers effectively: discovering cmdlets, navigating the pipeline, querying system information with CIM, and choosing between Windows PowerShell 5.1 and PowerShell 7.

This is not a PowerShell language course (C07 covers the language in depth). This is a focused toolkit for the working server administrator.

## 2. Prerequisites

| You need to be able to... | Taught in |
|---|---|
| Open a PowerShell prompt on Windows Server | C03-L03 |
| Explain what a process and a service are on Windows | C01-L17 |

## 3. Learning objectives

After this lesson you will be able to:

- Find and learn cmdlets with Get-Command, Get-Help, and Get-Member instead of searching the web
- Filter, sort, select, and export objects in the pipeline to answer administrative questions
- Query system information with CIM cmdlets instead of deprecated WMIC
- Explain when to use Windows PowerShell 5.1 versus PowerShell 7 on a server

## 4. Conceptual explanation

### The pipeline

PowerShell passes objects — not text — between commands. When you run `Get-Service | Where-Object Status -eq Running`, Get-Service emits ServiceController objects. Where-Object filters them, keeping only running ones. Select-Object picks the properties you want. No text parsing is needed.

### Discovery with Get-Command and Get-Help

Before searching the web, search PowerShell itself. `Get-Command -Verb Get -Noun *Service*` finds all cmdlets with "Service" in the noun. `Get-Help Start-Service -Examples` shows usage examples. `Update-Help` downloads the latest help files.

### CIM vs WMIC

WMIC (Windows Management Instrumentation Command-line) is deprecated and will be removed in a future Windows release. Its replacement is the CIM cmdlets: Get-CimInstance, Invoke-CimMethod, and Get-CimClass. CIM cmdlets support both local and remote queries natively.

### Windows PowerShell 5.1 vs PowerShell 7

| Feature | Windows PowerShell 5.1 | PowerShell 7 |
|---|---|---|
| Ships with Windows | Yes | No (install separately) |
| .NET | .NET Framework | .NET 8+ |
| Cross-platform | Windows only | Windows, Linux, macOS |
| Module compatibility | Full WS module support | Some modules still need 5.1 |
| Active development | No (security fixes only) | Yes |

Install PowerShell 7 side by side with `winget install Microsoft.PowerShell`. Use it for new scripts. Certain Windows Server modules (some AD DS module functions) may still require 5.1.

### Key terms

| Term | Definition |
|---|---|
| Cmdlet | A compiled PowerShell command following Verb-Noun naming |
| Pipeline | The mechanism that passes objects between cmdlets |
| CIM | Common Information Model; successor to WMI for system queries |
| PSDrive | A PowerShell abstraction over data stores (filesystem, registry, certificate store) |
| Module | A package of cmdlets, functions, and types loaded into a session |

## 5. Architecture and working principles

```mermaid
%% C03-D17
graph LR
    CMD["Get-Service"]
    WO["Where-Object\nStatus -eq Running"]
    SO["Select-Object\nName, Status"]
    EC["Export-Csv\nreport.csv"]
    CMD -->|ServiceController objects| WO
    WO -->|filtered objects| SO
    SO -->|selected properties| EC
```

Objects flow left to right through the pipeline. Each cmdlet receives objects, processes them, and emits new objects. The pipeline never converts to text until Out-String or Write-Host is called.

## 6. Real-world engineering examples

**Brewbase audit:** An administrator needs a report of all services running as LocalSystem on APP01 (a security risk — services should use least-privilege accounts). The pipeline makes this a one-liner:

```powershell
Get-CimInstance Win32_Service | Where-Object StartName -eq "LocalSystem" |
  Select-Object Name, DisplayName, StartMode | Export-Csv "C:\Reports\localsystem_svcs.csv" -NoTypeInformation
```

**Remote CIM query:** Instead of logging on to each server, the administrator queries all three servers at once:

```powershell
"DC01","DC02","APP01" | ForEach-Object {
    Get-CimInstance -ComputerName $_ -ClassName Win32_OperatingSystem |
      Select-Object CSName, Caption, LastBootUpTime
}
```

## 7. Technical demonstration

### Discover and learn a cmdlet

```powershell
# Find all cmdlets related to scheduled tasks
Get-Command -Noun ScheduledTask

# Learn how to register a task
Get-Help Register-ScheduledTask -Examples

# Explore the object properties returned
Get-ScheduledTask | Get-Member
```

### Filter and sort in the pipeline

```powershell
# Services that are stopped but set to start automatically
Get-Service | Where-Object { $_.Status -eq 'Stopped' -and $_.StartType -eq 'Automatic' } |
  Select-Object Name, DisplayName, StartType | Sort-Object Name
```

### CIM system information queries

```powershell
# OS information
Get-CimInstance -ClassName Win32_OperatingSystem | Select-Object Caption, Version, LastBootUpTime

# Disk space
Get-Volume | Where-Object DriveType -eq Fixed | Select-Object DriveLetter, Size, SizeRemaining

# CPU and memory summary
Get-ComputerInfo -Property CsProcessors, CsTotalPhysicalMemory, OsLastBootUpTime
```

### Export to CSV and HTML

```powershell
Get-Service | Select-Object Name, Status, StartType |
  Export-Csv "C:\Reports\services.csv" -NoTypeInformation

Get-Volume | ConvertTo-Html -Title "Disk Report" | Out-File "C:\Reports\disks.html"
```

## 8. Hands-on lab

**Lab C03-LAB04:** Inventory the lab estate with one script.

See `labs/LAB04_Inventory_the_lab_estate_with_one_script/README.md`.

**Goal:** Write a script that collects OS version, uptime, disk free space, IP configuration, and installed roles from every lab server and exports an HTML and CSV report. The validation compares the report with known lab values.

## 9. Common mistakes and troubleshooting

| Mistake | Symptom | Fix |
|---|---|---|
| Using WMIC | Deprecation warning; not future-proof | Replace with Get-CimInstance |
| Forgetting -NoTypeInformation on Export-Csv | First CSV row is a type annotation | Always use -NoTypeInformation |
| Piping to Format-Table then further cmdlets | Objects become text; downstream cmdlets fail | Never pipe Format-* output to other cmdlets; it is display-only |
| Running Get-Help with no help installed | Returns only syntax summary | Run Update-Help first (requires internet) |
| Confusing Select-Object and Where-Object | Wrong results or errors | Select-Object picks properties; Where-Object filters rows |

## 10. Best practices

- Run `Update-Help` after installing PowerShell 7 on a new server
- Use `Get-Member` to explore what properties and methods an object has before writing filter expressions
- Save frequently used queries as named functions in a profile script ($PROFILE)
- Prefer CIM cmdlets to WMI cmdlets (Get-WmiObject) — CIM is current; WMI cmdlets are deprecated in PS7
- Use -WhatIf and -Confirm on destructive cmdlets (Stop-Service, Remove-Item) before the real run

## 11. Knowledge check

1. What does the PowerShell pipeline pass between commands?
2. What is the difference between Select-Object and Where-Object?
3. Which cmdlet replaces WMIC for querying Windows system information?
4. What command downloads the latest PowerShell help files?
5. Why is Get-WmiObject deprecated in PowerShell 7?
6. What flag on Export-Csv prevents the type annotation from appearing as the first row?
7. Why should Format-Table output never be piped to another cmdlet?
8. When must you still use Windows PowerShell 5.1 instead of PowerShell 7 on a server?

## 12. Practical assignment

1. Use Get-Command to find the cmdlet that creates a local user account. Then use Get-Help to show its examples.
2. Write a one-liner that lists all automatic-start services that are currently stopped on the local machine.
3. Use Get-CimInstance to retrieve the OS caption, last boot time, and total physical memory on APP01.
4. Export the results of step 3 as both a CSV and an HTML file and open the HTML file in a browser.

## 13. Lesson summary

PowerShell passes objects through the pipeline, enabling powerful filter-sort-select-export patterns without text parsing. Get-Command and Get-Help replace web searches for cmdlet discovery. CIM cmdlets (Get-CimInstance) replace deprecated WMIC for system information. PowerShell 7 is the current, cross-platform version; install it alongside Windows PowerShell 5.1 and use it for new work, falling back to 5.1 only for Windows-specific modules that require it. These tools are used in every remaining lesson.

## 14. Further learning

- Microsoft: PowerShell documentation — learn.microsoft.com/powershell
- Book: *PowerShell 101* by Mike F. Robbins — free at leanpub.com
- Course C07: PowerShell scripting — full language reference for Windows Server automation
- Microsoft: PowerShell 5.1 vs 7 compatibility — search "PowerShell 7 Windows compatibility"
