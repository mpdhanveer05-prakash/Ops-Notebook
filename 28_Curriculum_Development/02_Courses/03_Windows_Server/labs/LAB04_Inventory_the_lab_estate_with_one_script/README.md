# LAB04 — Inventory the lab estate with one script

## Goal

Write a PowerShell script that connects to DC01, DC02, and APP01, collects OS version, uptime, disk free space, IP configuration, and installed roles, then exports the results as an HTML report and a CSV file.

## Prerequisites

- Lab estate from LAB02 is running
- PowerShell remoting enabled on all three servers (done in LAB02/LAB03)
- CLIENT01 or the host machine as the control machine

## Parts

### Part 1 — Test remote connectivity

```powershell
$servers = "DC01","DC02","APP01"
foreach ($s in $servers) {
    Test-Connection -ComputerName $s -Count 1 -Quiet
}
```

### Part 2 — Collect inventory data

```powershell
$servers = "DC01","DC02","APP01"
$results = foreach ($s in $servers) {
    Invoke-Command -ComputerName $s -ScriptBlock {
        $os   = Get-CimInstance Win32_OperatingSystem
        $disk = Get-Volume | Where-Object DriveLetter -eq "C"
        $ip   = (Get-NetIPAddress -AddressFamily IPv4 |
                 Where-Object PrefixOrigin -eq Manual).IPAddress
        $roles = (Get-WindowsFeature | Where-Object Installed).Name -join "; "
        [PSCustomObject]@{
            Server       = $env:COMPUTERNAME
            OS           = $os.Caption
            LastBoot     = $os.LastBootUpTime
            UptimeDays   = [math]::Round(((Get-Date) - $os.LastBootUpTime).TotalDays, 1)
            IP           = $ip
            CDriveFreePct = [math]::Round($disk.SizeRemaining / $disk.Size * 100, 1)
            InstalledRoles = $roles
        }
    }
}
```

### Part 3 — Export results

```powershell
$outPath = "C:\Reports"
New-Item -ItemType Directory -Force -Path $outPath | Out-Null

$results | Export-Csv "$outPath\estate_inventory.csv" -NoTypeInformation

$html = $results | ConvertTo-Html -Title "Brewbase Estate Inventory $(Get-Date -Format 'yyyy-MM-dd')" `
    -PreContent "<h2>Lab Estate Report</h2>"
$html | Out-File "$outPath\estate_inventory.html"

Write-Output "Report saved to $outPath"
Invoke-Item "$outPath\estate_inventory.html"   # Opens in browser (Desktop Experience only)
```

## Validation

```powershell
# Confirm the CSV has three data rows
$csv = Import-Csv "C:\Reports\estate_inventory.csv"
if ($csv.Count -eq 3) { Write-Output "PASS: 3 servers in report" } else { Write-Output "FAIL" }

# Confirm HTML file exists and contains server names
$html = Get-Content "C:\Reports\estate_inventory.html" -Raw
foreach ($s in "DC01","DC02","APP01") {
    if ($html -match $s) { Write-Output "PASS: $s found in report" } else { Write-Output "FAIL: $s missing" }
}
```

## Cleanup

```powershell
Remove-Item "C:\Reports\estate_inventory.csv", "C:\Reports\estate_inventory.html" -Force -ErrorAction SilentlyContinue
```

## Review checklist

- [ ] Script collects data from all three servers without errors
- [ ] CSV file has exactly three data rows (one per server)
- [ ] HTML report opens in browser and shows server names, IPs, and uptime
- [ ] Disk free percentage is a number between 0 and 100
- [ ] InstalledRoles column is not empty for DC01
