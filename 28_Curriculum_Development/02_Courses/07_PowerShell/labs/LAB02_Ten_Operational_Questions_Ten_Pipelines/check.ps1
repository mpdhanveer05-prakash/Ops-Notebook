# C07-LAB02 check. Prints PASS/FAIL lines; exits 1 on any failure.
# Expected values are recomputed with plain loops (no pipelines) so they do not share your mistakes.
$lab = if ($env:LAB_DIR) { $env:LAB_DIR } else { Join-Path ([IO.Path]::GetTempPath()) 'c07-lab02' }
$data = Join-Path $lab 'data'
$script:fail = 0
function Test-Check([string]$Name, [bool]$Ok, [string]$Detail = '') {
    if ($Ok) { Write-Host "PASS $Name" } else { Write-Host "FAIL $Name $Detail"; $script:fail++ }
}
function Join-Text($x) { if ($null -eq $x) { '<null>' } else { (@($x) | ForEach-Object { "$_" }) -join ', ' } }
function Show-Hash($h) {
    if ($h -isnot [hashtable]) { return (Join-Text $h) }
    $parts = foreach ($k in ($h.Keys | Sort-Object)) { '{0}={1}' -f $k, $h[$k] }
    $parts -join ' '
}
function Same-Hash($got, $want) {
    if ($got -isnot [hashtable] -or $got.Count -ne $want.Count) { return $false }
    foreach ($k in $want.Keys) {
        if (-not $got.ContainsKey($k)) { return $false }
        if ([math]::Abs([double]$got[$k] - [double]$want[$k]) -gt 0.001) { return $false }
    }
    return $true
}
function Try-Get([string]$fn) {
    try { & $fn -Data $data } catch { Write-Host "  ($fn threw: $($_.Exception.Message))"; $null }
}
. (Join-Path $lab 'answers.ps1')

# ---- expected values for the fixture ----
$logs = [IO.Directory]::GetFiles((Join-Path $data 'logs'), '*.log', [IO.SearchOption]::AllDirectories)
$sizes = @{}; $perSvc = @{}; $total = 0
foreach ($f in $logs) {
    $fi = New-Object IO.FileInfo $f
    $sizes[$fi.Name] = $fi.Length
    $total += $fi.Length
    $svc = $fi.Directory.Name
    if ($perSvc.ContainsKey($svc)) { $perSvc[$svc]++ } else { $perSvc[$svc] = 1 }
}
$ranked = @($sizes.Keys | Sort-Object { $sizes[$_] } -Descending)
$top3 = @($ranked[0], $ranked[1], $ranked[2])
$rows = Import-Csv (Join-Path $data 'inventory.csv')
$low = New-Object Collections.ArrayList
$val = @{}; $sum = @{}; $n = @{}
foreach ($r in $rows) {
    if ([int]$r.Qty -lt 10) { [void]$low.Add($r.Name) }
    $c = $r.Category
    if (-not $val.ContainsKey($c)) { $val[$c] = 0.0; $sum[$c] = 0.0; $n[$c] = 0 }
    $val[$c] += [int]$r.Qty * [double]$r.UnitPrice
    $sum[$c] += [double]$r.UnitPrice
    $n[$c]++
}
$low.Sort([StringComparer]::OrdinalIgnoreCase)
$bestCat = @($val.Keys | Sort-Object { $val[$_] } -Descending)[0]
$avg = @{}
foreach ($c in $n.Keys) { $avg[$c] = [math]::Round($sum[$c] / $n[$c], 2) }
$svcDirs = @([IO.Directory]::GetDirectories((Join-Path $data 'logs')) | ForEach-Object { [IO.Path]::GetFileName($_) } | Sort-Object)

