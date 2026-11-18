# C07-L07 Advanced functions: reference solution and marking notes

The lab solution (`labs/LAB07_Write_Test_BrewbaseHealth/files/BrewbaseTools.ps1`, installed by `solution.ps1`) is checked by `check.ps1`. The practical assignment solution is below. It was run in Windows PowerShell 5.1 against four sample files (a 100-day-old dev file, 70- and 20-day-old prod files, and `notes.txt`).

## Reference solution: `OrderFiles.ps1`

```powershell
function Get-BrewbaseOrderFile {
    <#
    .SYNOPSIS
    Lists order export files, optionally only those older than a number of days.
    .PARAMETER Path
    Folder holding files named orders-*.json. Must exist.
    .PARAMETER OlderThanDays
    Only files at least this many days old, 0 to 3650. Default 0 (all files).
    .PARAMETER Environment
    dev, test or prod. Narrows the search to files whose name contains the environment, when given.
    .EXAMPLE
    Get-BrewbaseOrderFile -Path C:\exports -OlderThanDays 30
    .EXAMPLE
    Get-BrewbaseOrderFile -Path C:\exports -Environment prod | Format-Table
    #>
    [CmdletBinding()]
    [OutputType('Brewbase.OrderFile')]
    param(
        [Parameter(Mandatory, Position = 0)]
        [ValidateScript({ if (Test-Path -LiteralPath $_ -PathType Container) { $true } else { throw "Folder '$_' does not exist." } })]
        [string]$Path,

        [ValidateRange(0, 3650)]
        [int]$OlderThanDays = 0,

        [ValidateSet('dev', 'test', 'prod')]
        [string]$Environment
    )
    process {
        $filter = if ($Environment) { "orders-$Environment-*.json" } else { 'orders-*.json' }
        Write-Verbose "Searching $Path for $filter, at least $OlderThanDays days old"
        foreach ($f in Get-ChildItem -LiteralPath $Path -Filter $filter -File) {
            $age = [int][math]::Floor(((Get-Date) - $f.LastWriteTime).TotalDays)
            if ($age -ge $OlderThanDays) {
                [pscustomobject]@{
                    PSTypeName = 'Brewbase.OrderFile'
                    Name       = $f.Name
                    FullPath   = $f.FullName
                    AgeDays    = $age
                    SizeKB     = [math]::Round($f.Length / 1KB, 1)
                }
            }
        }
    }
}

function Remove-BrewbaseOrderFile {
    <#
    .SYNOPSIS
    Deletes order export files piped from Get-BrewbaseOrderFile.
    .PARAMETER FullPath
    Full path of the file to delete. Alias Path. Accepts pipeline input by property name.
    .EXAMPLE
    Get-BrewbaseOrderFile -Path C:\exports -OlderThanDays 30 | Remove-BrewbaseOrderFile -WhatIf
    .EXAMPLE
    Get-BrewbaseOrderFile -Path C:\exports -OlderThanDays 90 | Remove-BrewbaseOrderFile -Confirm:$false
    #>
    [CmdletBinding(SupportsShouldProcess, ConfirmImpact = 'High')]
    param(
        [Parameter(Mandatory, ValueFromPipelineByPropertyName)]
        [Alias('Path')]
        [string]$FullPath
    )
    process {
        if ($PSCmdlet.ShouldProcess($FullPath, 'Delete order export')) {
            Write-Verbose "Deleting $FullPath"
            Remove-Item -LiteralPath $FullPath -ErrorAction Stop
            Split-Path $FullPath -Leaf
        }
    }
}
```

## Observed results (Windows PowerShell 5.1)

| Call | Result |
|---|---|
| `Get-BrewbaseOrderFile -Path $d` | 3 objects (`notes.txt` excluded by the filter), ages 100, 70 and 20 |
| `... -OlderThanDays 30` | 2 objects |
| `... -Environment prod` | 2 objects |
| `... -OlderThanDays 30 \| Remove-BrewbaseOrderFile -WhatIf` | two "What if: Performing the operation "Delete order export" on target ..." lines; 4 files remain |
| `... -OlderThanDays 9999` | binding error: "The 9999 argument is greater than the maximum allowed range of 3650." |
| `-Path` to a missing folder | binding error: "Folder '...\nope' does not exist." (the custom message) |
| `... \| Remove-BrewbaseOrderFile -Confirm:$false` | emits the two file names; `notes.txt` and the 20-day-old file remain |

## Marking notes

| Criterion | Evidence |
|---|---|
| Validation | All three attributes present; the missing-folder error has a helpful message |
| Pipeline | `Remove-` binds `FullPath` by property name (alias `Path`) and uses a `process` block, so every file is handled, not only the last |
| ShouldProcess | `SupportsShouldProcess`, `ConfirmImpact = 'High'`, deletion inside the `if`; `-WhatIf` leaves the file count unchanged |
| Output | Typed objects `Brewbase.OrderFile` with all four properties; `Remove-` emits only after a real deletion |
| Help and verbose | Examples on both functions; `-Verbose` narrates |

Common weaker answers: no `process` block (only the last file is removed), `Remove-Item` called outside the `ShouldProcess` check, `-WhatIf` implemented by hand with a switch, or text output such as `Write-Host "deleted"`.
