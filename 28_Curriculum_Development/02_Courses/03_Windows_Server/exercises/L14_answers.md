# L14 Knowledge Check — Answers

1. A site is the top-level container bound to one or more IP:port:hostname combinations. An application is a virtual path within a site that maps to a physical directory and runs in an application pool. An application pool is an isolated worker process (w3wp.exe) that executes the application code. One site can contain multiple applications; each application runs in exactly one application pool. Multiple applications can share a pool.

2. w3wp.exe (Windows Worker Process). One instance runs per active application pool. It is managed by W3SVC (World Wide Web Publishing Service).

3. `New-WebAppPool -Name "BrewInventory"`. Then set properties: `Set-ItemProperty "IIS:\AppPools\BrewInventory" -Name managedRuntimeVersion -Value ""` for ASP.NET Core (no CLR).

4. Default log path: `C:\inetpub\logs\LogFiles\`. Each site has a folder named `W3SVCn` where n is the site ID. Log files are named `u_ex<date>.log` in W3C extended log format.

5. HTTP 503 Service Unavailable. This means the application pool is stopped, the pool reached its failure threshold, or the pool identity cannot be verified. Check Event Viewer → Windows Logs → Application for W3SVC/WAS errors.

6. Failed Request Tracing (FREB). Configure it in IIS Manager on the site level, specifying which status codes to trace (e.g. 500-599). Traces are written as XML files to `%SystemDrive%\inetpub\logs\FailedReqLogFiles\`. Each trace includes the full request pipeline, module execution times, and the error details.

7. HTTP.sys — the kernel-mode HTTP listener. It receives all HTTP/HTTPS requests before they reach the application pool. This allows Windows to handle request queuing, SSL termination, and kernel-mode caching. HTTP.sys listens on URLs registered via the HTTP Server API.

8. Empty string (no managed runtime). ASP.NET Core runs as a self-contained process or is hosted via the ASP.NET Core Module (ANCM); it does not need the .NET CLR loaded by IIS. Set: `Set-ItemProperty "IIS:\AppPools\BrewInventory" -Name managedRuntimeVersion -Value ""`. Setting it to v4.0 causes a 500.21 error for ASP.NET Core apps.
