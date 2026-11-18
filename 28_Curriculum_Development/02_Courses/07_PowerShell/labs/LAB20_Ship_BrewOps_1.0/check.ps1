#Requires -Version 5.1
# C07-LAB20 check: prints PASS/FAIL lines, exits 1 on any failure. Changes nothing outside the lab folder's temp test copies.
[CmdletBinding()]
param(
    [string]$Root = (Join-Path ([IO.Path]::GetTempPath()) 'c07-lab20'),
    [switch]$RequireSigned
)
$script:fail = 0
function Test-Check { param([string]$Name, [scriptblock]$Test)
    $ok = $false; $why = ''
    try { $r = & $Test; if ($r -eq $true) { $ok = $true } else { $why = "$r" } } catch { $why = $_.Exception.Message }
    if ($ok) { "PASS $Name" } else { "FAIL $Name $why"; $script:fail++ }
}
$mod = Join-Path $Root 'src\BrewOps'
$manifest = Join-Path $mod 'BrewOps.psd1'
$want = 'Get-BrewConfig', 'Get-BrewHealth', 'New-BrewReport', 'New-BrewUser', 'Remove-BrewTempData'

Test-Check 'manifest is valid and the version is 1.0.0' {
    $m = Test-ModuleManifest -Path $manifest -ErrorAction Stop
    if ($m.Version.ToString() -eq '1.0.0') { $true } else { "version is $($m.Version)" }
}
Test-Check 'manifest exports the five public commands' {
    $m = Test-ModuleManifest -Path $manifest -ErrorAction Stop
    $missing = @($want | Where-Object { $_ -notin $m.ExportedFunctions.Keys })
    if ($missing.Count -eq 0) { $true } else { "missing: $($missing -join ', ')" }
}
Test-Check 'every public command has comment-based help with an example' {
    $bad = @($want | Where-Object { $f = Join-Path $mod "Public\$_.ps1"; (-not (Test-Path $f)) -or ((Get-Content -LiteralPath $f -Raw) -notmatch '(?s)\.SYNOPSIS.*\.EXAMPLE') })
    if ($bad.Count -eq 0) { $true } else { "no help: $($bad -join ', ')" }
}
Test-Check 'state-changing commands declare SupportsShouldProcess' {
    $bad = @('New-BrewReport', 'New-BrewUser', 'Remove-BrewTempData' | Where-Object { $f = Join-Path $mod "Public\$_.ps1"; (-not (Test-Path $f)) -or ((Get-Content -LiteralPath $f -Raw) -notmatch 'SupportsShouldProcess') })
    if ($bad.Count -eq 0) { $true } else { "no ShouldProcess: $($bad -join ', ')" }
}
Test-Check 'tests pass and coverage is at least 70 percent' {
    $out = & powershell.exe -NoProfile -File (Join-Path $Root 'tools\Run-Tests.ps1') -Repo $Root 2>&1 | Where-Object { $_ -is [string] -and $_ -notmatch '^What if' }
    $line = @($out | Where-Object { $_ -match '^pester=' })[0]
    if (-not $line) { return "no summary line: $($out -join ' | ')" }
    if ($line -notmatch 'failed=0\b') { return $line }
    if ($line -match 'coverage=([\d.]+)' -and [double]$Matches[1] -ge 70) { $true } else { $line }
}
Test-Check 'CHANGELOG has a 1.0.0 entry and README documents the commands' {
    $c = Get-Content -LiteralPath (Join-Path $Root 'CHANGELOG.md') -Raw
    $r = Get-Content -LiteralPath (Join-Path $Root 'README.md') -Raw
    ($c -match '## \[1\.0\.0\]') -and (@($want | Where-Object { $r -notmatch [regex]::Escape($_) }).Count -eq 0)
}
Test-Check 'entry script exists and is thin (imports the module, no function definitions)' {
    $f = Join-Path $Root 'bin\Invoke-BrewOpsNightly.ps1'
    (Test-Path $f) -and ((Get-Content -LiteralPath $f -Raw) -match 'Import-Module') -and ((Get-Content -LiteralPath $f -Raw) -notmatch '(?m)^\s*function ')
}
Test-Check 'CI workflow runs Pester and PSScriptAnalyzer on Windows and Ubuntu' {
    $f = Join-Path $Root '.github\workflows\ci.yml'
    $t = if (Test-Path $f) { Get-Content -LiteralPath $f -Raw } else { '' }
    ($t -match 'windows-latest') -and ($t -match 'ubuntu-latest') -and ($t -match 'Invoke-Pester') -and ($t -match 'Invoke-ScriptAnalyzer')
}
Test-Check 'no secret-looking assignments in the sources' {
    $hits = @(Get-ChildItem -LiteralPath (Join-Path $Root 'src') -Recurse -File | Select-String -Pattern '(?i)(password|secret|token|apikey)\s*=\s*[''"][^''"]+[''"]')
    if ($hits.Count -eq 0) { $true } else { "found in $($hits[0].Path)" }
}
Test-Check 'release artefact: zip with a matching SHA-256 file' {
    $zip = Join-Path $Root 'artifacts\BrewOps-1.0.0.zip'
    if (-not (Test-Path $zip)) { return 'artifacts\BrewOps-1.0.0.zip missing (run build.ps1)' }
    $sum = (Get-Content -LiteralPath "$zip.sha256" -Raw).Split(' ')[0].Trim()
    if ($sum -eq (Get-FileHash -LiteralPath $zip -Algorithm SHA256).Hash) { $true } else { 'checksum does not match' }
}
Test-Check 'published to the local repository folder, version 1.0.0' {
    Test-Path (Join-Path $Root 'repo\BrewOps\1.0.0\BrewOps.psd1')
}
Test-Check 'republishing the same version is refused (immutability)' {
    $b = Join-Path $Root 'build.ps1'
    if (-not (Test-Path $b)) { return 'build.ps1 missing' }
    $null = & powershell.exe -NoProfile -File $b -Version 1.0.0 -RepositoryPath (Join-Path $Root 'repo') 2>&1
    if ($LASTEXITCODE -ne 0) { $true } else { 'a second publish of 1.0.0 succeeded' }
}
Test-Check 'peer review written (review.md has at least 5 findings)' {
    $f = Join-Path $Root 'review.md'
    $n = if (Test-Path $f) { @(Get-Content -LiteralPath $f | Where-Object { $_ -match '^\s*-\s+\S' }).Count } else { 0 }
    if ($n -ge 5) { $true } else { "$n findings" }
}
if ($RequireSigned) {
    Test-Check 'release scripts are signed (intact signature)' {
        $bad = @(Get-ChildItem -LiteralPath (Join-Path $Root 'artifacts\BrewOps\1.0.0') -Recurse -Include *.ps1, *.psm1, *.psd1 | Where-Object { (Get-AuthenticodeSignature -LiteralPath $_.FullName).Status -notin 'Valid', 'UnknownError' })
        if ($bad.Count -eq 0) { $true } else { "unsigned: $($bad[0].Name)" }
    }
}
if ($script:fail -gt 0) { "$script:fail check(s) failed"; exit 1 } else { 'All checks passed'; exit 0 }
