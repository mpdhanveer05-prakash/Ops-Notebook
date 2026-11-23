---
id: C03-L20
title: "Automating server builds and routine administration"
course: C03
module: C03-M7
lesson_number: 20
status: draft
validated_on: null
level: intermediate
type: hands-on
estimated_minutes: 150
---

# Automating server builds and routine administration

## 1. Lesson introduction

Manually building servers is slow, error-prone, and not repeatable. This lesson teaches you to write idempotent PowerShell scripts that install roles, configure settings, and join servers to the domain — producing the same result whether run on a fresh machine or re-run on an already-configured one. The lesson also covers scheduled tasks for routine maintenance automation and Desired State Configuration (DSC) as a declarative alternative.

## 2. Prerequisites

| You need to be able to... | Taught in |
|---|---|
| Write PowerShell functions and use the pipeline | C03-L04 |
| Use PowerShell remoting | C03-L17 |

## 3. Learning objectives

After this lesson you will be able to:

- Write an idempotent PowerShell server build script using -WhatIf, Test-Path, and conditional checks
- Use Scheduled Tasks (Register-ScheduledTask) to automate routine maintenance
- Explain the purpose of PowerShell Desired State Configuration (DSC) and write a simple DSC configuration
- Use the Write-Progress pattern for long-running automation scripts to provide operator feedback

## 4. Conceptual explanation

### Idempotency

An idempotent operation produces the same result whether run once or many times. In server automation, this means your build script does not fail or produce errors if the role is already installed, the user already exists, or the directory already exists. Use conditional checks (Test-Path, Get-Service, Get-WindowsFeature) before creating or modifying resources.

### Desired State Configuration (DSC)

DSC is a PowerShell feature that lets you describe the desired state of a machine declaratively (what you want) rather than imperatively (the steps to get there). DSC resources handle the idempotency — they check the current state and only apply the configuration if it differs. For simple, repeatable builds, a well-written imperative script is often sufficient; DSC shines when you need to continuously enforce state (a push-based audit with `Test-DscConfiguration`).

### Scheduled Tasks for automation

The Windows Task Scheduler provides reliable, persistent automation. Use `Register-ScheduledTask` to create tasks that run PowerShell scripts on a schedule: daily log archive, weekly patch scan, monthly LAPS rotation report. Scheduled tasks survive reboots and do not require a logged-on user.

### Key terms

| Term | Definition |
|---|---|
| Idempotent | A script that produces the same result regardless of how many times it is run |
| DSC | Desired State Configuration — declarative PowerShell configuration management |
| Scheduled Task | Windows automation mechanism for running scripts on a schedule or trigger |
| -WhatIf | PowerShell parameter that shows what a cmdlet would do without actually doing it |
| Configuration drift | When a server's actual state diverges from the intended build state |

## 5. Architecture and working principles

```mermaid
%% C03-D15
flowchart TD
    SCRIPT["Build script\n(idempotent PowerShell)"]
    CHECK["Check: is state already correct?\n(Test-Path, Get-WindowsFeature, etc.)"]
    APPLY["Apply change\n(Install-WindowsFeature, New-Item, etc.)"]
    SKIP["Skip (already correct)"]
    LOG["Write-Progress / Write-Host\n(operator feedback)"]
    SCRIPT --> CHECK
    CHECK -->|"No"| APPLY
    CHECK -->|"Yes"| SKIP
    APPLY --> LOG
    SKIP --> LOG
```

## 6. Real-world engineering examples

**Repeatable app server build:** Every time Brewbase adds a new shop location, a new APP01 VM is deployed from a base image. A build script (`Build-AppServer.ps1`) runs via WinRM from the management host: it installs IIS and ASP.NET Core Hosting Bundle, copies the inventory API, creates the application pool and site, configures the firewall rules, enables LAPS, and runs the validation checks. The same script is re-run after any OS patching to verify nothing drifted. Because it is idempotent, re-running on a fully configured server produces no errors and makes no unintended changes.

**Scheduled log archive:** IIS access logs on APP01 fill the disk if not rotated. A scheduled task runs `Archive-IISLogs.ps1` every Sunday at 03:00: it compresses logs older than 7 days into a weekly ZIP file and moves them to the FS01 file share, keeping the local disk below 1 GB of log data.

## 7. Technical demonstration

### Idempotent build script pattern

```powershell
#Requires -RunAsAdministrator
<#
.SYNOPSIS Idempotent IIS + inventory API setup for Brewbase APP server
#>
param (
    [string]$SiteName       = "BrewInventory",
    [string]$AppPoolName    = "BrewInventory",
    [string]$PhysicalPath   = "C:\inetpub\brew-inventory",
    [string]$AppPublishPath = "\\FS01\Deploy\brew-inventory",
    [switch]$WhatIf
)

function Write-Step { param($Msg) Write-Progress -Activity "Build-AppServer" -Status $Msg }

# Step 1 — IIS role
Write-Step "Installing IIS role"
if (-not (Get-WindowsFeature Web-Server).Installed) {
    Install-WindowsFeature -Name Web-Server, Web-Mgmt-Tools -IncludeManagementTools -WhatIf:$WhatIf
} else { Write-Verbose "IIS already installed" }

# Step 2 — Physical path
Write-Step "Creating physical path"
if (-not (Test-Path $PhysicalPath)) {
    New-Item -ItemType Directory -Path $PhysicalPath -WhatIf:$WhatIf
}

# Step 3 — Application pool
Write-Step "Configuring application pool"
Import-Module WebAdministration
if (-not (Get-WebAppPool -Name $AppPoolName -ErrorAction SilentlyContinue)) {
    New-WebAppPool -Name $AppPoolName -WhatIf:$WhatIf
    if (-not $WhatIf) {
        Set-ItemProperty "IIS:\AppPools\$AppPoolName" -Name managedRuntimeVersion -Value ""
    }
} else { Write-Verbose "App pool $AppPoolName already exists" }

# Step 4 — IIS site
Write-Step "Configuring IIS site"
if (-not (Get-WebSite -Name $SiteName)) {
    New-WebSite -Name $SiteName -PhysicalPath $PhysicalPath `
        -ApplicationPool $AppPoolName -Port 8080 -WhatIf:$WhatIf
}

