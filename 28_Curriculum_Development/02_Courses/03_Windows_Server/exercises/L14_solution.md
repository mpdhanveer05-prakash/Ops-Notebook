# L14 Knowledge Check — Solutions

1. Hierarchy: Site > Application > Application Pool (but a pool is not nested inside an application). A Site is bound to network endpoints (IP:port:hostname). It contains a root Application (/) and optionally child applications (/api, /admin). Each Application is assigned to an Application Pool — an isolated group of one or more w3wp.exe processes. When a site receives a request, HTTP.sys routes it to the pool of the matching application based on URL path. Pools are isolated: a crash in pool A does not affect pool B.

2. w3wp.exe. Located at `%WinDir%\System32\inetsrv\w3wp.exe`. Run `Get-Process w3wp` to see all active worker processes. Each process's command-line shows its application pool name: `w3wp.exe -ap "BrewInventory"`. High memory or CPU on a specific w3wp can be correlated to its pool name and then to the application it hosts.

3. Full creation sequence:
```powershell
New-WebAppPool -Name "BrewInventory"
Set-ItemProperty "IIS:\AppPools\BrewInventory" -Name managedRuntimeVersion -Value ""
Set-ItemProperty "IIS:\AppPools\BrewInventory" -Name enable32BitAppOnWin64 -Value $false
Set-ItemProperty "IIS:\AppPools\BrewInventory" -Name processModel.identityType -Value "NetworkService"
Start-WebAppPool -Name "BrewInventory"
```

4. Default log directory: `C:\inetpub\logs\LogFiles\`. Site 1 logs: `C:\inetpub\logs\LogFiles\W3SVC1\`. Each daily file: `u_ex261123.log` (for 23 November 2026). W3C extended format: each line has fields like `date time s-ip cs-method cs-uri-stem cs-uri-query s-port cs-username c-ip sc-status sc-bytes time-taken`.

5. HTTP 503 Service Unavailable. Causes: (a) application pool stopped manually, (b) pool auto-stopped due to rapid-fail protection (too many crashes in too short a time), (c) pool identity password expired. Fix: `Start-WebAppPool -Name "BrewInventory"`. Check Event Viewer → Application log for WAS (Windows Process Activation Service) events explaining why the pool stopped.

6. Failed Request Tracing (FREB — Failed Request Event Buffering). Enable: in IIS Manager, select the site, double-click "Failed Request Tracing Rules", add a rule for status 500-599. Trace files are XML at `%SystemDrive%\inetpub\logs\FailedReqLogFiles\W3SVC1\`. Open in a browser for a formatted view showing request execution timeline, all IIS modules, their execution times, and the specific error.

7. HTTP.sys — a kernel-mode driver in `%WinDir%\System32\drivers\http.sys`. All HTTP/HTTPS connections are terminated by HTTP.sys before reaching the application pool. Benefits: kernel-mode caching (cached responses served without waking the app pool), SSL/TLS offload, URL prefix registration, and request queuing when the pool is busy. Because HTTP.sys handles connections, the application pool can be recycled without dropping active connections.

8. Empty string (`""`). ASP.NET Core apps run as out-of-process (the app pool forwards requests to a Kestrel process) or in-process via the ASP.NET Core Module (ANCM). Neither requires the classic .NET CLR to be loaded by IIS. Setting `managedRuntimeVersion = ""` tells IIS not to load any managed runtime. Setting it to `v4.0` causes the pool to load the .NET 4.x CLR, which then fails to run ASP.NET Core, producing HTTP 500.21: "Handler 'aspNetCore' has a bad module 'AspNetCoreModuleV2' in its module list."
