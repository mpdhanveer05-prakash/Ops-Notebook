# LAB21 — The Brewbase inventory API is down (Course Capstone)

## Goal

A fault script introduces three simultaneous faults across the stack: DNS record deleted for inventory.corp.brewbase.test, IIS application pool stopped, and firewall rule blocking TCP 443 on APP01. Diagnose each layer systematically, fix all faults, write an incident report, and confirm the API is reachable from CLIENT01 on HTTPS.

## Prerequisites

- All previous labs completed through LAB15 (IIS + HTTPS) and LAB16 (Firewall)
- DNS record for inventory.corp.brewbase.test on DC01
- BrewInventory IIS site and application pool on APP01

## Scenario

**Reported by:** Shop manager (Brewbase North)
**Reported at:** 09:15
**Symptoms:** "The inventory system says 'connection refused' when we try to open it. It was working fine yesterday."

Apply the five-step methodology:
1. Define the problem
2. Gather evidence
3. Analyse layer by layer
4. Fix
5. Verify and write incident report

## Parts

### Part 1 — Define the problem

```
Time of failure: 09:15 (or when the fault script ran)
Who is affected: All shops (CLIENT01 cannot reach inventory.corp.brewbase.test)
Recent changes: Check change log / event log
Expected: API returns HTTP 200 on HTTPS
```

### Part 2 — Gather evidence

```powershell
# From CLIENT01 — test each layer

# Layer 1: DNS
Resolve-DnsName -Name "inventory.corp.brewbase.test" -ErrorAction SilentlyContinue
# If this fails, DNS is the first fault

# Layer 2: Network connectivity to APP01
Test-NetConnection -ComputerName APP01 -Port 443 -WarningAction SilentlyContinue
# If DNS resolves but TCP fails, check firewall

# Layer 3: IIS / application
Invoke-WebRequest -Uri "https://inventory.corp.brewbase.test" -UseBasicParsing -ErrorAction SilentlyContinue
# If TCP connects but HTTP fails, check IIS

# From APP01 — check IIS pool
Get-WebAppPool -Name "BrewInventory" | Select-Object Name, State
# From APP01 — check firewall
Get-NetFirewallRule -Name "Allow-HTTPS-APP01" | Select-Object Name, Enabled, Action
# From DC01 — check DNS
Get-DnsServerResourceRecord -ZoneName "corp.brewbase.test" -Name "inventory" -ErrorAction SilentlyContinue
```

### Part 3 — Analyse

Work through each layer's evidence. For this lab, the fault script has applied three faults:
- **Fault 1 (DNS):** The A record or CNAME for `inventory.corp.brewbase.test` has been deleted
- **Fault 2 (Firewall):** The Allow-HTTPS-APP01 inbound rule has been disabled or a Block rule added
- **Fault 3 (IIS):** The BrewInventory application pool has been stopped

### Part 4 — Fix

**Fix Fault 1 (DNS):**
```powershell
# On DC01 — restore the DNS record
Add-DnsServerResourceRecordCName -ZoneName "corp.brewbase.test" -Name "inventory" `
    -HostNameAlias "app01.corp.brewbase.test."
# Or restore A record if that was deleted:
# Add-DnsServerResourceRecordA -ZoneName "corp.brewbase.test" -Name "inventory" -IPv4Address "192.168.10.20"
```

**Fix Fault 2 (Firewall):**
```powershell
# On APP01 — re-enable the allow rule
Enable-NetFirewallRule -Name "Allow-HTTPS-APP01"
# Or remove the conflicting block rule:
# Get-NetFirewallRule -Direction Inbound -Action Block | Get-NetFirewallPortFilter | Where-Object LocalPort -eq 443
# Remove-NetFirewallRule -Name <block rule name>
```

**Fix Fault 3 (IIS):**
```powershell
# On APP01 — start the application pool
Start-WebAppPool -Name "BrewInventory"
```

### Part 5 — Verify

```powershell
# From CLIENT01
Resolve-DnsName -Name "inventory.corp.brewbase.test"
Test-NetConnection -ComputerName APP01 -Port 443
Invoke-WebRequest -Uri "https://inventory.corp.brewbase.test" -UseBasicParsing | Select-Object StatusCode
# All three should succeed: DNS resolves, TCP 443 open, HTTP 200
```

### Part 6 — Write incident report

Write a brief incident report (save to C:\Reports\IR-LAB21.txt):

```
INCIDENT REPORT — Brewbase Inventory API Outage

Date/Time: [date] 09:15
Reported By: Shop manager (Brewbase North)
Resolved By: [your name]
Resolution Time: [time to resolution]

SYMPTOM:
Inventory API unreachable from all shop locations.
Clients received connection errors when browsing to https://inventory.corp.brewbase.test.

ROOT CAUSE (3 faults):
1. DNS: CNAME record for inventory.corp.brewbase.test deleted from corp.brewbase.test zone on DC01
2. Firewall: Inbound Allow rule for TCP 443 on APP01 disabled
3. IIS: BrewInventory application pool stopped on APP01

TIMELINE:
09:15 — Failure reported by shop manager
09:18 — DNS resolution failure confirmed from CLIENT01
09:22 — Firewall block confirmed with Test-NetConnection
09:25 — IIS pool stopped state confirmed on APP01
09:28 — All three faults fixed (DNS record restored, firewall rule enabled, pool started)
09:30 — API confirmed reachable from CLIENT01

PREVENTION:
- DNS records should be managed via GitOps change request with peer review
- Firewall rules deployed via GPO (not manually) so they survive accidental deletion
- IIS application pool health monitored with an automated check that alerts on stopped state
```

## Validation

```powershell
# Full validation from CLIENT01
$dns = Resolve-DnsName "inventory.corp.brewbase.test" -ErrorAction SilentlyContinue
$tcp = Test-NetConnection APP01 -Port 443 -WarningAction SilentlyContinue
$http = Invoke-WebRequest "https://inventory.corp.brewbase.test" -UseBasicParsing -ErrorAction SilentlyContinue

if ($dns)         { Write-Host "[PASS] DNS resolves" } else { Write-Warning "[FAIL] DNS" }
if ($tcp.TcpTestSucceeded) { Write-Host "[PASS] TCP 443 open" } else { Write-Warning "[FAIL] Firewall" }
if ($http.StatusCode -eq 200) { Write-Host "[PASS] HTTPS 200 OK" } else { Write-Warning "[FAIL] IIS/app" }
```

## Review checklist

- [ ] Five-step troubleshooting methodology applied and documented
- [ ] DNS fault identified and fixed
- [ ] Firewall fault identified and fixed
- [ ] IIS application pool fault identified and fixed
- [ ] All three layers verified from CLIENT01 (DNS → TCP → HTTP)
- [ ] Incident report written with root causes and prevention actions
