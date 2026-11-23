---
id: C03-L15
title: "Hosting ASP.NET Core APIs over HTTPS"
course: C03
module: C03-M5
lesson_number: 15
status: draft
validated_on: null
level: intermediate
type: hands-on
estimated_minutes: 150
---

# Hosting ASP.NET Core APIs over HTTPS

## 1. Lesson introduction

The Brewbase inventory API is a .NET application that must be served over HTTPS with a valid certificate from the internal CA. This lesson teaches you to publish a .NET app, install the ASP.NET Core Hosting Bundle, configure the ASP.NET Core Module (ANCM) in IIS, obtain and bind an internal certificate from an Active Directory Certificate Services (AD CS) CA, and configure HTTPS redirect so that all HTTP traffic is upgraded automatically.

## 2. Prerequisites

| You need to be able to... | Taught in |
|---|---|
| Create IIS sites and application pools | C03-L14 |
| Explain TLS certificate trust chains | C01-L15 |

## 3. Learning objectives

After this lesson you will be able to:

- Publish a .NET app with `dotnet publish` and deploy it to an IIS physical path
- Install the ASP.NET Core Hosting Bundle and configure the ANCM in-process handler
- Request a web server certificate from an internal AD CS CA using the Certificates MMC
- Bind the certificate to an HTTPS site in IIS and configure HTTPS redirect
- Verify the HTTPS connection and diagnose common certificate trust errors

## 4. Conceptual explanation

### ASP.NET Core hosting models

ASP.NET Core apps can be hosted in IIS two ways:

- **In-process:** ANCM loads the app directly into the w3wp.exe worker process (better performance; default for new apps)
- **Out-of-process:** ANCM forwards requests to a Kestrel process running alongside IIS (similar to a reverse proxy)

For Brewbase's inventory API, in-process hosting is used because it has the lowest latency and simplest process model.

### HTTPS and certificates

IIS needs an X.509 server certificate whose Subject or Subject Alternative Name (SAN) matches the DNS name clients will use. For internal apps, this certificate comes from an internal CA (AD CS). The CA's root certificate must be in the client's Trusted Root CA store. Domain-joined machines get the internal root CA cert automatically via Group Policy.

### Key terms

| Term | Definition |
|---|---|
| ASP.NET Core Hosting Bundle | Installer that adds the .NET runtime and ANCM to Windows |
| ANCM | ASP.NET Core Module — IIS module that hosts .NET apps |
| AD CS | Active Directory Certificate Services — Windows PKI role |
| SAN | Subject Alternative Name — the DNS names a certificate is valid for |
| HTTPS redirect | Rule that sends HTTP requests to the HTTPS equivalent |

## 5. Architecture and working principles

```mermaid
%% C03-D13
sequenceDiagram
    participant CL as Client (browser)
    participant IIS as IIS (HTTP.sys)
    participant ANCM as ANCM Module
    participant APP as inventory-api (w3wp.exe)
    CL->>IIS: HTTPS :443 (TLS)
    IIS->>ANCM: Decrypted request
    ANCM->>APP: In-process invoke
    APP-->>ANCM: Response
    ANCM-->>IIS: Response
    IIS-->>CL: TLS-encrypted response
```

## 6. Real-world engineering examples

**Certificate trust failure:** After deploying the inventory API with an internal certificate, Chrome on the developer's laptop showed "NET::ERR_CERT_AUTHORITY_INVALID". The issue was that the developer's laptop was not domain-joined, so it did not automatically receive the internal CA's root certificate via Group Policy. Fix: manually install the internal CA root cert into the laptop's Trusted Root CA store. All domain-joined machines already trust the cert automatically.

**HTTP to HTTPS redirect:** The initial deployment served HTTPS on port 443 but left HTTP on port 80 without a redirect. API clients that hardcoded `http://` received an empty connection (the HTTP binding was removed). The fix was to keep the HTTP binding and add an IIS rewrite rule that redirects all HTTP requests to `https://inventory.corp.brewbase.test`.

## 7. Technical demonstration

### Publish the .NET app

```powershell
# On the build machine (or developer workstation)
cd C:\repos\brew-inventory
dotnet publish -c Release -o C:\publish\brew-inventory

# Copy to APP01
$dest = "\\APP01\c$\inetpub\brew-inventory"
Copy-Item -Path "C:\publish\brew-inventory\*" -Destination $dest -Recurse -Force
```

### Install the ASP.NET Core Hosting Bundle

```powershell
# Download and install on APP01 (run on APP01)
# The hosting bundle includes the runtime and ANCM
Invoke-WebRequest -Uri "https://aka.ms/dotnet/9.0/dotnet-hosting-win.exe" -OutFile "C:\temp\hosting-bundle.exe"
Start-Process -FilePath "C:\temp\hosting-bundle.exe" -ArgumentList "/quiet /norestart" -Wait

# Reset IIS to load ANCM
iisreset /restart
```

