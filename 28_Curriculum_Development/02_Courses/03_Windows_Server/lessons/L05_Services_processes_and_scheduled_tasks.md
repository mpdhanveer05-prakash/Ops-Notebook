---
id: C03-L05
title: "Services, processes and scheduled tasks"
course: C03
module: C03-M2
lesson_number: 5
status: draft
validated_on: null
level: beginner
type: hands-on
estimated_minutes: 150
---

# Services, processes and scheduled tasks

## 1. Lesson introduction

A service that refuses to start, a process consuming 100% CPU, a scheduled task that silently stopped running three weeks ago — these are everyday problems in Windows server administration. This lesson gives you the diagnostic and management commands to handle all three. You will learn how the Service Control Manager starts and monitors services, how to manage processes without opening Task Manager, and how to create and inspect scheduled tasks from PowerShell.

The broken-service lab that follows requires you to combine event log evidence (covered next in L07) with the service configuration commands you learn here.

## 2. Prerequisites

| You need to be able to... | Taught in |
|---|---|
| Use the PowerShell pipeline to filter and select objects | C03-L04 |
| Open an elevated PowerShell prompt on a Windows Server | C03-L03 |

## 3. Learning objectives

After this lesson you will be able to:

- Explain service startup types, accounts, dependencies, and recovery actions
- Manage services with Get-Service, Set-Service, and sc.exe; manage processes with Get-Process and Stop-Process
- Create and inspect scheduled tasks with Register-ScheduledTask and Get-ScheduledTaskInfo
- Diagnose a service that fails to start using its configuration, dependencies, and event log evidence

## 4. Conceptual explanation

### Service anatomy

Every Windows service has:
- **Binary path:** the executable that runs the service code
- **Startup type:** Automatic, Automatic (Delayed Start), Manual, or Disabled
- **Service account:** the identity the service runs as (LocalSystem, LocalService, NetworkService, a named account, or a gMSA)
- **Dependencies:** services that must be running before this one can start
- **Recovery actions:** what the SCM does on first, second, and subsequent failures (restart service, run a program, reboot)

### Service accounts

| Account | Privilege level | Network access |
|---|---|---|
| LocalSystem | Highest — equivalent to SYSTEM | Acts as the computer account on the network |
| LocalService | Reduced | Connects as Anonymous |
| NetworkService | Reduced | Connects as the computer account |
| Named account / gMSA | Configurable | Configurable |

Group Managed Service Accounts (gMSA) are the best practice for service accounts in a domain: the domain manages their passwords automatically.

### Processes

A process is a running instance of a program. Task Manager shows processes; PowerShell's Get-Process gives the same view plus pipeline integration. Use Stop-Process only when graceful shutdown fails; prefer the service's Stop-Service command for managed services.

### Scheduled tasks

Windows Task Scheduler runs tasks on triggers (time, event, logon, idle). Each task has a principal (the account it runs as) and one or more actions (run a program, send an email — email trigger is deprecated). Get-ScheduledTask lists tasks; Get-ScheduledTaskInfo shows last run time and result.

### Key terms

| Term | Definition |
|---|---|
| SCM | Service Control Manager; the service lifecycle manager |
| gMSA | Group Managed Service Account; domain-managed service identity with automatic password rotation |
| Recovery action | What the SCM does when a service crashes |
| Task trigger | The condition that causes a scheduled task to run |
| Task principal | The account under which a scheduled task runs |

## 5. Architecture and working principles

```mermaid
%% C03-D04
flowchart TD
    SCM[Service Control Manager]
    DEPS[Check dependencies\nare running]
    ACCT[Validate service\naccount and password]
    BIN[Find and load\nservice binary]
    RUN[Service running]
    FAIL1[First failure]
    RECOV[Apply recovery action\n(restart / run program / reboot)]
    SCM --> DEPS
    DEPS -->|All OK| ACCT
    DEPS -->|Missing dep| FAIL1
    ACCT -->|Valid| BIN
    ACCT -->|Invalid credentials| FAIL1
    BIN -->|Found| RUN
    BIN -->|Not found| FAIL1
    RUN -->|Crash| FAIL1
    FAIL1 --> RECOV
```

## 6. Real-world engineering examples

**Brewbase sync service:** A nightly sync service copies transaction data from shop registers to the head-office database. After a password rotation, the service stopped starting. The fix required updating the service account password and resetting the failure count so the recovery action would trigger again on the next actual crash.

**Scheduled health check:** The Brewbase IT team runs a daily PowerShell task that checks disk space, service states, and certificate expiry. If any check fails, the task writes to the event log (event ID 1000, source "BrewbaseHealth") and sends an email via Send-MailMessage. The task runs as a gMSA that has read-only access to the servers it checks.

## 7. Technical demonstration

### Manage services

