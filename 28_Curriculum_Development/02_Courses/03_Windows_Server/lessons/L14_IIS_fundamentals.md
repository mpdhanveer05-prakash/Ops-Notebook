---
id: C03-L14
title: "IIS fundamentals"
course: C03
module: C03-M5
lesson_number: 14
status: draft
validated_on: null
level: intermediate
type: hands-on
estimated_minutes: 120
---

# IIS fundamentals

## 1. Lesson introduction

Internet Information Services (IIS) is the Windows web server used in enterprises to host internal web applications and APIs. This lesson introduces the IIS architecture — sites, applications, application pools — and teaches you to install and manage IIS with PowerShell's WebAdministration and IISAdministration modules, configure bindings, and read the IIS access and error logs to diagnose problems.

## 2. Prerequisites

| You need to be able to... | Taught in |
|---|---|
| Understand HTTP request/response and status codes | C01-L14 |
| Use PowerShell remoting | C03-L03 |

## 3. Learning objectives

After this lesson you will be able to:

- Install the Web Server (IIS) role with the features needed to host ASP.NET Core applications
- Create sites and application pools and explain the difference between them
- Configure HTTP and HTTPS bindings
- Read IIS access logs and use `Get-WebRequest` to understand request patterns
- Use the IIS event log and Failed Request Tracing to diagnose 500 errors

## 4. Conceptual explanation

### IIS architecture

IIS organises web hosting in a hierarchy:

- **Site:** A collection of bindings (IP, port, host header) and a root application; maps to a website the client connects to
- **Application:** A virtual path under a site; runs in its own application pool
- **Application pool:** An isolated worker process (w3wp.exe); each pool can run a different .NET version; a crash in one pool does not affect others
- **Virtual directory:** A file system path mapped to a URL path within an application

### Process model

HTTP.sys (kernel-mode driver) receives all HTTP requests and routes them to the correct application pool's w3wp.exe process. The World Wide Web Publishing Service (W3SVC) manages application pool lifecycles. This means IIS can handle requests at the kernel level before the application pool is even started.

### Key terms

| Term | Definition |
|---|---|
| Site | The top-level container bound to one or more IP:port:hostname combinations |
| Application pool | An isolated worker process group; each runs in its own w3wp.exe |
| Binding | The combination of protocol, IP, port, and host header that routes traffic to a site |
| w3wp.exe | The IIS worker process that runs your application code |
| applicationHost.config | The IIS master configuration file at `%windir%\system32\inetsrv\config` |

## 5. Architecture and working principles

```mermaid
%% C03-D12
graph TD
    CL["Client (browser / API caller)"]
    HS["HTTP.sys\n(kernel driver)"]
    W3SVC["W3SVC\n(service manager)"]
    WP1["w3wp.exe\nAppPool: BrewInventory"]
    WP2["w3wp.exe\nAppPool: DefaultAppPool"]
    CL -->|"HTTP/HTTPS"| HS
    HS -->|"Route by binding"| W3SVC
    W3SVC -->|"Activate pool"| WP1
    W3SVC -->|"Activate pool"| WP2
    WP1 -->|"Response"| HS
    HS -->|"Response"| CL
```

## 6. Real-world engineering examples

**Application pool isolation:** Brewbase hosts two internal web apps on APP01: the inventory API and an internal HR portal. When the HR portal crashed due to an unhandled exception, only its application pool recycled. The inventory API continued serving requests in its own pool, isolated from the crash. Without application pool isolation (all apps in DefaultAppPool), both apps would have been affected.

**Failed Request Tracing:** A developer reported intermittent 500 errors from the inventory API. IIS access logs showed 500 responses but no stack trace. Failed Request Tracing was enabled for status codes 500-599; it wrote a detailed XML trace showing that the error was a database connection timeout occurring 30 seconds into the request, confirming the database was under load.

## 7. Technical demonstration

### Install IIS

```powershell
# Install Web Server role with common features
Install-WindowsFeature -Name Web-Server, Web-Asp-Net45, Web-Net-Ext45, Web-Mgmt-Tools `
    -IncludeManagementTools -ComputerName APP01

# Install IISAdministration module
Install-Module -Name IISAdministration -Force
```

### Manage sites and application pools

```powershell
Import-Module WebAdministration

