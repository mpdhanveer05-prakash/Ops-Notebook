---
id: C03-L21
title: "Operating and troubleshooting a Windows estate"
course: C03
module: C03-M7
lesson_number: 21
status: draft
validated_on: null
level: intermediate
type: hands-on
estimated_minutes: 180
---

# Operating and troubleshooting a Windows estate

## 1. Lesson introduction

The final lesson brings together everything in the course: building a systematic troubleshooting methodology for a Windows server estate, monitoring key metrics with performance counters, using the Windows reliability and performance tools, and completing a capstone exercise where you diagnose and fix a multi-layer fault scenario affecting the Brewbase inventory API.

## 2. Prerequisites

| You need to be able to... | Taught in |
|---|---|
| Use the Event Viewer and filter events | C03-L07 |
| Use PowerShell remoting and Get-CimInstance | C03-L04, C03-L17 |
| Understand IIS, DNS, and AD troubleshooting | C03-L09, C03-L12, C03-L14 |

## 3. Learning objectives

After this lesson you will be able to:

- Apply a structured troubleshooting methodology (define, gather, analyse, fix, verify) to Windows server problems
- Collect and analyse key Windows performance counters (CPU, memory, disk, network) with Get-Counter
- Use Reliability Monitor and Resource Monitor for ad-hoc diagnostics
- Complete a multi-layer fault scenario affecting the Brewbase inventory API and produce a written incident report

## 4. Conceptual explanation

### Troubleshooting methodology

A structured approach prevents chasing symptoms:

1. **Define the problem:** What is broken, since when, what changed, who is affected
2. **Gather evidence:** Event logs, performance counters, network traces, service status, recent changes
3. **Analyse:** Form hypotheses; test the most likely cause first; use the OSI model (Layer 1 up) or the application stack (network → OS → service → app → config)
4. **Fix:** Apply the smallest change that addresses the root cause; document what you changed
5. **Verify:** Confirm the problem is resolved; monitor for recurrence

### Performance monitoring

| Counter | Healthy threshold | Action if exceeded |
|---|---|---|
| Processor\% Processor Time | < 80% sustained | Investigate runaway processes with Get-Process |
| Memory\Available MBytes | > 500 MB | Check which process is consuming memory; consider adding RAM |
| PhysicalDisk\% Disk Time | < 70% sustained | Check for excessive writes; review storage subsystem |
| Network Interface\Bytes Total/sec | < 70% of link speed | Check for high-bandwidth processes (backup, large file copies) |

### Volume Shadow Copy (VSS)

VSS provides point-in-time snapshots of volumes for backup and restore without requiring downtime. The Shadow Copy Provider works with applications to freeze writes momentarily (application-consistent snapshots). Enable VSS snapshots on the FS01 file share volume for self-service restore of accidentally deleted files.

### Key terms

| Term | Definition |
|---|---|
| Performance counter | A named metric collected by the Windows Performance Monitor subsystem |
| Reliability Monitor | Windows tool showing software and hardware reliability history (MUI\Perfmon.exe /rel) |
| Resource Monitor | Real-time per-process CPU, memory, disk, and network usage (resmon.exe) |
| VSS | Volume Shadow Copy Service — provides crash-consistent and app-consistent snapshots |
| Incident report | A written record of the problem, root cause, fix, and prevention actions |

## 5. Architecture and working principles

```mermaid
%% C03-D16
flowchart TD
    PROB["Problem reported\n(user: 'API is down')"]
    DEF["Define: when, who, what changed"]
    GATHER["Gather evidence\n(events, counters, service status, network)"]
    ANALYSE["Analyse: layer-by-layer\n(network → OS → service → app → config)"]
    FIX["Fix: smallest change addressing root cause"]
    VERIFY["Verify: problem resolved?\nMonitor for recurrence"]
    REPORT["Write incident report"]
    PROB --> DEF --> GATHER --> ANALYSE --> FIX --> VERIFY --> REPORT
```

## 6. Real-world engineering examples

**Multi-layer fault:** Brewbase's production API went down at 14:32 on a Tuesday. The operations team found: (1) APP01 was under 95% CPU for 10 minutes; (2) the IIS application pool had hit the rapid-fail protection threshold and stopped; (3) the high CPU was caused by a runaway worker process from an earlier deployment that had a tight loop in the new code version. Fix: roll back the deployment, re-enable the application pool, monitor CPU. Prevention: add CPU threshold alert in monitoring; test new deployments under load in staging.

**VSS self-service restore:** A shop manager accidentally deleted the weekly inventory export from the FS01 file share. Because VSS snapshots were enabled with daily schedule, the previous day's version was available. The manager right-clicked the folder → Properties → Previous Versions and restored the file without IT involvement.

## 7. Technical demonstration

### Collect performance counters

```powershell
# Collect key counters (10 samples, 1 second interval)
$counters = @(
    "\Processor(_Total)\% Processor Time",
    "\Memory\Available MBytes",
    "\PhysicalDisk(_Total)\% Disk Time",
    "\Network Interface(*)\Bytes Total/sec"
)
Get-Counter -Counter $counters -SampleInterval 1 -MaxSamples 10 |
    ForEach-Object { $_.CounterSamples } |
    Select-Object Path, CookedValue | Format-Table -AutoSize
```

