# LAB02 — Stand up the Brewbase Windows lab

## Goal

Create the four-VM Brewbase lab estate: DC01 and DC02 (Server Core), APP01 (Desktop Experience), and CLIENT01 (Windows 11 Enterprise evaluation). Configure static IPs, computer names, and NAT internet access. Take a post-install checkpoint on each VM.

## Prerequisites

- Host machine with at least 16 GB RAM and 120 GB free disk space
- Hyper-V enabled (Windows 11 Pro/Enterprise/Education) OR VirtualBox 7 installed
- Windows Server 2025 evaluation ISO downloaded from Microsoft Evaluation Center
- Windows 11 Enterprise evaluation ISO downloaded from Microsoft Evaluation Center

## Parts

### Part 1 — Create the internal switch and NAT (Hyper-V)

```powershell
# Run as Administrator on the Hyper-V host
New-VMSwitch -Name "LabSwitch" -SwitchType Internal
$idx = (Get-NetAdapter | Where-Object Name -like "*LabSwitch*").IfIndex
New-NetIPAddress -IPAddress 192.168.10.1 -PrefixLength 24 -InterfaceIndex $idx
New-NetNat -Name "LabNAT" -InternalIPInterfaceAddressPrefix 192.168.10.0/24
```

### Part 2 — Create the VMs

Create four Generation 2 VMs using the helper script below, or create them manually in Hyper-V Manager.

```powershell
$isoPath = "C:\ISO\WinServer2025_eval.iso"

foreach ($vm in @(
    @{Name="DC01"; RAM=2GB; VHD="C:\VMs\DC01.vhdx"},
    @{Name="DC02"; RAM=2GB; VHD="C:\VMs\DC02.vhdx"},
    @{Name="APP01"; RAM=4GB; VHD="C:\VMs\APP01.vhdx"}
)) {
    New-VM -Name $vm.Name -Generation 2 -MemoryStartupBytes $vm.RAM `
        -SwitchName "LabSwitch" -NewVHDPath $vm.VHD -NewVHDSizeBytes 60GB
    Add-VMDvdDrive -VMName $vm.Name -Path $isoPath
    Set-VMFirmware -VMName $vm.Name -FirstBootDevice (Get-VMDvdDrive -VMName $vm.Name)
}
```

Repeat for CLIENT01 using the Windows 11 ISO.

### Part 3 — Install Windows Server on DC01, DC02, APP01

For DC01 and DC02: select "Windows Server 2025 Standard (Server Core Installation)".
For APP01: select "Windows Server 2025 Standard (Desktop Experience)".

Complete the setup wizard on each VM. Set a strong Administrator password.

### Part 4 — Post-install configuration with sconfig and PowerShell

Repeat on each server VM (adjust name and IP per the lab IP plan):

```
sconfig
  Option 2: Computer Name → DC01
  Option 8: Network Settings → Static IP 192.168.10.10 / 255.255.255.0 / GW 192.168.10.1
  Option 6: DNS Server → 192.168.10.10 (DC01 only; DC02 → 192.168.10.10; APP01 → 192.168.10.10)
  Option 15: Exit to Command Line
```

Then in PowerShell on each server:

```powershell
Set-TimeZone -Name "India Standard Time"
Enable-PSRemoting -Force
Set-NetFirewallRule -DisplayGroup "Windows Remote Management" -Enabled True
```

### Part 5 — Install Windows 11 on CLIENT01

Install Windows 11 Enterprise evaluation. During setup, skip the Microsoft account requirement by using a local account (Shift+F10 → `oobe\bypassnro` if needed). After install, set IP 192.168.10.100 / 255.255.255.0 / GW 192.168.10.1 / DNS 192.168.10.10.

### Part 6 — Verify evaluation status

On each server:
```powershell
slmgr /dlv
```
Confirm the evaluation period is at least 170 days remaining.

### Part 7 — Take checkpoints

```powershell
# On the Hyper-V host — take a clean checkpoint on each VM
foreach ($name in "DC01","DC02","APP01","CLIENT01") {
    Checkpoint-VM -Name $name -SnapshotName "Post-install clean"
}
```

## Validation

Run the validation script from the host:

```powershell
# Check VM names and IPs (run from host)
foreach ($vm in "DC01","DC02","APP01") {
    $ip = (Invoke-Command -VMName $vm -Credential (Get-Credential) `
           -ScriptBlock { (Get-NetIPAddress -AddressFamily IPv4 |
                          Where-Object PrefixOrigin -eq Manual).IPAddress })
    Write-Output "$vm IP: $ip"
}
# Ping test
Test-Connection 192.168.10.10, 192.168.10.11, 192.168.10.20, 192.168.10.100 -Count 1
```

## Cleanup

The lab estate is used throughout the course. Do not delete VMs. When the 180-day evaluation period approaches expiry, run:

```powershell
# Reset evaluation (do NOT use on production systems)
slmgr /rearm
Restart-Computer -Force
```

## Review checklist

- [ ] DC01 at 192.168.10.10 responds to ping from host
- [ ] DC02 at 192.168.10.11 responds to ping from host
- [ ] APP01 at 192.168.10.20 responds to ping from host
- [ ] CLIENT01 at 192.168.10.100 responds to ping from host
- [ ] slmgr /dlv on each server shows > 170 days remaining
- [ ] "Post-install clean" checkpoint exists on all four VMs
- [ ] All VMs can ping 8.8.8.8 (internet via NAT)
