# C07-L06 Functions and scripts: reference solution and marking notes

Two parts: the lab solution (`labs/LAB06_From_One_Liner_To_A_Reusable_Script/files/Get-EndpointStatus.ps1`, installed by `solution.ps1`) and the practical assignment below. The assignment script was run in Windows PowerShell 5.1 against a folder with four files of 3 MB, 2 MB, 1 MB and 0.5 MB.

## Reference solution: `Get-DiskReport.ps1`

```powershell
<#
.SYNOPSIS
Lists the largest files under a folder.

.DESCRIPTION
Returns the Top largest files under Path as objects with Name, FullPath, SizeMB and LastWrite,
largest first. Writes a warning and returns nothing when the folder holds no files.

.PARAMETER Path
The folder to search. Required.

.PARAMETER Top
How many files to return. Default 5.

.PARAMETER IncludeHidden
Also consider hidden and system files.

.EXAMPLE
.\Get-DiskReport.ps1 -Path C:\Logs

Returns the five largest files under C:\Logs.

.EXAMPLE
.\Get-DiskReport.ps1 -Path C:\Logs -Top 10 -IncludeHidden | Format-Table

Shows the ten largest files, including hidden ones, as a table.
#>
[CmdletBinding()]
param(
    [Parameter(Mandatory)]
    [string]$Path,
    [int]$Top = 5,
    [switch]$IncludeHidden
)

$gci = @{ Path = $Path; File = $true; Recurse = $true; ErrorAction = 'SilentlyContinue' }
if ($IncludeHidden) { $gci.Force = $true }
Write-Verbose "Scanning $Path (hidden files included: $IncludeHidden)"

$files = @(Get-ChildItem @gci)
if ($files.Count -eq 0) {
    Write-Warning "No files found under $Path"
    return
}
Write-Verbose "Found $($files.Count) files"

$files | Sort-Object Length -Descending | Select-Object -First $Top | ForEach-Object {
    [pscustomobject]@{
        Name      = $_.Name
        FullPath  = $_.FullName
        SizeMB    = [math]::Round($_.Length / 1MB, 2)
        LastWrite = $_.LastWriteTime
    }
}
```

Observed results (5.1): `-Top 3` returned `a.log 3`, `c.log 2`, `b.log 1` in that order; the default call returned 4 objects; an empty folder produced a `WarningRecord` and no objects; `-Verbose` produced two `VerboseRecord` messages; `Get-Help -Full` found 2 examples.

## Marking notes

| Criterion | Evidence |
|---|---|
| Objects, not text | No `Format-*`, `Out-String` or `Write-Host` in the script; `Get-Member` shows the four properties |
| Help | `Get-Help .\Get-DiskReport.ps1 -Examples` shows two examples; every parameter has a description |
| Verbose | `-Verbose` prints at least one narration line; nothing extra without it |
| Top respected | `-Top 3` returns at most three objects; default is 5 |
| Empty folder | A warning (stream 3) and no output objects |
| No leaks | `Measure-Object` count never exceeds `Top` |

Common weaker answers: using `Write-Host` for the warning (it cannot be redirected or tested as a warning), formatting inside the script, forgetting `@( )` so that `.Count` is missing for a single file, or using `Select-Object -First $Top` before sorting.
