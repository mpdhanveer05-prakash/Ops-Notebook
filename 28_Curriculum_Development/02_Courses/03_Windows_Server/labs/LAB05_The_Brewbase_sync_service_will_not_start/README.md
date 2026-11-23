# LAB05 — The Brewbase sync service will not start

## Goal

A fault script installs a small Windows service on APP01 with three stacked faults: a disabled dependency, a moved executable, and an expired service-account password. Diagnose from error messages, sc.exe qc, and the System event log. Fix each fault, set recovery actions, and schedule a daily health task. Validation confirms the service runs and survives a reboot.

## Prerequisites

- Lab estate from LAB02 is running
- APP01 accessible as Administrator
- L05 lesson completed

## Parts

### Part 1 — Run the fault injection script

On APP01, run the following script to create the broken environment:

```powershell
# fault-inject-lab05.ps1
# Creates: BrewbaseSyncDep (dependency — will be disabled)
#          BrewbaseSync (the main service — has wrong binary path)
#          A local account "svc-sync" with an expired password

New-LocalUser -Name "svc-sync" -Password (ConvertTo-SecureString "P@ssw0rd1" -AsPlainText -Force) `
    -PasswordNeverExpires $false -AccountNeverExpires $true

# Install a dependency service using sc.exe
sc.exe create BrewbaseSyncDep binpath= "C:\Windows\System32\cmd.exe /k echo dep" start= auto
sc.exe description BrewbaseSyncDep "Brewbase Sync Dependency"

# Start and immediately disable the dependency (Fault 1)
Start-Service BrewbaseSyncDep
Set-Service BrewbaseSyncDep -StartupType Disabled

# Install the main service pointing to a wrong path (Fault 2)
sc.exe create BrewbaseSync binpath= "C:\BrewbaseSrv\brew-sync.exe" start= auto obj= ".\svc-sync" password= "WrongPassword1!" depend= BrewbaseSyncDep
sc.exe description BrewbaseSync "Brewbase Nightly Sync Service"
# Fault 3: wrong password used in create; svc-sync password is P@ssw0rd1
```

### Part 2 — Reproduce and diagnose

Attempt to start the service:

```powershell
Start-Service BrewbaseSync
```

Expected: Error. Now investigate:

```powershell
# Step 1: What error code did the SCM report?
sc.exe query BrewbaseSync

# Step 2: Check the System event log
Get-WinEvent -FilterHashtable @{LogName='System'; ProviderName='Service Control Manager'} -MaxEvents 20 |
  Where-Object Message -match "BrewbaseSync" | Format-List TimeCreated, Id, Message

# Step 3: Check service configuration
sc.exe qc BrewbaseSync
sc.exe qc BrewbaseSyncDep
```

**Fault 1:** BrewbaseSyncDep is Disabled. Fix: `Set-Service BrewbaseSyncDep -StartupType Automatic; Start-Service BrewbaseSyncDep`

**Fault 2:** Binary path `C:\BrewbaseSrv\brew-sync.exe` does not exist. Fix: Create the directory and a placeholder executable, then update the path:

```powershell
New-Item -ItemType Directory -Force -Path "C:\BrewbaseSrv"
# Copy cmd.exe as a placeholder
Copy-Item "C:\Windows\System32\cmd.exe" "C:\BrewbaseSrv\brew-sync.exe"
sc.exe config BrewbaseSync binpath= "C:\BrewbaseSrv\brew-sync.exe /c echo running"
```

**Fault 3:** Wrong password for svc-sync. Fix:

```powershell
sc.exe config BrewbaseSync password= "P@ssw0rd1"
```

### Part 3 — Start the service and set recovery actions

```powershell
Start-Service BrewbaseSync
Get-Service BrewbaseSync  # Status: Running

sc.exe failure BrewbaseSync reset= 86400 actions= restart/5000/restart/10000/run/30000 `
    command= "powershell.exe -NonInteractive -Command \"Write-EventLog -LogName Application -Source 'BrewbaseSync' -EventId 9999 -EntryType Warning -Message 'BrewbaseSync failed 3 times'\""
```

### Part 4 — Create a daily health task

```powershell
$action  = New-ScheduledTaskAction -Execute "pwsh.exe" `
              -Argument "-NonInteractive -Command \"(Get-Service BrewbaseSync).Status | Out-File C:\Logs\sync-health.txt\""
$trigger = New-ScheduledTaskTrigger -Daily -At "06:30"
$settings = New-ScheduledTaskSettingsSet -ExecutionTimeLimit (New-TimeSpan -Minutes 10)
Register-ScheduledTask -TaskName "BrewbaseSyncHealth" -Action $action -Trigger $trigger -Settings $settings -RunLevel Highest
```

## Validation

```powershell
# Service is running
(Get-Service BrewbaseSync).Status -eq 'Running'

# Service survives a reboot
Restart-Computer -Force
Start-Sleep -Seconds 60
(Get-Service BrewbaseSync).Status -eq 'Running'

# Health task exists
(Get-ScheduledTask -TaskName "BrewbaseSyncHealth").State
```

## Cleanup

```powershell
Stop-Service BrewbaseSync, BrewbaseSyncDep -Force -ErrorAction SilentlyContinue
sc.exe delete BrewbaseSync
sc.exe delete BrewbaseSyncDep
Remove-LocalUser -Name "svc-sync" -ErrorAction SilentlyContinue
Unregister-ScheduledTask -TaskName "BrewbaseSyncHealth" -Confirm:$false
Remove-Item "C:\BrewbaseSrv" -Recurse -Force -ErrorAction SilentlyContinue
```

## Review checklist

- [ ] All three faults identified from event log evidence
- [ ] BrewbaseSync service starts and shows Status: Running after fixes
- [ ] Recovery actions set (restart twice, then alert)
- [ ] Service starts automatically after a reboot
- [ ] BrewbaseSyncHealth scheduled task visible in Task Scheduler