# ---- fixture questions ----
$q1 = @(Try-Get 'Get-Q1')
$names1 = @($q1 | ForEach-Object { $_.Name })
Test-Check 'Q1 three largest .log files' ((Join-Text $names1) -eq (Join-Text $top3)) "got [$(Join-Text $names1)] want [$(Join-Text $top3)]"
$q2 = Try-Get 'Get-Q2'
Test-Check 'Q2 log files per service' (Same-Hash $q2 $perSvc) "got [$(Show-Hash $q2)] want [$(Show-Hash $perSvc)]"
$q3 = Try-Get 'Get-Q3'
$want3 = [math]::Round($total / 1024, 1)
Test-Check 'Q3 total size in KB' (($null -ne $q3) -and ([math]::Abs([double]$q3 - $want3) -lt 0.06)) "got $(Join-Text $q3) want $want3"
$q4 = Try-Get 'Get-Q4'
Test-Check 'Q4 low stock names sorted' ((Join-Text $q4) -eq (Join-Text $low)) "got [$(Join-Text $q4)] want [$(Join-Text $low)]"
$q5 = Try-Get 'Get-Q5'
Test-Check 'Q5 category with highest stock value' ("$q5" -eq $bestCat) "got $(Join-Text $q5) want $bestCat"
$q6 = Try-Get 'Get-Q6'
Test-Check 'Q6 average price per category' (Same-Hash $q6 $avg) "got [$(Show-Hash $q6)] want [$(Show-Hash $avg)]"
$q7 = Try-Get 'Get-Q7'
Test-Check 'Q7 service folder names sorted' ((Join-Text $q7) -eq (Join-Text $svcDirs)) "got [$(Join-Text $q7)] want [$(Join-Text $svcDirs)]"

# ---- live questions (a little drift is allowed between the two measurements) ----
$ps = [Diagnostics.Process]::GetProcesses()
$ws = @{}
foreach ($p in $ps) {
    try { if (-not $ws.ContainsKey($p.ProcessName) -or $p.WorkingSet64 -gt $ws[$p.ProcessName]) { $ws[$p.ProcessName] = $p.WorkingSet64 } } catch { }
}
$rankedProc = @($ws.Keys | Sort-Object { $ws[$_] } -Descending)
$top3proc = @($rankedProc[0], $rankedProc[1], $rankedProc[2])
$q8 = Try-Get 'Get-Q8'
Test-Check 'Q8 process using most memory (top 3 accepted)' ($top3proc -contains "$q8") "got $(Join-Text $q8) want one of [$(Join-Text $top3proc)]"
$distinct = @{}
foreach ($p in $ps) { $distinct[$p.ProcessName] = 1 }
$q9 = Try-Get 'Get-Q9'
$tol = [math]::Max(3, 0.1 * $distinct.Count)
Test-Check 'Q9 distinct process names (within 10 percent)' (($null -ne $q9) -and ([math]::Abs([int]$q9 - $distinct.Count) -le $tol)) "got $(Join-Text $q9) want about $($distinct.Count)"
$envVars = [Environment]::GetEnvironmentVariables()
$rankedEnv = @($envVars.Keys | Sort-Object { "$($envVars[$_])".Length } -Descending)
$longest = @($rankedEnv[0], $rankedEnv[1], $rankedEnv[2])
$q10 = Try-Get 'Get-Q10'
Test-Check 'Q10 three longest environment values' ((Join-Text $q10) -eq (Join-Text $longest)) "got [$(Join-Text $q10)] want [$(Join-Text $longest)]"

# ---- style rules ----
$src = Get-Content -Raw (Join-Path $lab 'answers.ps1')
$bars = ([regex]::Matches($src, '\|')).Count
Test-Check 'answers.ps1 uses the pipeline' ($bars -ge 10) "found $bars pipeline bars, expected at least 10"
$bad = Select-String -InputObject $src -Pattern '(?m)^[^#\r\n]*\b(Format-Table|Format-List|Write-Host|Out-String)\b' -AllMatches
Test-Check 'answers.ps1 has no Format-* or Write-Host' (-not $bad) 'formatting belongs at the end of a display pipeline, not in answers that return data'

if ($script:fail -gt 0) { Write-Host "$($script:fail) check(s) failed"; exit 1 }
Write-Host 'All checks passed'
