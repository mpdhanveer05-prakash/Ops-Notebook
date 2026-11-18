# C07-LAB13 check: static portability checks (run anywhere) plus the Pester 5 suite when Pester 5 is installed.
$lab = if ($env:LAB_DIR) { $env:LAB_DIR } else { Join-Path ([IO.Path]::GetTempPath()) 'c07-lab13' }
$mod = Join-Path $lab 'BrewOpsPorts'
$fail = 0
function Report($ok, $msg) { if ($ok) { "PASS $msg" } else { "FAIL $msg"; $script:fail++ } }
if (-not (Test-Path $mod)) { 'FAIL module folder missing, run setup.ps1'; exit 1 }

$files = Get-ChildItem -Path $mod -Recurse -Filter *.ps1
$aliasBad = 'ls', 'cat', 'sleep', 'rm', 'cp', 'mv', 'ps', 'curl', 'wget', 'diff', 'kill'
$aliasHits = @(); $wmiHits = @(); $sepHits = @()
foreach ($f in $files) {
    $tokens = $null; $errs = $null
    $ast = [System.Management.Automation.Language.Parser]::ParseFile($f.FullName, [ref]$tokens, [ref]$errs)
    $ast.FindAll({ param($n) $n -is [System.Management.Automation.Language.CommandAst] }, $true) | ForEach-Object {
        $name = $_.GetCommandName()
        if ($name -in $aliasBad) { $aliasHits += "$($f.Name):$name" }
        if ($name -in 'Get-WmiObject', 'Get-EventLog', 'Get-CimInstance') { $wmiHits += "$($f.Name):$name" }
    }
    $ast.FindAll({ param($n) $n -is [System.Management.Automation.Language.StringConstantExpressionAst] -or $n -is [System.Management.Automation.Language.ExpandableStringExpressionAst] }, $true) | ForEach-Object {
        $v = $_.Value
        if ($v -ceq '\' -or $v -match '[\\](config|Private|Public|Data)\b') { $sepHits += "$($f.Name):$v" }
    }
}
Report ($aliasHits.Count -eq 0) "no Windows-only aliases$(if ($aliasHits) { ' (' + ($aliasHits -join ', ') + ')' })"
Report ($wmiHits.Count -eq 0) "no Windows-only cmdlets$(if ($wmiHits) { ' (' + ($wmiHits -join ', ') + ')' })"
Report ($sepHits.Count -eq 0) "no hard-coded backslash separators$(if ($sepHits) { ' (' + ($sepHits -join ', ') + ')' })"

# Case: every Join-Path 'name' literal used for the Data folder and file must match the real name exactly.
$def = Get-Content (Join-Path (Join-Path $mod 'Public') 'Get-BrewDefault.ps1') -Raw -ErrorAction SilentlyContinue
$real = @((Get-ChildItem (Join-Path $mod 'Data') -File).Name) + @((Get-ChildItem $mod -Directory).Name)
$lits = [regex]::Matches($def, "'([^']+)'") | ForEach-Object { $_.Groups[1].Value } | Where-Object { $_ -match '^(?i:data|defaults\.json)$' }
$caseOk = $lits.Count -ge 1 -and -not ($lits | Where-Object { $_ -cnotin $real })
Report $caseOk 'file and folder names in Get-BrewDefault match the real case'

$testFile = Join-Path (Join-Path $lab 'tests') 'BrewOpsPorts.Tests.ps1'
$its = if (Test-Path $testFile) { ([regex]::Matches((Get-Content $testFile -Raw), '(?m)^\s*It\s+''')).Count } else { 0 }
Report ($its -ge 7) "tests file has at least 7 It blocks (found $its)"

$p5 = Get-Module -ListAvailable Pester | Where-Object Version -ge ([version]'5.0') | Sort-Object Version -Descending | Select-Object -First 1
if ($p5 -and (Test-Path $testFile)) {
    Import-Module $p5.Path -Force
    $r = Invoke-Pester -Path $testFile -PassThru -Output None
    Report ($r.FailedCount -eq 0 -and $r.PassedCount -ge 7) "Pester $($p5.Version): $($r.PassedCount) passed, $($r.FailedCount) failed"
} else {
    Write-Host 'SKIP Pester 5 is not installed here; install it (Install-Module Pester -MinimumVersion 5.0 -Scope CurrentUser) to run the suite'
}
if ($fail) { Write-Host "$fail check(s) failed"; exit 1 }
Write-Host 'All checks passed'