# Create a new application pool (.NET CLR None for ASP.NET Core)
New-WebAppPool -Name "BrewInventory"
Set-ItemProperty "IIS:\AppPools\BrewInventory" -Name managedRuntimeVersion -Value ""
Set-ItemProperty "IIS:\AppPools\BrewInventory" -Name processModel.identityType -Value "NetworkService"

# Create a new website
New-WebSite -Name "BrewInventory" -PhysicalPath "C:\inetpub\brew-inventory" `
    -ApplicationPool "BrewInventory" -Port 8080

# Start the site
Start-WebSite -Name "BrewInventory"
```

### Configure bindings

```powershell
# Add an HTTP binding on port 80 with a host header
New-WebBinding -Name "BrewInventory" -Protocol http -Port 80 -HostHeader "inventory.corp.brewbase.test"

# View all bindings
Get-WebBinding -Name "BrewInventory"
```

### Read IIS logs

```powershell
# Default log path
$logPath = "C:\inetpub\logs\LogFiles\W3SVC1"
Get-Item "$logPath\*.log" | Sort-Object LastWriteTime -Descending | Select-Object -First 5

# Parse recent 500 errors
Get-Content "$logPath\u_ex*.log" -Tail 1000 |
    Where-Object { $_ -match " 500 " } |
    Select-Object -Last 20
```

## 8. Hands-on lab

**Lab C03-LAB14:** The inventory site returns 503 Service Unavailable.

See `labs/LAB14_The_inventory_site_returns_503/README.md`.

**Goal:** Install IIS and create the inventory site. A fault script stops the application pool, misconfigures the physical path, and sets the wrong .NET runtime. Diagnose with IIS logs and event viewer; fix each fault.

## 9. Common mistakes and troubleshooting

| Mistake | Symptom | Fix |
|---|---|---|
| Application pool stopped | 503 Service Unavailable | Start the pool: `Start-WebAppPool -Name "BrewInventory"` |
| Physical path does not exist | 500.19 Configuration Error | Create the directory or correct the path |
| Wrong .NET runtime version | 500.21 for ASP.NET Core | Set managed runtime to empty string (no CLR) |
| Port already in use | Site fails to start | `netstat -ano | findstr :8080` to find the conflicting process |
| Firewall blocking the port | Connection refused from client | Add inbound rule for the port |

## 10. Best practices

- Always create a dedicated application pool per web application; never use DefaultAppPool for production apps
- Set the application pool identity to a least-privilege service account rather than NetworkService for production
- Enable Failed Request Tracing on development and staging environments for 500 errors
- Rotate and archive IIS logs; configure a log retention policy to prevent disk fill

## 11. Knowledge check

1. What is the relationship between a site, application, and application pool in IIS?
2. What worker process name runs application code in IIS?
3. What command creates a new IIS application pool in PowerShell?
4. Where are IIS access logs stored by default?
5. What HTTP status code indicates an application pool is stopped or the application crashed?
6. What IIS feature helps diagnose the root cause of 500 errors?
7. What kernel-mode component receives all HTTP requests before they reach the application pool?
8. What .NET managed runtime version should you specify for an ASP.NET Core application pool?

## 12. Practical assignment

1. Install the Web Server (IIS) role on APP01 with the WebAdministration module.
2. Create an application pool named `BrewInventory` with no managed runtime (for ASP.NET Core).
3. Create a website named `BrewInventory` on port 8080 pointing to `C:\inetpub\brew-inventory`.
4. Add a host header binding `inventory.corp.brewbase.test` on port 80.
5. Browse to `http://inventory.corp.brewbase.test` from CLIENT01 and confirm the default IIS page appears.

## 13. Lesson summary

IIS organizes web hosting into sites (bound to IP:port:hostname), applications (virtual paths within a site), and application pools (isolated worker processes). HTTP.sys receives requests at the kernel level and routes them to the correct pool. Each application pool runs as a separate w3wp.exe process, so a crash in one application does not affect others. IIS access logs record every request; Failed Request Tracing captures detailed error traces for 500 status codes. The most common operational issues are stopped application pools (503), wrong physical paths (500.19), and wrong .NET runtime versions (500.21).

## 14. Further learning

- Microsoft: IIS documentation — learn.microsoft.com/iis
- Microsoft: WebAdministration module — learn.microsoft.com/powershell/module/webadministration
- Lesson C03-L15: Hosting ASP.NET Core APIs over HTTPS
