#Requires -Version 5.1
# Lab script 2: says which log files it WOULD delete (older than KeepDays). Never deletes anything.
[CmdletBinding()]
param([string]$LogDir = (Join-Path ([IO.Path]::GetTempPath()) 'brewops\logs'))
$KeepDays = 14
$limit = (Get-Date).AddDays(-$KeepDays)
if (-not (Test-Path -LiteralPath $LogDir)) { "No log folder at $LogDir; nothing to do (KeepDays=$KeepDays)"; return }
Get-ChildItem -LiteralPath $LogDir -File | Where-Object LastWriteTime -lt $limit |
    ForEach-Object { "Would delete $($_.Name) (KeepDays=$KeepDays)" }
