#Requires -Version 5.1
# Runs the BrewOps Pester tests with code coverage and prints one summary line. On Pester 3.x it runs a converted temporary copy
# of the tests (Pester 5 "Should -Be" becomes "Should Be"), because Pester 3 does not know the dash syntax.
param([string]$Repo)
$pv = (Get-Module -ListAvailable Pester | Sort-Object Version -Descending | Select-Object -First 1).Version
$tests = Join-Path $Repo 'tests'
$run = $tests
if ($pv.Major -lt 4) {
    $run = Join-Path ([IO.Path]::GetTempPath()) ('pester3-' + [guid]::NewGuid().ToString('N').Substring(0, 6))
    New-Item -ItemType Directory -Path $run | Out-Null
    foreach ($t in Get-ChildItem $tests -Filter *.Tests.ps1) {
        $text = [regex]::Replace((Get-Content -LiteralPath $t.FullName -Raw), 'Should((?:\s+-[A-Za-z]+)+)', [Text.RegularExpressions.MatchEvaluator]{ param($m) 'Should' + ($m.Groups[1].Value -replace '\s-(?=[A-Za-z])', ' ') })
        # keep $PSScriptRoot pointing at the real tests folder
        $text = $text.Replace('Split-Path -Parent $PSScriptRoot', "Split-Path -Parent '$tests'")
        Set-Content -LiteralPath (Join-Path $run $t.Name) -Value $text
    }
}
$cov = Get-ChildItem (Join-Path $Repo 'src/BrewOps') -Recurse -Filter *.ps1 | ForEach-Object FullName
$r = Invoke-Pester -Path $run -CodeCoverage $cov -PassThru -Quiet
if ($run -ne $tests) { Remove-Item $run -Recurse -Force }
$an = if ($null -ne $r.CodeCoverage.CommandsAnalyzedCount) { $r.CodeCoverage.CommandsAnalyzedCount } else { $r.CodeCoverage.NumberOfCommandsAnalyzed }
$ex = if ($null -ne $r.CodeCoverage.CommandsExecutedCount) { $r.CodeCoverage.CommandsExecutedCount } else { $r.CodeCoverage.NumberOfCommandsExecuted }
"pester=$pv passed=$($r.PassedCount) failed=$($r.FailedCount) coverage=$([math]::Round(100*$ex/[math]::Max($an,1),1))"
$r.TestResult | Where-Object Result -ne 'Passed' | ForEach-Object { "FAILED: $($_.Name) :: $($_.FailureMessage)" }
