# C07-L15 Diagnose and fix broken remoting: reference solution and marking notes

**Not run.** The lab needs PowerShell 7 and two VMs that were not available on the authoring machine. The fault and inventory scripts in `labs/LAB15_Remoting_Worked_Yesterday/files/` were syntax-checked only (`bash -n`, PowerShell parser: zero errors). The SSH client transport messages `Could not resolve hostname ...` and `Connection timed out` were recorded on Windows 11; everything else below is the expected behaviour, to be confirmed on the lab VMs.

## The four faults

| # | Where | Fault (script) | Layer | Evidence | Fix |
|---|---|---|---|---|---|
| 1 | Ubuntu VM | `Subsystem powershell` line removed (`break-linux.sh`) | 7 endpoint/subsystem | `ssh` logs in; `New-PSSession -HostName` ends with `subsystem request failed on channel 0` | Re-add the line, `sshd -t`, restart `ssh` |
| 2 | Ubuntu VM | `authorized_keys` emptied (`break-linux.sh`) | 5 authentication | `ssh -v` shows the key offered and `Permission denied (publickey)` | Restore from `authorized_keys.lab15.bak` or append the public key; modes 700/600 |
| 3 | Windows VM | WinRM stopped and disabled (`break-windows.ps1`) | 3 service | `Test-WSMan win1` fails; with the firewall fixed the connection is refused | `Set-Service WinRM -StartupType Automatic; Start-Service WinRM` |
| 4 | Windows VM | Firewall rule blocking 5985 (`break-windows.ps1`) | 2 network | `Test-NetConnection win1 -Port 5985` fails; timed out rather than refused | Remove rule `LAB15-block-5985` |

Order matters: the firewall (layer 2) masks the stopped service (layer 3), so a learner who restarts WinRM first will still see failure and may wrongly conclude the restart did nothing.

## A `Test-BrewRemoting` outline

```powershell
function Test-BrewRemoting {
    [CmdletBinding()]
    param([Parameter(Mandatory, ValueFromPipeline)][string[]]$HostName,
          [ValidateSet('SSH','WinRM')][string]$Transport = 'SSH',
          [string]$UserName, [string]$KeyFilePath)
    process {
        foreach ($h in $HostName) {
            $port = if ($Transport -eq 'SSH') { 22 } else { 5985 }
            $r = [ordered]@{ Host = $h; Name = 'Fail'; Port = 'Fail'; Session = 'Fail'; FailingLayer = $null }
            if (Resolve-DnsName $h -ErrorAction SilentlyContinue) { $r.Name = 'Pass' }
            if ($r.Name -eq 'Pass' -and (Test-NetConnection $h -Port $port -InformationLevel Quiet -WarningAction SilentlyContinue)) { $r.Port = 'Pass' }
            if ($r.Port -eq 'Pass') {
                try {
                    $s = if ($Transport -eq 'SSH') { New-PSSession -HostName $h -UserName $UserName -KeyFilePath $KeyFilePath -ErrorAction Stop }
                         else { New-PSSession -ComputerName $h -ErrorAction Stop }
                    $r.Session = 'Pass'; Remove-PSSession $s
                } catch { $r.Error = $_.Exception.Message }
            }
            $r.FailingLayer = ($r.GetEnumerator() | Where-Object { $_.Key -in 'Name','Port','Session' -and $_.Value -eq 'Fail' } | Select-Object -First 1).Key
            [pscustomobject]$r
        }
    }
}
```

This outline was **not run** (no PowerShell 7 or targets); it uses only commands available in both editions except `-HostName`. Markers should run it against a reachable host, an unresolvable name and a host with a blocked port.

## Marking notes

| Criterion | Evidence | Common errors |
|---|---|---|
| Four faults by layer | `FINDINGS.md` with commands and output | Guessing from the description of the faults; "restarted everything" |
| Fixes applied one at a time | Notes show retesting after each fix | Fixing all four then retesting |
| Function | Returns objects; the failing layer is named for an unreachable host | Returns formatted text; swallows errors |
| `CHOICE.md` | At least three criteria; says what would change the answer | Preference without criteria; ignoring JEA or PowerShell 5.1 limits |
