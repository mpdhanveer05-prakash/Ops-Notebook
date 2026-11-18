#Requires -Version 5.1
# Lists script block logging events (4104) that contain a marker text, newest first.
# Normal blocks are only logged when script block logging is enabled by policy (administrator).
# Without it, only blocks that PowerShell itself rates suspicious are logged (as Warning).
[CmdletBinding()]
param(
    [Parameter(Mandatory)][string]$Marker,
    [int]$Newest = 500
)
$ev = Get-WinEvent -FilterHashtable @{ LogName = 'Microsoft-Windows-PowerShell/Operational'; Id = 4104 } -MaxEvents $Newest -ErrorAction SilentlyContinue
$hits = @($ev | Where-Object { $_.Message -like "*$Marker*" })
if ($hits.Count -eq 0) { "No 4104 event contains '$Marker' in the newest $Newest events. Is script block logging enabled?"; return }
$hits | ForEach-Object {
    [pscustomobject]@{ Time = $_.TimeCreated; Level = $_.LevelDisplayName; Chars = $_.Message.Length }
}