### Request a certificate from AD CS

```powershell
# On APP01 — request a web server certificate (requires RSAT CA tools or certreq)
$cert = Get-Certificate -Template "WebServer" -DnsName "inventory.corp.brewbase.test" `
    -CertStoreLocation "Cert:\LocalMachine\My"

# View the certificate
$cert.Certificate | Select-Object Thumbprint, Subject, NotAfter
```

### Bind the certificate to HTTPS

```powershell
Import-Module WebAdministration

# Add HTTPS binding with the certificate
$thumb = $cert.Certificate.Thumbprint
New-WebBinding -Name "BrewInventory" -Protocol https -Port 443 `
    -HostHeader "inventory.corp.brewbase.test" -SslFlags 1

# Assign the certificate to the binding
$binding = Get-WebBinding -Name "BrewInventory" -Protocol https
$binding.AddSslCertificate($thumb, "My")

# Add HTTP to HTTPS redirect using URL Rewrite (requires URL Rewrite module)
Add-WebConfigurationProperty -PSPath "IIS:\Sites\BrewInventory" `
    -Filter "system.webServer/rewrite/rules" -Name "." `
    -Value @{name="HTTP to HTTPS"; stopProcessing="true"}
```

### Verify HTTPS

```powershell
# From CLIENT01
Invoke-WebRequest -Uri "https://inventory.corp.brewbase.test" -UseBasicParsing
# From APP01 (self-test)
curl.exe -v https://inventory.corp.brewbase.test
```

## 8. Hands-on lab

**Lab C03-LAB15:** The inventory API is unreachable on HTTPS.

See `labs/LAB15_The_inventory_API_is_unreachable_on_HTTPS/README.md`.

**Goal:** Deploy the inventory app, install the hosting bundle, obtain a cert, and configure HTTPS. A fault script removes the HTTPS binding, corrupts the cert store binding, and breaks the app settings. Diagnose and fix each; validation confirms HTTPS from CLIENT01.

## 9. Common mistakes and troubleshooting

| Mistake | Symptom | Fix |
|---|---|---|
| Hosting Bundle not installed | 500.19 or 500.0 on first request | Install the .NET Hosting Bundle and run `iisreset` |
| Certificate not in LocalMachine\My | Cannot select cert for binding | Re-import cert: `Import-Certificate` |
| Client does not trust internal CA | ERR_CERT_AUTHORITY_INVALID | Install root CA cert to client Trusted Root CA store |
| HTTPS binding missing cert | 403.4 or SSL error | Assign certificate to the binding |
| Wrong SAN on certificate | ERR_CERT_COMMON_NAME_INVALID | Request new cert with correct DNS SANs |

## 10. Best practices

- Always use in-process hosting for ASP.NET Core on IIS for best performance
- Automate certificate renewal with AD CS templates that have auto-enrollment enabled
- Keep HTTP binding for redirect purposes; never remove it entirely
- Monitor certificate expiry with a scheduled task or monitoring tool — expired certs cause 100% outage

## 11. Knowledge check

1. What is the difference between ASP.NET Core in-process and out-of-process hosting in IIS?
2. What must be installed on the IIS server to host ASP.NET Core applications?
3. What command publishes a .NET application ready for deployment?
4. What type of certificate store do you place the IIS server certificate in?
5. Why do domain-joined clients automatically trust internal CA certificates?
6. What command requests a web server certificate from an AD CS CA?
7. What HTTP redirect pattern ensures all HTTP traffic is served over HTTPS?
8. What IIS module handles requests for ASP.NET Core applications?

## 12. Practical assignment

1. Publish the inventory-api .NET app and copy it to `C:\inetpub\brew-inventory` on APP01.
2. Install the ASP.NET Core Hosting Bundle on APP01 and run `iisreset`.
3. Request a web server certificate for `inventory.corp.brewbase.test` from the internal CA.
4. Add an HTTPS binding on port 443 with the certificate.
5. From CLIENT01, browse to `https://inventory.corp.brewbase.test` and confirm a valid HTTPS response.

## 13. Lesson summary

Hosting ASP.NET Core in IIS requires the ASP.NET Core Hosting Bundle (which includes ANCM). The app is published with `dotnet publish` and deployed to the IIS physical path. HTTPS requires a valid server certificate from a trusted CA bound to the HTTPS site binding. For internal apps in a domain, AD CS issues the certificate and Group Policy distributes the root CA trust to all domain members. HTTP to HTTPS redirects should be configured to prevent clients from connecting over unencrypted HTTP.

## 14. Further learning

- Microsoft: Host ASP.NET Core on Windows with IIS — learn.microsoft.com/aspnet/core/host-and-deploy/iis
- Microsoft: AD CS documentation — learn.microsoft.com/windows-server/networking/core-network-guide/cncg/server-certs
- Lesson C03-L14: IIS fundamentals
