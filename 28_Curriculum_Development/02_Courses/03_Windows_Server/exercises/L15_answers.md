# L15 Knowledge Check — Answers

1. In-process: ANCM loads the app directly into the IIS worker process (w3wp.exe). The app runs as a library inside w3wp, giving the lowest latency and simplest process management. Out-of-process: ANCM acts as a reverse proxy, forwarding requests to a separate Kestrel process. The app runs in its own process alongside IIS. In-process is preferred for production because it has lower overhead; out-of-process is useful when the app needs process isolation or when migrating from a self-hosted Kestrel setup.

2. The ASP.NET Core Hosting Bundle, which includes the .NET runtime and the ASP.NET Core Module (ANCM). Without it, IIS cannot load ASP.NET Core apps and returns HTTP 500. After installing, run `iisreset` to load ANCM into IIS.

3. `dotnet publish -c Release -o <output-path>`. The `-c Release` flag optimizes the output. The `-o` flag specifies the output directory. The output includes the app DLLs, appsettings.json, and a web.config that tells IIS to use ANCM.

4. `Cert:\LocalMachine\My` (the Local Computer Personal certificate store). IIS reads the server certificate from this store when establishing TLS. The certificate must include the private key. Use `Import-Certificate` or `Get-Certificate` (auto-enroll from AD CS) to place it there.

5. Group Policy distributes the root CA certificate from AD CS to the Trusted Root Certification Authorities store on all domain-joined computers. The Certificate Services Client — Auto-Enrollment Group Policy setting in Computer Configuration handles this. Non-domain-joined clients must have the root CA certificate installed manually.

6. `Get-Certificate -Template "WebServer" -DnsName "inventory.corp.brewbase.test" -CertStoreLocation "Cert:\LocalMachine\My"`. This requires the AD CS Web Enrollment role or access to an enterprise CA. The WebServer template must be published and the computer must have Enroll permission on the template.

7. Configure an HTTP binding (port 80) on the site, then add a URL Rewrite rule that redirects all HTTP traffic (301 or 302) to `https://{HTTP_HOST}/{R:1}`. Alternatively, return 307 Temporary Redirect to allow clients to cache the redirect. Keep the HTTP binding — do not remove it. Without the HTTP binding, clients get a connection refused error instead of a redirect.

8. The ASP.NET Core Module (ANCM). It is an IIS native module (`AspNetCoreModuleV2.dll`) installed by the Hosting Bundle. It intercepts requests to ASP.NET Core apps (identified by a `<aspNetCore>` handler in web.config) and either loads the app in-process or forwards requests to Kestrel.