# Step 5 — Firewall
Write-Step "Configuring firewall"
if (-not (Get-NetFirewallRule -Name "Allow-HTTPS-APP01" -ErrorAction SilentlyContinue)) {
    New-NetFirewallRule -Name "Allow-HTTPS-APP01" -DisplayName "Allow HTTPS" `
        -Direction Inbound -Protocol TCP -LocalPort 443 -Action Allow -Profile Domain -WhatIf:$WhatIf
}

Write-Progress -Activity "Build-AppServer" -Completed
Write-Host "Build complete."
```

### Register a scheduled task

```powershell
# Create a weekly log archive task
$action  = New-ScheduledTaskAction -Execute "powershell.exe" `
    -Argument "-NonInteractive -File C:\Scripts\Archive-IISLogs.ps1"
$trigger = New-ScheduledTaskTrigger -Weekly -DaysOfWeek Sunday -At "03:00"
$settings = New-ScheduledTaskSettingsSet -ExecutionTimeLimit (New-TimeSpan -Hours 2)
$principal = New-ScheduledTaskPrincipal -UserId "SYSTEM" -LogonType ServiceAccount

Register-ScheduledTask -TaskName "BrewInventory-LogArchive" `
    -Action $action -Trigger $trigger -Settings $settings -Principal $principal

# View the task
Get-ScheduledTask -TaskName "BrewInventory-LogArchive"
```

### Simple DSC configuration

```powershell
configuration BrewAppServer {
    param ([string]$ComputerName = "localhost")

    Node $ComputerName {
        WindowsFeature IIS {
            Name   = "Web-Server"
            Ensure = "Present"
        }
        File AppDir {
            DestinationPath = "C:\inetpub\brew-inventory"
            Type            = "Directory"
            Ensure          = "Present"
        }
        Service PrintSpooler {
            Name        = "Spooler"
            State       = "Stopped"
            StartupType = "Disabled"
        }
    }
}

# Generate the MOF and apply
BrewAppServer -OutputPath "C:\DSC\BrewAppServer"
Start-DscConfiguration -Path "C:\DSC\BrewAppServer" -Wait -Verbose -Force
```

## 8. Hands-on lab

**Lab C03-LAB20:** Write and run the idempotent app server build script.

See `labs/LAB20_Write_and_run_the_idempotent_app_server_build_script/README.md`.

**Goal:** Write and run `Build-AppServer.ps1` against a fresh APP01. Re-run it and confirm no errors. Register the log archive scheduled task. Test the -WhatIf mode.

## 9. Common mistakes and troubleshooting

| Mistake | Symptom | Fix |
|---|---|---|
| Non-idempotent script fails on re-run | "already exists" errors | Add existence checks before each Create operation |
| Scheduled task runs as the wrong user | Access denied to network paths | Use SYSTEM for local tasks; use a service account for network paths |
| DSC push apply fails | MOF not found or not applied | Generate MOF first with `BrewAppServer -OutputPath ...`; then `Start-DscConfiguration` |
| -WhatIf not propagated to inner functions | WhatIf mode runs real commands | Pass `-WhatIf:$WhatIf` to every cmdlet that supports it inside the function |

## 10. Best practices

- Always use -WhatIf to verify build scripts before first real run
- Log build script output to a file with `Start-Transcript -Path C:\Logs\build.log`
- Store build scripts in source control (Git) alongside the application code
- Write a validation function at the end of the build script that checks each setting was applied

## 11. Knowledge check

1. What does "idempotent" mean in the context of a server build script?
2. How do you check whether a Windows role is installed before attempting to install it?
3. What PowerShell parameter previews what a cmdlet will do without actually executing it?
4. What cmdlet registers a new Windows Scheduled Task?
5. What is the difference between PowerShell DSC and an imperative build script?
6. What cmdlet records all PowerShell session output (commands and results) to a log file?
7. What DSC keyword specifies which machine a configuration block applies to?
8. How do you apply a DSC configuration to the local machine after generating the MOF file?

## 12. Practical assignment

1. Write an idempotent PowerShell script that installs IIS and creates the BrewInventory application pool if they do not already exist.
2. Test the script with `-WhatIf` to confirm it lists the correct steps without making changes.
3. Run the script on a fresh APP01 and then run it again to confirm no errors on the second run.
4. Register a scheduled task that runs your script every Sunday at 02:00 as the SYSTEM account.

## 13. Lesson summary

Idempotent PowerShell build scripts use conditional checks (Test-Path, Get-WindowsFeature, Get-WebAppPool) to skip resources that already exist, ensuring re-runs are safe. The -WhatIf parameter enables dry-run previews without making changes. Scheduled tasks automate routine maintenance on a cron-like schedule. PowerShell DSC provides declarative configuration management with continuous state enforcement. Build scripts should be version-controlled, logged with Start-Transcript, and include validation functions that verify every setting was applied correctly.

## 14. Further learning

- Microsoft: PowerShell Desired State Configuration — learn.microsoft.com/powershell/dsc
- Microsoft: Scheduled Tasks PowerShell — learn.microsoft.com/powershell/module/scheduledtasks
- Lesson C14: Ansible — Ansible provides cross-platform idempotent automation as an alternative
