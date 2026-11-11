<#
.SYNOPSIS
  C01-LAB06 for Hyper-V hosts: create, check, fix and remove the three "patient" VMs.

.DESCRIPTION
  Run in an administrator PowerShell on Windows 11 Pro/Enterprise/Education with Hyper-V.
  setup    exports the course VM's "clean-install" checkpoint once, gives each patient a small
           differencing disk on top of that export, and breaks c01-patient-a (network) and
           c01-patient-b (1 GB RAM, 1 vCPU). c01-patient-c's fault is applied inside the guest.
  check    prints PASS/FAIL lines for what the host can see; exit code 1 if anything fails.
  solution reference fix for the host-side faults.
  cleanup  removes the patients and the lab folder. "cleaned" verifies that cleanup worked.
  The course VM itself is never modified.

.EXAMPLE
  .\hyperv-lab06.ps1 -Action setup
#>
[CmdletBinding()]
param(
    [Parameter(Mandatory = $true)]
    [ValidateSet('setup', 'check', 'solution', 'cleanup', 'cleaned')]
    [string]$Action,
    [string]$VMName = 'c01-ubuntu',
    [string]$Snapshot = 'clean-install'
)

$ErrorActionPreference = 'Stop'
$Patients = @('c01-patient-a', 'c01-patient-b', 'c01-patient-c')
$LabRoot = Join-Path (Get-VMHost).VirtualHardDiskPath 'c01-lab06'
$script:Fails = 0

function Write-Result([bool]$Ok, [string]$Message) {
    if ($Ok) { Write-Output "PASS $Message" }
    else { Write-Output "FAIL $Message"; $script:Fails++ }
}

function Get-CourseSwitch {
    (Get-VMNetworkAdapter -VMName $VMName | Select-Object -First 1).SwitchName
}

function Stop-Patient([string]$Name) {
    $vm = Get-VM -Name $Name -ErrorAction SilentlyContinue
    if ($vm -and $vm.State -ne 'Off') {
        Write-Output "      shutting down $Name"
        Stop-VM -Name $Name -Force   # asks the guest to shut down via integration services
    }
}

