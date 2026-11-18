# C07-LAB11 check: prints PASS/FAIL lines, exits non-zero on any failure.
$lab = if ($env:LAB_DIR) { $env:LAB_DIR } else { Join-Path ([IO.Path]::GetTempPath()) 'c07-lab11' }
$file = Join-Path $lab 'Get-BrewReport.ps1'
$fail = 0
function Report($ok, $msg) { if ($ok) { "PASS $msg" } else { "FAIL $msg"; $script:fail++ } }

Report (Test-Path $file) 'Get-BrewReport.ps1 exists'
if (-not (Test-Path $file)) { exit 1 }
$text = Get-Content $file -Raw

# Scanner: token shapes and secret-looking assignments (a tiny version of what C21 tools do).
$patterns = 'brew-[A-Za-z0-9]+(-[A-Za-z0-9]+){2,}', '(?i)(password|token|secret|apikey)\s*=\s*[''"][^''"]{8,}[''"]'
$hits = foreach ($p in $patterns) { [regex]::Matches($text, $p) | ForEach-Object Value }
Report (-not $hits) "no hard-coded secret in the script$(if ($hits) { ' (found: ' + ($hits -join ', ') + ')' })"

# Unattended run: token from the environment, as a scheduled task or pipeline would supply it.
$old = $env:BREWOPS_TOKEN
try {
    $env:BREWOPS_TOKEN = 'brew-FAKE-check-0000-1111'
    $out = & $file 2>&1 | Out-String
    Report ($out -match 'PAID\s+2' -and $out -match 'PENDING\s+1') 'runs with BREWOPS_TOKEN and prints the status counts'
    Report ($out -notmatch 'brew-FAKE') 'output does not leak the token'

    Remove-Item Env:\BREWOPS_TOKEN -ErrorAction SilentlyContinue
    if (-not (Get-Command Get-Secret -ErrorAction SilentlyContinue)) {
        $failed = $false
        try { & $file *> $null; $failed = $false } catch { $failed = $_.Exception.Message -match 'No token' }
        Report $failed 'fails with a clear message when no token source is available'
    } else {
        Write-Host 'SKIP missing-token test (SecretManagement is installed, so a vault may supply the token)'
    }
} finally {
    if ($null -ne $old) { $env:BREWOPS_TOKEN = $old } else { Remove-Item Env:\BREWOPS_TOKEN -ErrorAction SilentlyContinue }
}
# History: lab folder is not a git repo; the lesson shows git log -S for that part.
if ($fail) { Write-Host "$fail check(s) failed"; exit 1 }
Write-Host 'All checks passed'
