# LAB07 — Why did APP01 restart at 03:12?

## Goal

A scenario script generates an unexpected restart, failed logon attempts, and a crashing service on APP01. Using only event log evidence, build a timeline, identify the account under attack, the restart cause, and the failing service. Export the evidence.

## Prerequisites

- Lab estate from LAB02 is running
- APP01 accessible as Administrator
- L07 lesson completed; Get-WinEvent commands understood

## Parts

### Part 1 — Run the scenario script

On APP01, run the scenario injection script (provided by the instructor or simulated below):

```powershell
# Simulate the scenario events on APP01
# 1. Write failed logon simulation events
$source = "BrewbaseLab"
if (-not [System.Diagnostics.EventLog]::SourceExists($source)) {
    New-EventLog -LogName Application -Source $source
}
Write-EventLog -LogName Application -Source $source -EventId 1001 -EntryType Warning `
    -Message "Simulated: 15 failed logon attempts for user 'admin' from 192.168.10.50 between 02:50 and 03:00"

# 2. Write an unexpected restart simulation event
Write-EventLog -LogName Application -Source $source -EventId 1002 -EntryType Error `
    -Message "Simulated: Unexpected power loss event at 03:12 — check System log event IDs 6008 and 41"

# 3. Write a service crash simulation
Write-EventLog -LogName Application -Source $source -EventId 1003 -EntryType Error `
    -Message "Simulated: BrewbaseSync service crashed 3 times between 03:15 and 03:45 (System log event 7034)"
```

### Part 2 — Build the timeline from event logs

Using only event log queries, answer each question:

**Question 1:** When did APP01 last have an unexpected shutdown?

```powershell
Get-WinEvent -FilterHashtable @{LogName='System'; Id=@(6008,41)} -MaxEvents 10 |
  Select-Object TimeCreated, Id, LevelDisplayName, Message | Format-List
```

**Question 2:** Were there failed logon attempts around the restart time?

```powershell
Get-WinEvent -FilterHashtable @{LogName='Security'; Id=4625; StartTime=(Get-Date).AddHours(-24)} |
  Select-Object TimeCreated, @{n='User';e={$_.Properties[5].Value}}, @{n='IP';e={$_.Properties[19].Value}} |
  Sort-Object TimeCreated
```

**Question 3:** Which service crashed after the restart?

```powershell
Get-WinEvent -FilterHashtable @{LogName='System'; Id=7034; StartTime=(Get-Date).AddHours(-24)} |
  Select-Object TimeCreated, Message | Format-List
```

### Part 3 — Export evidence

```powershell
$evidence = @()
$evidence += Get-WinEvent -FilterHashtable @{LogName='System'; Id=@(6008,41,7034,7036)} -MaxEvents 50
$evidence += Get-WinEvent -FilterHashtable @{LogName='Application'; ProviderName='BrewbaseLab'} -MaxEvents 10 -ErrorAction SilentlyContinue
$evidence | Select-Object TimeCreated, LogName, Id, LevelDisplayName, ProviderName, Message |
  Sort-Object TimeCreated |
  Export-Csv "C:\Evidence\lab07_incident_timeline.csv" -NoTypeInformation
Write-Output "Evidence exported to C:\Evidence\lab07_incident_timeline.csv"
```

### Part 4 — Write the incident note

Based on your findings, write a brief incident note covering:
- Time of unexpected restart
- Evidence used (event IDs and log names)
- Failed logon pattern (if present)
- Service affected after restart
- Recommended follow-up actions

## Validation

```powershell
# Evidence file exists
Test-Path "C:\Evidence\lab07_incident_timeline.csv"

# CSV contains events
(Import-Csv "C:\Evidence\lab07_incident_timeline.csv").Count -gt 0
```

## Cleanup

```powershell
Remove-Item "C:\Evidence\lab07_incident_timeline.csv" -ErrorAction SilentlyContinue
Remove-EventLog -Source "BrewbaseLab" -ErrorAction SilentlyContinue
```

## Review checklist

- [ ] Timeline of events constructed using Get-WinEvent only
- [ ] Unexpected restart identified from event log evidence (not from memory)
- [ ] Service crash events identified by name and time
- [ ] Evidence exported to CSV
- [ ] Incident note written with event ID citations
