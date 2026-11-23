# LAB15 — The inventory API is unreachable on HTTPS

## Goal

Deploy the Brewbase inventory API to APP01 over HTTPS with an internal CA certificate. A fault script removes the HTTPS binding, corrupts the cert binding, and breaks the ANCM configuration. Diagnose and fix each; validation confirms HTTPS from CLIENT01.

## Prerequisites

- IIS installed on APP01 (LAB14)
- AD CS CA installed in the domain (required for internal certificate)
- CLIENT01 domain-joined (auto-trusts internal CA)

## Parts

### Part 1 — Deploy the app

```powershell
# On APP01 — create app directory and place a stub index
New-Item -ItemType Directory -Path "C:\inetpub\brew-inventory" -Force

# Create a minimal web.config (simulates dotnet publish output for lab)
Set-Content "C:\inetpub\brew-inventory\web.config" @'
<?xml version="1.0" encoding="utf-8"?>
<configuration>
  <system.webServer>
    <handlers>
      <add name="aspNetCore" path="*" verb="*" modules="AspNetCoreModuleV2" resourceType="Unspecified" />
    </handlers>
    <aspNetCore processPath="dotnet" arguments=".\inventory-api.dll" stdoutLogEnabled="false" hostingModel="inprocess" />
  </system.webServer>
</configuration>
'@
```

### Part 2 — Request and bind certificate

```powershell
# Request cert from internal CA
$cert = Get-Certificate -Template "WebServer" -DnsName "inventory.corp.brewbase.test" `
    -CertStoreLocation "Cert:\LocalMachine\My"

$thumb = $cert.Certificate.Thumbprint

# Add HTTPS binding
Import-Module WebAdministration
New-WebBinding -Name "BrewInventory" -Protocol https -Port 443 `
    -HostHeader "inventory.corp.brewbase.test" -SslFlags 1

$binding = Get-WebBinding -Name "BrewInventory" -Protocol https
$binding.AddSslCertificate($thumb, "My")
```

### Part 3 — Add HTTP to HTTPS redirect

```powershell
# Requires URL Rewrite module; add redirect rule to web.config
$rewriteXml = @'
<rewrite>
  <rules>
    <rule name="HTTP to HTTPS" stopProcessing="true">
      <match url="(.*)" />
      <conditions><add input="{HTTPS}" pattern="^OFF$" /></conditions>
      <action type="Redirect" url="https://{HTTP_HOST}/{R:1}" redirectType="Permanent" />
    </rule>
  </rules>
</rewrite>
'@
# (In practice, add this to web.config system.webServer section or via Set-WebConfigurationProperty)
```

### Part 4 — Fault injection

The fault script does one or more of the following:
- **Fault A:** Removes the HTTPS binding from the BrewInventory site
- **Fault B:** Removes the certificate from `Cert:\LocalMachine\My` (binding has no cert)
- **Fault C:** Sets `hostingModel` in web.config to `outofprocess` without a Kestrel process running (500)

### Part 5 — Diagnose and fix

```powershell
# Check HTTPS binding
Get-WebBinding -Name "BrewInventory" -Protocol https

# Check certificate in store
Get-ChildItem Cert:\LocalMachine\My | Where-Object Subject -like "*inventory*"

# Check SSL binding (netsh)
netsh http show sslcert hostnameport=inventory.corp.brewbase.test:443

# Test from APP01
curl.exe -k https://localhost -H "Host: inventory.corp.brewbase.test"

# Check IIS event log
Get-WinEvent -LogName "Microsoft-Windows-IIS-W3SVC-WP/Analytic" -MaxEvents 20 -ErrorAction SilentlyContinue
```

**Fault A fix:** Re-add HTTPS binding (see Part 2 above).

**Fault B fix:** Re-request the certificate from AD CS (see Part 2) and re-bind.

**Fault C fix:** Edit web.config — set `hostingModel="inprocess"`.

### Part 6 — Verify repair

```powershell
# From CLIENT01
Invoke-WebRequest -Uri "https://inventory.corp.brewbase.test" -UseBasicParsing | Select-Object StatusCode
# Expect 200

# Verify redirect
Invoke-WebRequest -Uri "http://inventory.corp.brewbase.test" -MaximumRedirection 0 -ErrorAction SilentlyContinue |
    Select-Object StatusCode, Headers
# Expect 301 with Location: https://...
```

## Validation

```powershell
# HTTPS binding exists
$b = Get-WebBinding -Name "BrewInventory" -Protocol https
if (-not $b) { Write-Warning "HTTPS binding missing" }

# Certificate is in LocalMachine\My
$c = Get-ChildItem Cert:\LocalMachine\My | Where-Object { $_.Subject -like "*inventory*" -and $_.NotAfter -gt (Get-Date) }
if (-not $c) { Write-Warning "Certificate missing or expired" }
```

## Review checklist

- [ ] App deployed to C:\inetpub\brew-inventory with correct web.config
- [ ] Internal CA certificate requested and in LocalMachine\My store
- [ ] HTTPS binding on port 443 with certificate assigned
- [ ] HTTP to HTTPS redirect configured
- [ ] All three faults identified and fixed
- [ ] CLIENT01 reaches https://inventory.corp.brewbase.test with valid certificate
