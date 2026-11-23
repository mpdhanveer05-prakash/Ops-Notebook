---
id: C03-L07
title: "Event Viewer and Windows logs"
course: C03
module: C03-M2
lesson_number: 7
status: draft
validated_on: null
level: beginner
type: hands-on
estimated_minutes: 150
---

# Event Viewer and Windows logs

## 1. Lesson introduction

When something breaks on a Windows server, the event logs are where you look first. They record service crashes, logon failures, unexpected reboots, and application errors — with timestamps and error codes that tell you exactly what happened and when. This lesson teaches you how Windows organises its logs, which event IDs matter for common problems, and how to query them efficiently with Get-WinEvent instead of clicking through Event Viewer manually.

## 2. Prerequisites

| You need to be able to... | Taught in |
|---|---|
| Use the PowerShell pipeline with Where-Object and Select-Object | C03-L04 |
| Explain what services and processes are on Windows | C03-L05 |

## 3. Learning objectives

After this lesson you will be able to:

- Navigate Windows, Applications and Services log channels and explain levels, sources, and event IDs
- Query events efficiently with Get-WinEvent using FilterHashtable and XPath
- Configure audit policy and log size and retention for security-relevant events
- Reconstruct a timeline of an incident from System and Security log evidence

## 4. Conceptual explanation

### Log channels

Windows organises events into channels:

| Channel | Contents |
|---|---|
| System | OS components, drivers, services (SCM, kernel, hardware) |
| Application | Applications and third-party software |
| Security | Logon events, object access, privilege use, audit policy changes |
| Setup | OS installation and updates |
| Applications and Services | Role-specific logs (AD DS, DNS, IIS, PowerShell) |

### Key event IDs

| Event ID | Log | Meaning |
|---|---|---|
| 4624 | Security | Successful logon |
| 4625 | Security | Failed logon attempt |
| 4740 | Security | Account lockout |
| 7034 | System | Service crashed unexpectedly |
| 7036 | System | Service started or stopped |
| 1074 | System | Initiated shutdown or restart |
| 6006 | System | Event Log service stopped (clean shutdown) |
| 6008 | System | Previous shutdown was unexpected |
| 41 | System | Kernel power — system rebooted without clean shutdown |

### Get-WinEvent vs Get-EventLog

Get-EventLog is a legacy cmdlet that only reads the classic Windows logs (System, Application, Security) and is slower. Get-WinEvent reads all log channels including Applications and Services logs, supports filtering in the provider before data is transferred (much faster), and can read .evtx archive files. Always use Get-WinEvent.

### Key terms

| Term | Definition |
|---|---|
| Provider | The software component that writes events to a log |
| Level | Event severity: Information (4), Warning (3), Error (2), Critical (1), Verbose (5) |
| Channel | A named log stream; each provider writes to one or more channels |
| FilterHashtable | A hashtable passed to Get-WinEvent -FilterHashtable for server-side filtering |
| auditpol | Windows command-line tool for managing the audit policy |

## 5. Architecture and working principles

```mermaid
%% C03-D18
graph TD
    SRC1["Application\n(writes Event)"]
    SRC2["Service Control Manager\n(writes service events)"]
    SRC3["Kernel / OS\n(writes system events)"]
    ETW["Event Tracing for Windows (ETW)\n(high-performance buffer)"]
    EVTX["Event Log Service\n(writes to .evtx files)"]
    SYS["System log"]
    APP["Application log"]
    SEC["Security log"]
    AAS["Applications and Services logs\n(AD DS, DNS, IIS, PowerShell…)"]
    SRC1 & SRC2 & SRC3 --> ETW --> EVTX
    EVTX --> SYS & APP & SEC & AAS
```

## 6. Real-world engineering examples

**Unexpected restart investigation:** APP01 rebooted at 03:12. The engineer ran:
```powershell
Get-WinEvent -FilterHashtable @{LogName='System'; Id=@(41,6008,1074); StartTime=(Get-Date).AddDays(-1)} |
  Format-List TimeCreated, Id, Message
```
Event 6008 at 03:12 confirmed an unclean shutdown. Event 41 (kernel power) was present. No Event 1074 (planned reboot) was found before 03:12. Conclusion: power failure or OS crash, not an administrator action.

**Account lockout:** A user account was locked out repeatedly. Querying DC01 for event 4740:
```powershell
Get-WinEvent -ComputerName DC01 -FilterHashtable @{LogName='Security'; Id=4740} -MaxEvents 10 |
  Select-Object TimeCreated, @{n='User';e={$_.Properties[0].Value}}, @{n='CallerPC';e={$_.Properties[1].Value}}
```
The CallerPC field revealed the source computer — a stale RDP session on APP01 with an old password.

