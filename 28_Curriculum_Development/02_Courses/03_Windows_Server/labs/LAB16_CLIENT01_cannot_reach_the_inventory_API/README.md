# LAB16 — CLIENT01 cannot reach the inventory API

## Goal

Configure Windows Defender Firewall rules on APP01 via GPO for the inventory API. A fault script adds a conflicting block rule and disables the allow rule. Diagnose with firewall logs and WFP events; fix the conflict and confirm connectivity.

## Prerequisites

- APP01 running IIS with BrewInventory site (LAB14/LAB15)
- corp.brewbase.test domain built (LAB09)

## Parts

### Part 1 — Create firewall GPO

```powershell
# Create GPO
$gpo = New-GPO -Name "AppServers-FirewallRules"

# Link to App Servers OU (adjust OU path as needed)
New-GPLink -Name "AppServers-FirewallRules" `
    -Target "OU=AppServers,DC=corp,DC=brewbase,DC=test"

# Note: Add firewall rules in GPMC GUI:
# Computer Config → Windows Settings → Security Settings →
# Windows Defender Firewall with Advanced Security → Inbound Rules → New Rule
# Or use the PowerShell commands below directly on APP01 for the lab
```

### Part 2 — Apply rules on APP01 directly

```powershell
# Allow HTTPS inbound
New-NetFirewallRule -Name "Allow-HTTPS-APP01" -DisplayName "Allow HTTPS from CorpLAN" `
    -Direction Inbound -Protocol TCP -LocalPort 443 `
    -RemoteAddress "192.168.10.0/24" -Action Allow -Profile Domain

# Allow port 8080 for dev
New-NetFirewallRule -Name "Allow-IIS-8080" -DisplayName "Allow IIS 8080" `
    -Direction Inbound -Protocol TCP -LocalPort 8080 `
    -Action Allow -Profile Domain

# Enable firewall logging
Set-NetFirewallProfile -Profile Domain `
    -LogFileName "%systemroot%\system32\LogFiles\Firewall\pfirewall.log" `
    -LogMaxSizeKilobytes 4096 -LogBlocked True -LogAllowed True
```

### Part 3 — Verify baseline

```powershell
# From CLIENT01
Test-NetConnection -ComputerName APP01 -Port 443
# TcpTestSucceeded should be True
```

### Part 4 — Fault injection

The fault script does one or more of the following:
- **Fault A:** Disables the Allow-HTTPS-APP01 rule
- **Fault B:** Adds a Block rule for TCP 443 (Block wins over Allow)
- **Fault C:** Changes the Allow rule profile from Domain to Private (not active on domain network)

### Part 5 — Diagnose and fix

```powershell
# Check all rules for port 443
Get-NetFirewallRule -Direction Inbound | Where-Object Enabled -eq True |
    Get-NetFirewallPortFilter | Where-Object LocalPort -eq 443 |
    ForEach-Object {
        $rule = $_ | Get-NetFirewallRule
        [PSCustomObject]@{Name=$rule.Name; Action=$rule.Action; Enabled=$rule.Enabled; Profile=$rule.Profile}
    }

# Check firewall log on APP01
$log = "$env:SystemRoot\System32\LogFiles\Firewall\pfirewall.log"
Get-Content $log -Tail 100 | Select-String "443"

# Test from CLIENT01
Test-NetConnection -ComputerName APP01 -Port 443 -InformationLevel Detailed
```

**Fault A fix:** `Enable-NetFirewallRule -Name "Allow-HTTPS-APP01"`

**Fault B fix:** `Remove-NetFirewallRule -Name <block rule name>`

**Fault C fix:**
```powershell
Set-NetFirewallRule -Name "Allow-HTTPS-APP01" -Profile Domain
```

### Part 6 — Verify repair

```powershell
# From CLIENT01
Test-NetConnection -ComputerName APP01 -Port 443
# TcpTestSucceeded : True

Invoke-WebRequest -Uri "https://inventory.corp.brewbase.test" -UseBasicParsing | Select-Object StatusCode
```

## Validation

```powershell
# Allow rule exists, is enabled, and has Domain profile
$rule = Get-NetFirewallRule -Name "Allow-HTTPS-APP01" -ErrorAction SilentlyContinue
if (-not $rule -or $rule.Enabled -eq "False") { Write-Warning "Allow rule not enabled" }
if ($rule.Profile -ne "Domain" -and $rule.Profile -ne "Any") { Write-Warning "Rule not on Domain profile" }

# No block rule for 443
$blocks = Get-NetFirewallRule -Direction Inbound -Action Block -Enabled True |
    Get-NetFirewallPortFilter | Where-Object LocalPort -eq "443"
if ($blocks) { Write-Warning "Block rule still active for port 443" }
```

## Review checklist

- [ ] Inbound Allow rules created for TCP 443 and 8080 on Domain profile
- [ ] Firewall logging enabled for Domain profile
- [ ] All three faults identified using firewall log and Get-NetFirewallRule
- [ ] All three faults fixed
- [ ] Test-NetConnection confirms port 443 reachable from CLIENT01
