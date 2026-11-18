# C07-L20 Practical assignment reference solution

## Remove-BrewTempData.ps1

```powershell
# Public\Remove-BrewTempData.ps1
function Remove-BrewTempData {
    [CmdletBinding(SupportsShouldProcess, ConfirmImpact='High')]
    param(
        [string] $TempPath,
        [int]    $RetainDays
    )

    # Precedence: parameter > config > built-in default
    if (-not $PSBoundParameters.ContainsKey('TempPath')) {
        $TempPath = (Get-BrewConfig).TempDataPath
    }
    if (-not $PSBoundParameters.ContainsKey('RetainDays')) {
        $RetainDays = (Get-BrewConfig).TempRetainDays
    }

    # Refuse drive roots
    $root = [System.IO.Path]::GetPathRoot($TempPath)
    if ($root.TrimEnd('\','/') -eq $TempPath.TrimEnd('\','/')) {
        throw "Remove-BrewTempData: refusing to delete from a drive root '$TempPath'"
    }
    if (-not (Test-Path -LiteralPath $TempPath -PathType Container)) {
        throw "Remove-BrewTempData: path '$TempPath' does not exist or is not a folder"
    }

    $cutoff   = [DateTime]::UtcNow.AddDays(-$RetainDays)
    $old      = Get-ChildItem -LiteralPath $TempPath -File -Recurse |
                    Where-Object { $_.LastWriteTimeUtc -lt $cutoff }
    $deleted  = 0

    foreach ($f in $old) {
        if ($PSCmdlet.ShouldProcess($f.FullName, "Delete file older than $RetainDays days")) {
            Remove-Item -LiteralPath $f.FullName -Force
            Write-BrewLog -Level Info -Message 'Temp file deleted' -Data @{ path = $f.FullName }
            $deleted++
        }
    }

    Write-BrewLog -Level Info -Message 'Remove-BrewTempData complete' -Data @{ deletedCount = $deleted; tempPath = $TempPath }
    [pscustomobject]@{ TempPath = $TempPath; RetainDays = $RetainDays; Deleted = $deleted }
}
```

## Tests (BrewOps.Tests.ps1 additions)

```powershell
Describe 'Remove-BrewTempData' {
    BeforeAll {
        $testDir = New-Item -ItemType Directory -Path (Join-Path $TestDrive 'tmp')
        Mock Get-BrewConfig { [pscustomobject]@{ TempDataPath = $testDir.FullName; TempRetainDays = 7 } }
        Mock Write-BrewLog { }
    }

    It 'refuses a drive root' {
        { Remove-BrewTempData -TempPath 'C:\' -Confirm:$false } | Should -Throw
    }

    It 'leaves files in place under -WhatIf' {
        $f = New-Item -Path $testDir -Name 'old.tmp' -ItemType File
        [System.IO.File]::SetLastWriteTime($f.FullName, [DateTime]::UtcNow.AddDays(-15))
        Remove-BrewTempData -WhatIf
        $f | Should -Exist
    }

    It 'deletes old files and logs them' {
        $f = New-Item -Path $testDir -Name 'stale.tmp' -ItemType File
        [System.IO.File]::SetLastWriteTime($f.FullName, [DateTime]::UtcNow.AddDays(-15))
        $result = Remove-BrewTempData -Confirm:$false
        $result.Deleted | Should -Be 1
        $f | Should -Not -Exist
        Should -Invoke Write-BrewLog -Times 2 -Exactly  # one per file + summary
    }

    It 'second run deletes nothing' {
        $result = Remove-BrewTempData -Confirm:$false
        $result.Deleted | Should -Be 0
    }
}
```