switch ($Action) {
    'setup' {
        $src = Get-VM -Name $VMName
        $snap = Get-VMSnapshot -VMName $VMName -Name $Snapshot -ErrorAction SilentlyContinue
        if (-not $snap) { throw "VM '$VMName' has no checkpoint called '$Snapshot'. Create it as in C01-LAB05 step 10." }

        $baseDir = Join-Path $LabRoot 'base'
        $baseVhd = Get-ChildItem -Path $baseDir -Recurse -Filter '*.vhdx' -ErrorAction SilentlyContinue | Select-Object -First 1
        if (-not $baseVhd) {
            Write-Output "export checkpoint '$Snapshot' to $baseDir (one full copy of the disk; this takes a few minutes)"
            New-Item -ItemType Directory -Force -Path $baseDir | Out-Null
            Export-VMSnapshot -VMSnapshot $snap -Path $baseDir
            $baseVhd = Get-ChildItem -Path $baseDir -Recurse -Filter '*.vhdx' | Select-Object -First 1
        }

        $switch = Get-CourseSwitch
        foreach ($p in $Patients) {
            if (Get-VM -Name $p -ErrorAction SilentlyContinue) { Write-Output "skip  $p already exists"; continue }
            $child = Join-Path $LabRoot "$p.vhdx"
            New-VHD -Path $child -ParentPath $baseVhd.FullName -Differencing | Out-Null
            New-VM -Name $p -Generation 2 -MemoryStartupBytes $src.MemoryStartup -VHDPath $child -SwitchName $switch -Path $LabRoot | Out-Null
            Set-VMMemory -VMName $p -DynamicMemoryEnabled $false
            Set-VMProcessor -VMName $p -Count $src.ProcessorCount
            Set-VMFirmware -VMName $p -SecureBootTemplate MicrosoftUEFICertificateAuthority
            Set-VM -Name $p -AutomaticCheckpointsEnabled $false
            Write-Output "clone $p (differencing disk on $($baseVhd.Name))"
        }

        Disconnect-VMNetworkAdapter -VMName 'c01-patient-a'
        Set-VMMemory -VMName 'c01-patient-b' -StartupBytes 1GB
        Set-VMProcessor -VMName 'c01-patient-b' -Count 1

        Write-Output ''
        Write-Output 'Setup done. Three patients are waiting in Hyper-V Manager:'
        Write-Output '  c01-patient-a  "The internet stopped working. Firefox cannot find any site."'
        Write-Output '  c01-patient-b  "Everything is incredibly slow. Opening Settings takes forever."'
        Write-Output '  c01-patient-c  "Software Updater says there is not enough free disk space."'
        Write-Output ''
        Write-Output 'One more step: start c01-patient-c, log in, open Terminal and type this line exactly, then shut it down:'
        Write-Output '  sudo fallocate -l "$(( $(df --output=avail -B1M / | tail -n 1) - 150 ))M" /var/log/brewbase-sync.log'
    }

    'check' {
        $src = Get-VM -Name $VMName
        Write-Result ([bool](Get-VMSnapshot -VMName $VMName -Name $Snapshot -ErrorAction SilentlyContinue)) "$VMName still has checkpoint $Snapshot"
        $switch = Get-CourseSwitch
        foreach ($p in $Patients) {
            $vm = Get-VM -Name $p -ErrorAction SilentlyContinue
            if (-not $vm) { Write-Result $false "$p not found (run -Action setup)"; continue }
            $nicSwitch = (Get-VMNetworkAdapter -VMName $p | Select-Object -First 1).SwitchName
            Write-Result ($nicSwitch -eq $switch) "$p network adapter connected to '$nicSwitch' (course VM uses '$switch')"
            Write-Result ($vm.MemoryStartup -eq $src.MemoryStartup) "$p RAM $($vm.MemoryStartup / 1MB) MB (course VM $($src.MemoryStartup / 1MB) MB)"
            Write-Result ($vm.ProcessorCount -eq $src.ProcessorCount) "$p has $($vm.ProcessorCount) vCPUs (course VM $($src.ProcessorCount))"
        }
        Write-Output 'INFO not visible from the host - check inside each patient: df -h / (Use% below 90%), internet access, nproc and free -h, and an incident note per patient'
        if ($script:Fails -gt 0) { Write-Output "RESULT: $($script:Fails) check(s) failed"; exit 1 }
        Write-Output 'RESULT: all host-side checks passed'
    }

    'solution' {
        $src = Get-VM -Name $VMName
        $switch = Get-CourseSwitch
        foreach ($p in $Patients) {
            Stop-Patient $p
            Connect-VMNetworkAdapter -VMName $p -SwitchName $switch
            Set-VMMemory -VMName $p -StartupBytes $src.MemoryStartup
            Set-VMProcessor -VMName $p -Count $src.ProcessorCount
            Write-Output "fix  ${p}: adapter on '$switch', $($src.MemoryStartup / 1MB) MB RAM, $($src.ProcessorCount) vCPUs"
        }
        Write-Output 'Inside c01-patient-c: sudo rm /var/log/brewbase-sync.log, then df -h / to confirm.'
    }

    'cleanup' {
        foreach ($p in $Patients) {
            if (Get-VM -Name $p -ErrorAction SilentlyContinue) {
                Stop-VM -Name $p -TurnOff -Force -ErrorAction SilentlyContinue
                Remove-VM -Name $p -Force
                Write-Output "delete $p"
            } else { Write-Output "gone   $p" }
        }
        if (Test-Path $LabRoot) { Remove-Item -Path $LabRoot -Recurse -Force; Write-Output "delete $LabRoot" }
        Write-Output 'Cleanup done. Verify with: .\hyperv-lab06.ps1 -Action cleaned'
    }

    'cleaned' {
        Write-Result ([bool](Get-VM -Name $VMName -ErrorAction SilentlyContinue)) "course VM $VMName exists"
        foreach ($p in $Patients) {
            Write-Result (-not (Get-VM -Name $p -ErrorAction SilentlyContinue)) "$p removed"
        }
        Write-Result (-not (Test-Path $LabRoot)) "lab folder $LabRoot removed"
        if ($script:Fails -gt 0) { exit 1 }
    }
}
