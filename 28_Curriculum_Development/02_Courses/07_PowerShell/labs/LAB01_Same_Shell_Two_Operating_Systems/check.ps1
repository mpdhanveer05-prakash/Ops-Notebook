# C07-LAB01 check. Prints PASS/FAIL lines and exits 1 if anything fails.
# -Allow51Only skips the requirement for a PowerShell 7 report (use it if 7 is not installed yet).
param([switch]$Allow51Only)
$lab = if ($env:LAB_DIR) { $env:LAB_DIR } else { Join-Path ([IO.Path]::GetTempPath()) 'c07-lab01' }
$script:fail = 0
function Test-Check([string]$Name, [bool]$Ok, [string]$Detail = '') {
    if ($Ok) { Write-Host "PASS $Name" } else { Write-Host "FAIL $Name $Detail"; $script:fail++ }
}
$keys = 'PSEdition','PSVersion','Platform','OS','ProfilePath','ProfileMarker','DirectorySeparator','SetContentFirstByte'
$reports = @(Get-ChildItem -Path $lab -Filter 'report-*.json' -ErrorAction SilentlyContinue)
Test-Check 'at least one report found' ($reports.Count -ge 1) "in $lab"
foreach ($f in $reports) {
    $r = Get-Content -Raw -Path $f.FullName | ConvertFrom-Json
    $missing = $keys | Where-Object { -not $r.PSObject.Properties[$_] }
    Test-Check "$($f.Name) has all fields" (-not $missing) "missing: $($missing -join ',')"
    Test-Check "$($f.Name) profile marker loaded" ($r.ProfileMarker -eq 'brewbase-c07') "marker is '$($r.ProfileMarker)'"
    $major = [int]($r.PSVersion -split '\.')[0]
    if ($f.Name -eq 'report-5.1.json') {
        Test-Check 'report-5.1.json is Windows PowerShell 5.1' ($r.PSEdition -eq 'Desktop' -and $major -eq 5) "edition $($r.PSEdition) version $($r.PSVersion)"
    } else {
        Test-Check "$($f.Name) is PowerShell 7 or later (Core)" ($r.PSEdition -eq 'Core' -and $major -ge 7) "edition $($r.PSEdition) version $($r.PSVersion)"
        Test-Check "$($f.Name) default encoding is UTF-8" ($r.SetContentFirstByte -eq 'C3') "first byte $($r.SetContentFirstByte)"
    }
}
if (-not $Allow51Only) {
    Test-Check 'a PowerShell 7 report exists' ([bool]($reports | Where-Object { $_.Name -like 'report-7*' })) 'install PowerShell 7 and run the report in it'
}
$choicePath = Join-Path $lab 'choice.md'
$words = 0
if (Test-Path $choicePath) { $words = ([regex]::Matches((Get-Content -Raw $choicePath), '\w+')).Count }
Test-Check 'choice.md has at least 40 words' ($words -ge 40) "found $words"
if ($script:fail -gt 0) { Write-Host "$($script:fail) check(s) failed"; exit 1 }
Write-Host 'All checks passed'
