function Remove-BrewTempData {
    <#
    .SYNOPSIS
        Deletes files older than a number of days from one folder. Supports -WhatIf and -Confirm.
    .DESCRIPTION
        Only files directly in the folder are considered (no recursion). Refuses a drive root. Emits one object per
        candidate with Status Removed or WouldRemove.
    .PARAMETER Path
        The folder to clean.
    .PARAMETER OlderThanDays
        Minimum age in days. Default: KeepDays from the configuration.
    .EXAMPLE
        Remove-BrewTempData -Path C:\Temp\brewops -OlderThanDays 30 -WhatIf
    #>
    [CmdletBinding(SupportsShouldProcess, ConfirmImpact = 'Medium')]
    param(
        [Parameter(Mandatory)][string]$Path,
        [ValidateRange(1, 3650)][int]$OlderThanDays
    )
    if (-not $PSBoundParameters.ContainsKey('OlderThanDays')) { $OlderThanDays = [int](Get-BrewConfig).KeepDays }
    $full = [IO.Path]::GetFullPath($Path)
    if ($full -eq [IO.Path]::GetPathRoot($full)) { throw "Refusing to clean a drive root: $full" }
    if (-not (Test-Path -LiteralPath $full -PathType Container)) { throw "Folder not found: $full" }
    $limit = (Get-Date).AddDays(-$OlderThanDays)
    foreach ($file in Get-ChildItem -LiteralPath $full -File | Where-Object { $_.LastWriteTime -lt $limit }) {
        $status = 'WouldRemove'
        if ($PSCmdlet.ShouldProcess($file.FullName, 'Delete file')) {
            Remove-Item -LiteralPath $file.FullName
            $status = 'Removed'
            Write-BrewLog -Message 'File removed' -Data @{ file = $file.Name }
        }
        [pscustomobject]@{ Name = $file.Name; Status = $status }
    }
}
