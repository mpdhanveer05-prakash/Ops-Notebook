# C07-LAB03 reference solution: writes a complete rotate.ps1, runs it with -WhatIf, then for real.
$ErrorActionPreference = 'Stop'
$lab = if ($env:LAB_DIR) { $env:LAB_DIR } else { Join-Path ([IO.Path]::GetTempPath()) 'c07-lab03' }
$script = @'
[CmdletBinding()]
param(
    [Parameter(Mandatory)][string]$LogPath,
    [Parameter(Mandatory)][string]$ArchivePath,
    [int]$OlderThanDays = 7,
    [switch]$WhatIf
)
$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.IO.Compression.FileSystem

$cutoff = (Get-Date).AddDays(-$OlderThanDays)
$old = @(Get-ChildItem -Path $LogPath -Filter *.json -File | Where-Object { $_.LastWriteTime -lt $cutoff })
if ($old.Count -eq 0) { Write-Host 'Nothing to rotate.'; return }

if (-not (Test-Path -LiteralPath $ArchivePath)) {
    New-Item -ItemType Directory -Path $ArchivePath -Force -WhatIf:$WhatIf | Out-Null
}

$filesArchived = 0; $archiveCount = 0; $bytesOriginal = 0; $bytesArchived = 0
$groups = $old | Group-Object -Property { $_.LastWriteTime.ToString('yyyy-MM-dd') } | Sort-Object -Property Name
foreach ($group in $groups) {
    $zip = Join-Path $ArchivePath ("brewbase-logs-{0}.zip" -f $group.Name)
    $paths = @($group.Group | ForEach-Object { $_.FullName })
    if ($WhatIf) {
        # Compress-Archive checks that the destination folder exists, even with -WhatIf, so describe the step instead
        if (Test-Path -LiteralPath $ArchivePath) { Compress-Archive -LiteralPath $paths -DestinationPath $zip -WhatIf }
        else { Write-Host ('What if: would create {0} with {1} files' -f $zip, $paths.Count) }
        Remove-Item -LiteralPath $paths -WhatIf
        continue
    }
    if (Test-Path -LiteralPath $zip) { Compress-Archive -LiteralPath $paths -DestinationPath $zip -Update }
    else { Compress-Archive -LiteralPath $paths -DestinationPath $zip -CompressionLevel Optimal }

    # verify: every original must be in the archive with the same size
    $reader = [IO.Compression.ZipFile]::OpenRead($zip)
    try {
        $inside = @{}
        foreach ($entry in $reader.Entries) { $inside[$entry.Name] = $entry.Length }
    }
    finally { $reader.Dispose() }
    $good = $true
    foreach ($file in $group.Group) {
        if (-not $inside.ContainsKey($file.Name) -or $inside[$file.Name] -ne $file.Length) { $good = $false }
    }
    if (-not $good) { Write-Error "Archive $zip failed verification; originals were kept." }

    $filesArchived += $group.Count
    $archiveCount++
    $bytesOriginal += ($group.Group | Measure-Object -Property Length -Sum).Sum
    $bytesArchived += (Get-Item -LiteralPath $zip).Length
    Remove-Item -LiteralPath $paths
}

if (-not $WhatIf) {
    [pscustomobject]@{
        FilesArchived = $filesArchived
        ArchiveCount  = $archiveCount
        BytesOriginal = $bytesOriginal
        BytesArchived = $bytesArchived
        BytesSaved    = $bytesOriginal - $bytesArchived
        Cutoff        = $cutoff.ToString('s')
    } | ConvertTo-Json | Set-Content -Path (Join-Path $ArchivePath 'report.json') -Encoding UTF8
    Write-Host ("Archived {0} files into {1} archives; saved {2} bytes." -f $filesArchived, $archiveCount, ($bytesOriginal - $bytesArchived))
}
'@
Set-Content -Path (Join-Path $lab 'rotate.ps1') -Value $script -Encoding UTF8
$logs = Join-Path $lab 'logs'
$arch = Join-Path $lab 'archive'
Write-Host '--- dry run (-WhatIf)'
& (Join-Path $lab 'rotate.ps1') -LogPath $logs -ArchivePath $arch -WhatIf
Write-Host '--- real run'
& (Join-Path $lab 'rotate.ps1') -LogPath $logs -ArchivePath $arch