## 7. Technical demonstration

### Query with FilterHashtable (server-side, fast)

```powershell
# Service failures in the last 24 hours
Get-WinEvent -FilterHashtable @{
    LogName   = 'System'
    Id        = 7034, 7000, 7001
    StartTime = (Get-Date).AddHours(-24)
} | Select-Object TimeCreated, Id, Message | Format-List
```

### Query with XPath (maximum flexibility)

```powershell
# Security log: failed logons for a specific user
$xpath = "*[System[EventID=4625] and EventData[Data[@Name='TargetUserName']='admin']]"
Get-WinEvent -LogName Security -FilterXPath $xpath -MaxEvents 50
```

### Export events for analysis

```powershell
Get-WinEvent -FilterHashtable @{LogName='System'; StartTime=(Get-Date).AddDays(-7)} |
  Select-Object TimeCreated, Id, LevelDisplayName, ProviderName, Message |
  Export-Csv "C:\Evidence\system_events.csv" -NoTypeInformation
```

### Configure audit policy

```powershell
# Enable logon auditing (success and failure)
auditpol /set /subcategory:"Logon" /success:enable /failure:enable

# Check current policy
auditpol /get /subcategory:"Logon"
```

### Set log size and retention

```powershell
# Set System log to 128 MB, retain (overwrite as needed)
wevtutil sl System /ms:134217728 /rt:false /ab:false
wevtutil gl System   # Verify
```

## 8. Hands-on lab

**Lab C03-LAB07:** Why did APP01 restart at 03:12?

See `labs/LAB07_Why_did_APP01_restart_at_0312/README.md`.

**Goal:** A scenario script generates an unexpected restart, failed logons, and a crashing service on APP01. Using only event logs, build a timeline, identify the account under attack, the restart cause, and the failing service. Export the evidence.

## 9. Common mistakes and troubleshooting

| Mistake | Symptom | Fix |
|---|---|---|
| Using Get-EventLog | Does not read Applications and Services logs | Switch to Get-WinEvent |
| Not filtering on the server | Pulling millions of events across network, slow | Always use -FilterHashtable or -FilterXPath |
| Forgetting that Security log requires audit policy | No logon events recorded | Enable auditing with auditpol |
| Security log wraps before investigation | Evidence overwritten | Increase log size (wevtutil) or use Windows Event Forwarding |
| Ignoring time zone in timestamps | Timeline is off by hours | Check the server time zone; Get-WinEvent returns local time by default |

## 10. Best practices

- Set the Security log to at least 1 GB on domain controllers where logon events are frequent
- Enable Logon, Object Access, and Privilege Use audit subcategories as a minimum
- Use FilterHashtable for routine queries; XPath only when you need XML-level field filtering
- Collect logs centrally with Windows Event Forwarding or a SIEM agent (C25)
- Always record the event TimeCreated in UTC when building an incident timeline

## 11. Knowledge check

1. Which Windows log records service crashes and unexpected reboots?
2. What event ID indicates an unclean shutdown (the system did not shut down properly)?
3. Why should you use Get-WinEvent instead of Get-EventLog?
4. What is the purpose of the -FilterHashtable parameter on Get-WinEvent?
5. What command enables logon audit success and failure on a Windows server?
6. What event ID records a successful logon to a Windows server?
7. How do you increase the maximum size of the System event log to 128 MB using wevtutil?
8. What field in a Security event 4625 (failed logon) identifies which computer the attempt came from?

## 12. Practical assignment

1. Query the System log on APP01 for all events in the past 24 hours with level Error or Critical. Export to CSV.
2. Enable success and failure auditing for the Logon subcategory using auditpol.
3. Log on to CLIENT01 with a wrong password three times, then check DC01's Security log for event 4625 entries.
4. Write a PowerShell one-liner that shows the five most recent service state changes (event ID 7036) on APP01.

## 13. Lesson summary

Windows logs events into channels: System, Application, Security, and Applications and Services logs. Key event IDs — 4624/4625 for logons, 4740 for lockouts, 7034/7036 for services, 6008/41 for unexpected reboots — form the vocabulary of Windows incident investigation. Get-WinEvent with FilterHashtable performs server-side filtering for fast queries. auditpol and wevtutil configure what is recorded and how much space is kept. Central log collection (Windows Event Forwarding, SIEM) is covered in C25.

## 14. Further learning

- Microsoft: Windows event log documentation — learn.microsoft.com/windows-server/administration/windows-commands/wevtutil
- Microsoft: Security audit events reference — learn.microsoft.com/windows/security/threat-protection/auditing
- Course C25: Observability — central log collection and SIEM integration
