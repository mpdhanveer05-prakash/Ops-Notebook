# C07-LAB03 check. Prints PASS/FAIL lines; exits 1 on any failure.
# It inspects the result of your real run, then tests your rotate.ps1 twice more on throw-away copies:
# once with -WhatIf (nothing may change) and once a second time on the finished folder (must be harmless).
$lab = if ($env:LAB_DIR) { $env:LAB_DIR } else { Join-Path ([IO.Path]::GetTempPath()) 'c07-lab03' }
$logs = Join-Path $lab 'logs'
$arch = Join-Path $lab 'archive'
$rotate = Join-Path $lab 'rotate.ps1'
$script:fail = 0
function Test-Check([string]$Name, [bool]$Ok, [string]$Detail = '') {
    if ($Ok) { Write-Host "PASS $Name" } else { Write-Host "FAIL $Name $Detail"; $script:fail++ }
}
Add-Type -AssemblyName System.IO.Compression.FileSystem
. (Join-Path $PSScriptRoot 'files\New-LogFixture.ps1')

$cutoff = (Get-Date).AddDays(-7)
$jsonLeft = @(Get-ChildItem -Path $logs -Filter *.json -File -ErrorAction SilentlyContinue)
$tooOld = @($jsonLeft | Where-Object { $_.LastWriteTime -lt $cutoff })
Test-Check 'no .json log older than 7 days remains' ($tooOld.Count -eq 0) "$($tooOld.Count) old files left"
Test-Check '14 recent .json logs untouched' ($jsonLeft.Count -eq 14) "found $($jsonLeft.Count)"
Test-Check 'README.txt untouched (not a .json log)' (Test-Path (Join-Path $logs 'README.txt'))

$zips = @(Get-ChildItem -Path $arch -Filter 'brewbase-logs-*.zip' -File -ErrorAction SilentlyContinue)
Test-Check '5 dated archives exist' ($zips.Count -eq 5) "found $($zips.Count)"
$entryCount = 0; $origBytes = 0; $zipBytes = 0; $namesOk = $true; $contentOk = $true
foreach ($z in $zips) {
    $date = $z.BaseName.Substring('brewbase-logs-'.Length)
    $zipBytes += $z.Length
    $r = [IO.Compression.ZipFile]::OpenRead($z.FullName)
    try {
        foreach ($e in $r.Entries) {
            $entryCount++; $origBytes += $e.Length
            if ($e.Name -notlike "*-$date.json") { $namesOk = $false }
            $sr = New-Object IO.StreamReader($e.Open())
            try { if (-not $sr.ReadLine().StartsWith('{"ts"')) { $contentOk = $false } } finally { $sr.Dispose() }
        }
    }
    finally { $r.Dispose() }
}
Test-Check '10 files inside the archives' ($entryCount -eq 10) "found $entryCount"
Test-Check 'each archive holds only files of its own date' ($namesOk -and $entryCount -gt 0)
Test-Check 'archived content is readable JSON lines' ($contentOk -and $entryCount -gt 0)

$rep = Join-Path $arch 'report.json'
$report = $null
if (Test-Path $rep) { $report = Get-Content -Raw $rep | ConvertFrom-Json }
Test-Check 'report.json exists' ($null -ne $report)
if ($report) {
    Test-Check 'report FilesArchived is 10' ($report.FilesArchived -eq 10) "is $($report.FilesArchived)"
    Test-Check 'report ArchiveCount is 5' ($report.ArchiveCount -eq 5) "is $($report.ArchiveCount)"
    Test-Check 'report BytesOriginal matches the archives' ($report.BytesOriginal -eq $origBytes) "report $($report.BytesOriginal), archives $origBytes"
    Test-Check 'report BytesArchived matches the zip sizes' ($report.BytesArchived -eq $zipBytes) "report $($report.BytesArchived), zips $zipBytes"
    Test-Check 'report BytesSaved is positive and consistent' (($report.BytesSaved -gt 0) -and ($report.BytesSaved -eq ($report.BytesOriginal - $report.BytesArchived))) "is $($report.BytesSaved)"
}

# second run on the finished folder must be harmless
$before = @(Get-ChildItem -Path $arch -File -ErrorAction SilentlyContinue).Count
$secondOk = $true
try { & $rotate -LogPath $logs -ArchivePath $arch 6>&1 | Out-Null } catch { $secondOk = $false }
$after = @(Get-ChildItem -Path $arch -File -ErrorAction SilentlyContinue).Count
Test-Check 'a second run changes nothing and does not fail' ($secondOk -and $before -eq $after -and @(Get-ChildItem $logs -Filter *.json).Count -eq 14)

# -WhatIf must change nothing on a fresh copy of the fixture
$probe = Join-Path $lab 'whatif-probe'
New-LogFixture -Path (Join-Path $probe 'logs')
$whatIfOk = $true
try { & $rotate -LogPath (Join-Path $probe 'logs') -ArchivePath (Join-Path $probe 'archive') -WhatIf 6>&1 | Out-Null } catch { $whatIfOk = $false }
$left = @(Get-ChildItem (Join-Path $probe 'logs') -Filter *.json).Count
$made = @(Get-ChildItem (Join-Path $probe 'archive') -Filter *.zip -ErrorAction SilentlyContinue).Count
Test-Check '-WhatIf keeps all 24 logs and creates no archive' ($whatIfOk -and $left -eq 24 -and $made -eq 0) "left $left, zips $made, ok $whatIfOk"
Remove-Item -LiteralPath $probe -Recurse -Force

if ($script:fail -gt 0) { Write-Host "$($script:fail) check(s) failed"; exit 1 }
Write-Host 'All checks passed'
