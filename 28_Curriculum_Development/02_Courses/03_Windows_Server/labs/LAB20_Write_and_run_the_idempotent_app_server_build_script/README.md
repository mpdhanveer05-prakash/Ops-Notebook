# LAB20 — Write and run the idempotent app server build script

## Goal

Write Build-AppServer.ps1 as an idempotent PowerShell script. Run it on a fresh APP01, then run it again and confirm no errors on the second run. Register a log archive scheduled task. Test WhatIf mode.

## Prerequisites

- APP01 joined to corp.brewbase.test
- PowerShell 5.1 or later on APP01

## Parts

### Part 1 — Write the script

Create `C:\Scripts\Build-AppServer.ps1` on APP01 with the following structure. Each section uses a conditional check for idempotency.

```powershell
#Requires -RunAsAdministrator
param (
    [string]$SiteName    = "BrewInventory",
    [string]$AppPool     = "BrewInventory",
    [string]$PhysPath    = "C:\inetpub\brew-inventory",
    [switch]$WhatIf
)

Start-Transcript -Path "C:\Logs\Build-AppServer_$(Get-Date -Format yyyyMMdd_HHmmss).log" -ErrorAction SilentlyContinue

function Test-Step {
    param([string]$Name, [scriptblock]$Check, [scriptblock]$Apply)
    if (-not (& $Check)) {
        Write-Host "[ ] $Name — applying..."
        & $Apply
    } else {
        Write-Host "[x] $Name — already correct"
    }
}

# Step 1 — IIS
Test-Step "IIS installed" `
    { (Get-WindowsFeature Web-Server).Installed } `
    { Install-WindowsFeature -Name Web-Server, Web-Mgmt-Tools -IncludeManagementTools -WhatIf:$WhatIf }

# Step 2 — Physical path
Test-Step "Physical path exists" `
    { Test-Path $PhysPath } `
    { New-Item -ItemType Directory -Path $PhysPath -WhatIf:$WhatIf }

# Step 3 — App pool
Import-Module WebAdministration
Test-Step "App pool $AppPool exists" `
    { $null -ne (Get-WebAppPool -Name $AppPool -ErrorAction SilentlyContinue) } `
    {
        New-WebAppPool -Name $AppPool -WhatIf:$WhatIf
        if (-not $WhatIf) { Set-ItemProperty "IIS:\AppPools\$AppPool" -Name managedRuntimeVersion -Value "" }
    }

# Step 4 — Site
Test-Step "Site $SiteName exists" `
    { $null -ne (Get-WebSite -Name $SiteName) } `
    { New-WebSite -Name $SiteName -PhysicalPath $PhysPath -ApplicationPool $AppPool -Port 8080 -WhatIf:$WhatIf }

# Step 5 — Firewall
Test-Step "Firewall rule Allow-HTTPS-APP01 exists" `
    { $null -ne (Get-NetFirewallRule -Name "Allow-HTTPS-APP01" -ErrorAction SilentlyContinue) } `
    {
        New-NetFirewallRule -Name "Allow-HTTPS-APP01" -DisplayName "Allow HTTPS" `
            -Direction Inbound -Protocol TCP -LocalPort 443 -Action Allow -Profile Domain -WhatIf:$WhatIf
    }

Write-Host "Build complete."
Stop-Transcript -ErrorAction SilentlyContinue
```

### Part 2 — Test with WhatIf

```powershell
# From APP01 — preview without making changes
powershell.exe -ExecutionPolicy Bypass -File C:\Scripts\Build-AppServer.ps1 -WhatIf
# Should print each "What if:" line without making any changes
```

### Part 3 — Run for real (first run)

```powershell
# Remove IIS first to test a fresh state (if already installed)
# Uninstall-WindowsFeature Web-Server  # Only if you want to test from scratch

powershell.exe -ExecutionPolicy Bypass -File C:\Scripts\Build-AppServer.ps1
# Should print "[ ] IIS installed — applying..." etc.
```

### Part 4 — Re-run (idempotency check)

```powershell
powershell.exe -ExecutionPolicy Bypass -File C:\Scripts\Build-AppServer.ps1
# Should print "[x] ... — already correct" for every step — no changes made
```

### Part 5 — Register log archive scheduled task

```powershell
# Create a simple archive script first
New-Item -ItemType Directory C:\Scripts -Force
Set-Content C:\Scripts\Archive-IISLogs.ps1 @'
$logDir = "C:\inetpub\logs\LogFiles"
$archiveDir = "C:\inetpub\logs\Archive"
New-Item -ItemType Directory $archiveDir -Force | Out-Null
Get-ChildItem $logDir -Recurse -Filter "*.log" |
    Where-Object LastWriteTime -lt (Get-Date).AddDays(-7) |
    ForEach-Object {
        $zip = Join-Path $archiveDir "$($_.BaseName)_$(Get-Date -Format yyyyMMdd).zip"
        Compress-Archive -Path $_.FullName -DestinationPath $zip -Force
        Remove-Item $_.FullName
    }
'@

# Register the scheduled task
$action    = New-ScheduledTaskAction -Execute "powershell.exe" -Argument "-NonInteractive -File C:\Scripts\Archive-IISLogs.ps1"
$trigger   = New-ScheduledTaskTrigger -Weekly -DaysOfWeek Sunday -At "03:00"
$settings  = New-ScheduledTaskSettingsSet -ExecutionTimeLimit (New-TimeSpan -Hours 2) -StartWhenAvailable
$principal = New-ScheduledTaskPrincipal -UserId "SYSTEM" -LogonType ServiceAccount -RunLevel Highest

Register-ScheduledTask -TaskName "BrewInventory-LogArchive" `
    -Action $action -Trigger $trigger -Settings $settings -Principal $principal

# Verify
Get-ScheduledTask -TaskName "BrewInventory-LogArchive" | Select-Object TaskName, State
```

## Validation

```powershell
# Check IIS installed
if ((Get-WindowsFeature Web-Server).Installed) { Write-Host "[PASS] IIS installed" }
else { Write-Warning "[FAIL] IIS not installed" }

# Check site exists
if (Get-WebSite -Name "BrewInventory") { Write-Host "[PASS] BrewInventory site exists" }
else { Write-Warning "[FAIL] BrewInventory site missing" }

# Check task registered
if (Get-ScheduledTask -TaskName "BrewInventory-LogArchive" -ErrorAction SilentlyContinue) { Write-Host "[PASS] Scheduled task registered" }
else { Write-Warning "[FAIL] Scheduled task missing" }

# Check no errors on re-run (run script again)
$output = & powershell.exe -ExecutionPolicy Bypass -File C:\Scripts\Build-AppServer.ps1
if ($output -notmatch "Error|Exception") { Write-Host "[PASS] Re-run produced no errors" }
else { Write-Warning "[FAIL] Re-run produced errors" }
```

## Review checklist

- [ ] Build-AppServer.ps1 written with idempotency checks for all 5 steps
- [ ] WhatIf mode tested — no changes made, all steps printed
- [ ] First real run succeeds — all steps applied
- [ ] Second run succeeds — all steps show as already correct
- [ ] Log archive scheduled task registered for Sunday 03:00
- [ ] Validation script shows all PASS
