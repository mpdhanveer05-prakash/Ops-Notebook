# C07-LAB05 check. Prints PASS/FAIL (and SKIP) lines; exits 1 on any FAIL.
# SKIP lines are not failures: the Parallel results are only checked if you produced them (PowerShell 7).
$lab = if ($env:LAB_DIR) { $env:LAB_DIR } else { Join-Path ([IO.Path]::GetTempPath()) 'c07-lab05' }
$script:fail = 0
function Test-Check([string]$Name, [bool]$Ok, [string]$Detail = '') {
    if ($Ok) { Write-Host "PASS $Name" } else { Write-Host "FAIL $Name $Detail"; $script:fail++ }
}
function Expected-Class([string]$name) {
    switch -Wildcard ($name) {
        'ok-*'   { 'healthy' }
        'slow-*' { 'slow' }
        default  { 'failed' }      # fail-* answer 503, down-* do not answer
    }
}
function Check-Mode([string]$mode) {
    $csv = Join-Path $lab "results-$mode.csv"
    $json = Join-Path $lab "summary-$mode.json"
    if (-not (Test-Path $csv)) { return $false }
    $rows = @(Import-Csv $csv)
    Test-Check "$mode - 20 result rows in the original order" (($rows.Count -eq 20) -and ($rows[0].Name -eq 'ok-01') -and ($rows[19].Name -eq 'down-02')) "found $($rows.Count) rows"
    $wrong = @($rows | Where-Object { $_.Class -ne (Expected-Class $_.Name) } | ForEach-Object { "$($_.Name)=$($_.Class)" })
    Test-Check "$mode - every endpoint classified correctly" ($wrong.Count -eq 0) "wrong: $($wrong -join ', ')"
    $codes = @($rows | Where-Object { ($_.Name -like 'down-*' -and $_.StatusCode -ne '0') -or ($_.Name -like 'fail-*' -and $_.StatusCode -ne '503') -or ($_.Name -like 'ok-*' -and $_.StatusCode -ne '200') })
    Test-Check "$mode - status codes are 200, 503 and 0 as expected" ($codes.Count -eq 0) "unexpected codes: $(($codes | ForEach-Object { $_.Name + '=' + $_.StatusCode }) -join ', ')"
    $slowFast = @($rows | Where-Object { $_.Name -like 'slow-*' -and [int]$_.ElapsedMs -lt 1000 })
    Test-Check "$mode - slow endpoints really took 1000 ms or more" ($slowFast.Count -eq 0)
    if (-not (Test-Path $json)) { Test-Check "$mode - summary json exists" $false; return $true }
    $s = Get-Content -Raw $json | ConvertFrom-Json
    Test-Check "$mode - summary counts are 11 healthy, 5 slow, 4 failed" (($s.Healthy -eq 11) -and ($s.Slow -eq 5) -and ($s.Failed -eq 4) -and ($s.Total -eq 20)) "got $($s.Healthy)/$($s.Slow)/$($s.Failed) of $($s.Total)"
    return $true
}

$haveSeq = Check-Mode 'Sequential'
if (-not $haveSeq) { Test-Check 'Sequential results exist (run check-endpoints.ps1 -Mode Sequential)' $false }
$seqJson = Join-Path $lab 'summary-Sequential.json'
if ($haveSeq -and (Test-Path $seqJson)) {
    $seq = Get-Content -Raw $seqJson | ConvertFrom-Json
    Test-Check 'Sequential total time is at least 7.5 seconds (5 slow endpoints x 1.5 s, one after another)' ($seq.TotalSeconds -ge 7.5) "was $($seq.TotalSeconds)"
}
if (Test-Path (Join-Path $lab 'results-Parallel.csv')) {
    [void](Check-Mode 'Parallel')
    if ($haveSeq -and (Test-Path (Join-Path $lab 'summary-Parallel.json'))) {
        $par = Get-Content -Raw (Join-Path $lab 'summary-Parallel.json') | ConvertFrom-Json
        Test-Check 'Parallel is at least twice as fast as Sequential' ($par.TotalSeconds * 2 -le $seq.TotalSeconds) "parallel $($par.TotalSeconds) s, sequential $($seq.TotalSeconds) s"
    }
}
else {
    Write-Host 'SKIP Parallel results not found (ForEach-Object -Parallel needs PowerShell 7); not counted as a failure'
}
$src = Get-Content -Raw (Join-Path $lab 'check-endpoints.ps1')
Test-Check 'script uses a switch statement' ($src -match '(?im)^\s*[^#\r\n]*\bswitch\b')
if ($script:fail -gt 0) { Write-Host "$($script:fail) check(s) failed"; exit 1 }
Write-Host 'All checks passed'
