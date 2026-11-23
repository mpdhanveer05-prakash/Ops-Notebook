# L14 Knowledge Check — Hints

1. The three things form a containment hierarchy. A site contains applications; an application runs in a pool. Each runs its own process.

2. It is the executable name of the IIS worker process. It starts with w3 (for World Wide Web) and ends with p (for process).

3. The cmdlet starts with New-Web and ends with AppPool. It takes a -Name parameter.

4. IIS logs go under the inetpub folder on the system drive. Each site gets its own subfolder named after the site ID. Files are named with the date.

5. This is a 5xx status code. It does not mean the application threw an error (that is 500) — it means the pool was not available to receive the request at all.

6. This IIS feature writes a detailed XML trace for failing requests. Its name contains the word "Tracing" and the initials suggest it captures failed requests.

7. This is a kernel-mode driver that is part of Windows networking. It sits below IIS and handles all HTTP port listening.

8. ASP.NET Core is not a classic .NET Framework app. It manages its own runtime. The managed runtime version in the pool should be set to what value to signal "no CLR loaded"?
