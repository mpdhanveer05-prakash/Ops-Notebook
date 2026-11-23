# LAB14 — The inventory site returns 503

## Goal

Install IIS and create the BrewInventory site on APP01. A fault script stops the application pool, misconfigures the physical path, and sets the wrong .NET runtime. Diagnose with IIS logs and event viewer; fix each fault and confirm the site responds.

## Prerequisites

- APP01 joined to corp.brewbase.test
- DNS record for inventory.corp.brewbase.test pointing to APP01

## Parts

### Part 1 — Install IIS and create the site

```powershell
# On APP01
Install-WindowsFeature -Name Web-Server, Web-Mgmt-Tools -IncludeManagementTools

Import-Module WebAdministration

# Create content directory
New-Item -ItemType Directory -Path "C:\inetpub\brew-inventory" -Force
Set-Content "C:\inetpub\brew-inventory\index.html" "<h1>Brew Inventory API</h1>"

# Create application pool (no CLR for ASP.NET Core)
New-WebAppPool -Name "BrewInventory"
Set-ItemProperty "IIS:\AppPools\BrewInventory" -Name managedRuntimeVersion -Value ""

# Create site
New-WebSite -Name "BrewInventory" -PhysicalPath "C:\inetpub\brew-inventory" `
    -ApplicationPool "BrewInventory" -Port 8080
Start-WebSite -Name "BrewInventory"

# Add host header binding
New-WebBinding -Name "BrewInventory" -Protocol http -Port 80 `
    -HostHeader "inventory.corp.brewbase.test"
```

### Part 2 — Verify baseline

```powershell
# From APP01
Invoke-WebRequest -Uri "http://localhost:8080" -UseBasicParsing | Select-Object StatusCode
# Should return 200
```

### Part 3 — Fault injection

The fault script does one or more of the following:
- **Fault A:** Stops the BrewInventory application pool
- **Fault B:** Changes the physical path to a non-existent directory
- **Fault C:** Sets managed runtime version to "v4.0" (breaks ASP.NET Core)

### Part 4 — Diagnose and fix

```powershell
# Check site and pool status
Get-WebSite -Name "BrewInventory" | Select-Object Name, State
Get-WebAppPool -Name "BrewInventory" | Select-Object Name, State

# Check IIS access log
$log = "C:\inetpub\logs\LogFiles\W3SVC$($(Get-WebSite -Name 'BrewInventory').ID)"
Get-ChildItem $log | Sort-Object LastWriteTime -Descending | Select-Object -First 1 |
    ForEach-Object { Get-Content $_.FullName -Tail 20 }

# Check Application event log for WAS/W3SVC events
Get-WinEvent -LogName Application -MaxEvents 50 |
    Where-Object ProviderName -in "WAS","W3SVC","Microsoft-Windows-WAS" |
    Select-Object TimeCreated, Id, Message | Format-List

# Check physical path
(Get-WebConfigurationProperty -PSPath "IIS:\Sites\BrewInventory" -Filter "system.webServer/handlers" -Name ".").ConfigurationPathType
Get-ItemProperty "IIS:\Sites\BrewInventory" | Select-Object physicalPath

# Check managed runtime
Get-ItemProperty "IIS:\AppPools\BrewInventory" | Select-Object managedRuntimeVersion
```

**Fault A fix:** `Start-WebAppPool -Name "BrewInventory"`

**Fault B fix:**
```powershell
Set-ItemProperty "IIS:\Sites\BrewInventory" -Name physicalPath -Value "C:\inetpub\brew-inventory"
```

**Fault C fix:**
```powershell
Set-ItemProperty "IIS:\AppPools\BrewInventory" -Name managedRuntimeVersion -Value ""
Restart-WebAppPool -Name "BrewInventory"
```

### Part 5 — Verify repair

```powershell
Invoke-WebRequest -Uri "http://inventory.corp.brewbase.test" -UseBasicParsing | Select-Object StatusCode
# Should return 200
```

## Validation

```powershell
# Pool is running
$pool = Get-WebAppPool -Name "BrewInventory"
if ($pool.State -ne "Started") { Write-Warning "App pool not running" }

# Physical path correct
$path = (Get-ItemProperty "IIS:\Sites\BrewInventory").physicalPath
if ($path -ne "C:\inetpub\brew-inventory") { Write-Warning "Physical path wrong" }

# Runtime version empty
$rt = (Get-ItemProperty "IIS:\AppPools\BrewInventory").managedRuntimeVersion
if ($rt -ne "") { Write-Warning "Managed runtime version not empty — will break ASP.NET Core" }
```

## Review checklist

- [ ] IIS installed with management tools on APP01
- [ ] BrewInventory application pool created with no managed runtime
- [ ] Site created on port 8080 with host header binding on port 80
- [ ] All three faults identified and fixed using IIS logs and event viewer
- [ ] Site returns HTTP 200 from CLIENT01 after repair
