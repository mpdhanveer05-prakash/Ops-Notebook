# LAB18 — APP01 is missing the latest security patch

## Goal

Configure Windows Update for Business via GPO with a 7-day deferral and Sunday maintenance window. Use PSWindowsUpdate to check and install updates on APP01. Build a fleet patch compliance report for all servers.

## Prerequisites

- All servers (DC01, DC02, APP01) joined to corp.brewbase.test
- Internet access or WSUS server available for update scanning
- PowerShell Gallery accessible (or PSWindowsUpdate copied manually)

## Parts

### Part 1 — Install PSWindowsUpdate on all servers

```powershell
# From DC01 (via Invoke-Command to all servers)
$servers = "DC01","DC02","APP01"
Invoke-Command -ComputerName $servers -ScriptBlock {
    Install-Module -Name PSWindowsUpdate -Force -AllowClobber -SkipPublisherCheck
}
```

### Part 2 — Check for available updates

```powershell
# Check on each server
Invoke-Command -ComputerName $servers -ScriptBlock {
    Get-WindowsUpdate -AcceptAll
} | Select-Object PSComputerName, KB, Title, Size
```

### Part 3 — Create WUfB GPO

```powershell
# Create GPO
$gpo = New-GPO -Name "Servers-UpdatePolicy"
New-GPLink -Name "Servers-UpdatePolicy" -Target "OU=Servers,DC=corp,DC=brewbase,DC=test"

# Configure via GPMC (Computer Config → Admin Templates → Windows Components → Windows Update → WUfB):
# - Select when Quality Updates are received: Deferred 7 days
# - Configure Automatic Updates: Scheduled install time 02:00, Day 1 (Sunday)
```

### Part 4 — Audit current patch state (fleet report)

```powershell
# Most recent patch per server
$report = Invoke-Command -ComputerName $servers -ScriptBlock {
    $latest = Get-HotFix | Sort-Object InstalledOn -Descending | Select-Object -First 1
    [PSCustomObject]@{
        Server      = $env:COMPUTERNAME
        LatestKB    = $latest.HotFixID
        InstalledOn = $latest.InstalledOn
        RebootPending = Test-Path "HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\WindowsUpdate\Auto Update\RebootRequired"
    }
}
$report | Format-Table -AutoSize
$report | Export-Csv "C:\Reports\PatchCompliance_$(Get-Date -Format yyyyMMdd).csv" -NoTypeInformation
```

### Part 5 — Install missing updates (if any)

```powershell
# Install all security updates on APP01 (requires reboot at end)
Invoke-Command -ComputerName APP01 -ScriptBlock {
    Install-WindowsUpdate -Category Security -AcceptAll -AutoReboot
}
```

### Part 6 — Verify after update

```powershell
# Check no pending reboot after maintenance window
Invoke-Command -ComputerName $servers -ScriptBlock {
    [PSCustomObject]@{
        Server = $env:COMPUTERNAME
        RebootPending = Test-Path "HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\WindowsUpdate\Auto Update\RebootRequired"
        LatestKB = (Get-HotFix | Sort-Object InstalledOn -Descending | Select-Object -First 1).HotFixID
    }
} | Format-Table
```

## Validation

```powershell
# All servers have no pending reboots
$pending = Invoke-Command -ComputerName $servers -ScriptBlock {
    Test-Path "HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\WindowsUpdate\Auto Update\RebootRequired"
}
$pending | Where-Object { $_ -eq $true } | ForEach-Object { Write-Warning "Reboot still pending on $_" }
```

## Review checklist

- [ ] PSWindowsUpdate installed on DC01, DC02, APP01
- [ ] Available updates identified on each server
- [ ] WUfB GPO created with 7-day quality update deferral
- [ ] Maintenance window set for Sunday 02:00
- [ ] Fleet patch report generated and saved to CSV
- [ ] All identified missing security patches installed