### Monitor services and processes

```powershell
# Top processes by CPU
Get-Process | Sort-Object CPU -Descending | Select-Object -First 10 |
    Select-Object Name, Id, CPU, WorkingSet64

# Check all stopped services that have StartupType Automatic
Get-Service | Where-Object { $_.Status -eq "Stopped" -and $_.StartType -eq "Automatic" } |
    Select-Object Name, DisplayName, Status
```

### Volume Shadow Copy

```powershell
# Enable VSS on the C: volume
$schedule = New-Object -ComObject Schedule.Service
# (Use GUI: Right-click volume → Configure Shadow Copies for reliability)

# List existing shadow copies
Get-WmiObject Win32_ShadowCopy | Select-Object ID, VolumeName, InstallDate | Format-Table
```

### Fleet health check

```powershell
# Health snapshot across all servers
$servers = "DC01","DC02","APP01","FS01"
Invoke-Command -ComputerName $servers -ScriptBlock {
    [PSCustomObject]@{
        Server         = $env:COMPUTERNAME
        UptimeDays     = [math]::Round((Get-Date) - (gcim Win32_OperatingSystem).LastBootUpTime).TotalDays, 1
        CpuPct         = [math]::Round((Get-Counter '\Processor(_Total)\% Processor Time').CounterSamples.CookedValue, 0)
        FreeMemoryMB   = [math]::Round((gcim Win32_OperatingSystem).FreePhysicalMemory / 1024, 0)
        StoppedAutoSvc = (Get-Service | Where-Object { $_.Status -eq "Stopped" -and $_.StartType -eq "Automatic" }).Count
    }
} | Select-Object Server, UptimeDays, CpuPct, FreeMemoryMB, StoppedAutoSvc | Format-Table -AutoSize
```

## 8. Hands-on lab

**Lab C03-LAB21:** The Brewbase inventory API is down — diagnose and fix a multi-layer fault.

See `labs/LAB21_The_Brewbase_inventory_API_is_down/README.md`.

**Goal:** A fault script introduces three simultaneous faults across the stack (DNS, IIS, firewall). Diagnose each layer, fix the faults, write an incident report, and confirm the API is reachable from CLIENT01. This is the course capstone.

## 9. Common mistakes and troubleshooting

| Mistake | Symptom | Fix |
|---|---|---|
| Chasing symptoms instead of root cause | Fixing one symptom reveals another | Follow the methodology: gather all evidence before fixing |
| Not checking recent changes first | Long diagnosis when change log would reveal the cause | Always ask "what changed?" before diving into counters |
| Fixing in production without testing fix first | Fix causes new problem | Test fix in lab/staging first; have a rollback plan |
| No post-incident review | Same problem recurs next month | Write an incident report with root cause and prevention |
| Ignoring the event log | Cannot find root cause | Windows Event Log almost always records the error — check it first |

## 10. Best practices

- Establish a daily health check script that queries service status, disk space, and recent critical events across all servers
- Set performance counter baselines on a new server before it goes into production — you cannot assess "high CPU" without knowing normal CPU
- Enable VSS on all data volumes with at least a daily snapshot schedule
- Always write an incident report after any P1 outage, however small — the discipline of writing forces you to identify root cause

## 11. Knowledge check

1. What are the five steps of the structured troubleshooting methodology?
2. What performance counter indicates that the CPU is overloaded?
3. What PowerShell cmdlet collects Windows performance counter samples?
4. What Windows tool shows a timeline of software installs, errors, and reliability events?
5. How do you check the uptime of a Windows Server in PowerShell?
6. What VSS-related feature allows users to restore previous versions of files without IT help?
7. What is the most important first question to ask when a server problem is reported?
8. What command provides a real-time view of per-process CPU, memory, disk, and network usage on Windows?

## 12. Practical assignment

1. Run the fleet health check script across DC01, DC02, APP01, and FS01.
2. Collect CPU and memory performance counters from APP01 for 60 seconds (1 sample per second).
3. Enable VSS daily snapshots on the C: drive of FS01.
4. Write a one-paragraph incident report for a hypothetical scenario: APP01's IIS application pool stopped because of a code change that caused a tight loop.

## 13. Lesson summary

Effective Windows server operations require a structured troubleshooting methodology, performance baselines, and automated health checks. The five-step methodology (define, gather, analyse, fix, verify) prevents symptom chasing. `Get-Counter` collects performance counters across a fleet. Volume Shadow Copy provides self-service file restore. The course capstone lab tests all skills in a realistic multi-layer fault scenario. After every significant incident, an incident report captures the root cause and prevention actions to prevent recurrence.

## 14. Further learning

- Microsoft: Windows performance monitoring — learn.microsoft.com/windows-server/administration/performance-monitor
- Microsoft: Volume Shadow Copy — learn.microsoft.com/windows-server/storage/file-server/volume-shadow-copy-service
- Course C17: Observability — advanced monitoring for Windows and Linux environments