```powershell
# List services and their status
Get-Service | Where-Object StartType -eq Automatic | Sort-Object Status

# Start, stop, restart
Start-Service -Name Spooler
Stop-Service  -Name Spooler
Restart-Service -Name Spooler

# Change startup type
Set-Service -Name Spooler -StartupType Disabled

# View service configuration (sc.exe)
sc.exe qc Spooler            # Shows binary path, startup type, account
sc.exe failure Spooler       # Shows recovery actions
```

### Set recovery actions

```powershell
sc.exe failure MyService reset= 86400 actions= restart/5000/restart/10000/reboot/60000
# Reset failure count after 86400 seconds (1 day)
# 1st failure: restart after 5000 ms
# 2nd failure: restart after 10000 ms
# Subsequent: reboot after 60000 ms
```

### Manage processes

```powershell
Get-Process | Sort-Object CPU -Descending | Select-Object -First 10 Name, CPU, WorkingSet
Stop-Process -Name notepad -Force
Get-Process -Id 1234 | Select-Object Name, Path, StartTime
```

### Create a scheduled task

```powershell
$action  = New-ScheduledTaskAction -Execute "pwsh.exe" `
              -Argument "-NonInteractive -File C:\Scripts\health-check.ps1"
$trigger = New-ScheduledTaskTrigger -Daily -At "06:00"
$principal = New-ScheduledTaskPrincipal -UserId "CORP\svc-health$" -LogonType Password
Register-ScheduledTask -TaskName "BrewbaseHealthCheck" -Action $action `
    -Trigger $trigger -Principal $principal -RunLevel Highest

# Check last run result
Get-ScheduledTaskInfo -TaskName "BrewbaseHealthCheck" | Select-Object LastRunTime, LastTaskResult
```

## 8. Hands-on lab

**Lab C03-LAB05:** The Brewbase sync service will not start.

See `labs/LAB05_The_Brewbase_sync_service_will_not_start/README.md`.

**Goal:** A fault script installs a small service with three stacked faults — a disabled dependency, a moved executable, and an expired service-account password. Diagnose from error messages, sc.exe qc, and the System event log. Fix each fault, set recovery actions, and schedule a daily health task.

## 9. Common mistakes and troubleshooting

| Mistake | Symptom | Fix |
|---|---|---|
| Stopping a service that another depends on | Dependent services also stop | Check sc.exe qc to see dependents before stopping |
| Service account password expires | "The service did not start due to a logon failure" (Event 7041) | Update password in service Properties or Set-Service |
| Binary path wrong after a software move | "The system cannot find the file specified" (Event 7000) | Update binary path with sc.exe config |
| Recovery action set to Reboot | Unexpected server reboots on service crash | Use Restart Service first; reboot only as last resort |
| Scheduled task runs in wrong context | Access denied errors in task output | Match the principal to the resources the task accesses |

## 10. Best practices

- Run services as gMSAs in a domain — eliminate manual password management
- Set meaningful recovery actions: restart twice, then alert (not reboot) on the third failure
- Enable task history in Task Scheduler: `Get-ScheduledTask | Enable-ScheduledTask` does not enable history; use `wevtutil sl "Microsoft-Windows-TaskScheduler/Operational" /e:true`
- Test scheduled tasks manually with `Start-ScheduledTask` before waiting for the next trigger
- Use `sc.exe failure` to set recovery actions; the PowerShell Set-Service does not expose recovery parameters

## 11. Knowledge check

1. What are the four common service startup types?
2. Why is LocalSystem a poor choice for most service accounts?
3. What event ID in the System log indicates a service failed to start?
4. How do you view the binary path and account of a service?
5. What is a Group Managed Service Account (gMSA) and why is it preferred?
6. What command shows the last run time and result code of a scheduled task?
7. How do you set recovery actions so the service restarts on the first two failures and alerts on the third?
8. What is the difference between Stop-Process and Stop-Service for a managed service?

## 12. Practical assignment

1. List all services set to Automatic start that are currently stopped on APP01. Export to CSV.
2. Using sc.exe, view the binary path and service account of the Windows Update service (wuauserv).
3. Create a scheduled task that runs `ipconfig /all > C:\Logs\ip_$(Get-Date -Format yyyyMMdd).txt` daily at 07:00.
4. Set recovery actions on a test service (e.g. Spooler) to restart after 5 seconds on the first and second failures, and do nothing on the third.

## 13. Lesson summary

The Service Control Manager starts services in order: check dependencies, validate the account, load the binary. Any of these steps can fail and produce a specific System event log entry. sc.exe qc and Set-Service manage service configuration; Get-Process and Stop-Process manage processes. Scheduled tasks run PowerShell scripts as principals with specific privileges; Register-ScheduledTask creates them and Get-ScheduledTaskInfo monitors them. The broken-service lab (LAB05) tests all these skills together.

## 14. Further learning

- Microsoft: Services documentation — learn.microsoft.com/windows-server/administration
- Microsoft: Task Scheduler — learn.microsoft.com/windows/win32/taskschd/task-scheduler-start-page
- Microsoft: Group Managed Service Accounts — learn.microsoft.com/windows-server/security/group-managed-service-accounts
