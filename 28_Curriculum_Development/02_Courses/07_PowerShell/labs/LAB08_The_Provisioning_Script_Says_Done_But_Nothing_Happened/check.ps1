# C07-LAB08 check: failure-injection tests. Prints PASS or FAIL per check; exits 1 if any FAIL.
# Fails right after setup.ps1 (the broken script) and passes after solution.ps1 (or after you fix the script yourself).
$lab    = if ($env:LAB_DIR) { $env:LAB_DIR } else { Join-Path $env:TEMP 'c07-lab08' }
$script = Join-Path $lab 'Provision-Brewbase.ps1'
$exe    = (Get-Process -Id $PID).Path
$script:failed = 0
function Test-Check([string]$Name, [scriptblock]$Test) {
    $ok = $false
    try { $ok = [bool](& $Test) } catch { $ok = $false }
    if ($ok) { Write-Output "PASS $Name" } else { Write-Output "FAIL $Name"; $script:failed++ }
}
if (-not (Test-Path $script)) { Write-Output 'FAIL Provision-Brewbase.ps1 not found'; exit 1 }

# Build an isolated scenario: config, templates and an empty output folder.
function New-Scenario([string]$Name, [string]$ConfigJson, [hashtable]$ExtraTemplates = @{}) {
    $dir = Join-Path $lab "scenarios\$Name"
    if (Test-Path $dir) { Remove-Item $dir -Recurse -Force }
    New-Item "$dir\templates" -ItemType Directory -Force | Out-Null
    Copy-Item (Join-Path $lab 'templates\*') "$dir\templates" -Force
    foreach ($k in $ExtraTemplates.Keys) { Set-Content -LiteralPath "$dir\templates\$k" -Value $ExtraTemplates[$k] }
    Set-Content -LiteralPath "$dir\config.json" -Value $ConfigJson
    $dir
}
function Invoke-Scenario([string]$Dir) {
    $text = & $exe -NoProfile -ExecutionPolicy Bypass -File $script -ConfigPath "$Dir\config.json" -TemplateDir "$Dir\templates" -OutDir "$Dir\out" 2>&1 | Out-String
    [pscustomobject]@{ Exit = $LASTEXITCODE; Text = $text; Out = "$Dir\out" }
}

$goodJson = Get-Content (Join-Path $lab 'config.json') -Raw

# T0: the happy path still works
$r0 = Invoke-Scenario (New-Scenario 't0-good' $goodJson)
Test-Check 'T0 good config: exit code 0' { $r0.Exit -eq 0 }
Test-Check 'T0 good config: both .cfg files exist with no tokens left' { (Get-ChildItem $r0.Out -Filter *.cfg).Count -eq 2 -and -not (Select-String -Path "$($r0.Out)\*.cfg" -Pattern '\{\{' -Quiet) }
Test-Check 'T0 good config: summary.txt lists orders-api and web (fault 4: empty pipeline)' { $s = @(Get-Content "$($r0.Out)\summary.txt"); $s -contains 'orders-api' -and $s -contains 'web' }

# T1: a missing template must fail the run (fault 1: swallowed non-terminating error)
$missing = ($goodJson | ConvertFrom-Json); $missing.services += [pscustomobject]@{ name = 'payments'; port = 9000; template = 'payments.tmpl' }
$r1 = Invoke-Scenario (New-Scenario 't1-missing-template' ($missing | ConvertTo-Json -Depth 5))
Test-Check 'T1 missing template: non-zero exit code' { $r1.Exit -ne 0 }
Test-Check 'T1 missing template: the failure names payments' { $r1.Text -match '(?im)^.*(fail|error|exception).*payments' }
Test-Check 'T1 missing template: payments is not listed as provisioned' { -not (Test-Path "$($r1.Out)\summary.txt") -or (@(Get-Content "$($r1.Out)\summary.txt") -notcontains 'payments') }

# T2: a template with a token the script does not know; the validator exits 3 (fault 2: ignored exit code, fault 3: typo'd counter)
$r2 = Invoke-Scenario (New-Scenario 't2-unknown-token' $goodJson @{ 'web.tmpl' = "name={{NAME}}`nport={{PORT}}`ntier={{TIER}}" })
Test-Check 'T2 unresolved token: non-zero exit code' { $r2.Exit -ne 0 }
Test-Check 'T2 unresolved token: the failure names web' { $r2.Text -match '(?im)^.*(fail|error|exception).*web' }
Test-Check 'T2 unresolved token: web is not listed as provisioned' { @(Get-Content "$($r2.Out)\summary.txt" -ErrorAction SilentlyContinue) -notcontains 'web' }

# T3: no services at all must not report success (fault 4)
$r3 = Invoke-Scenario (New-Scenario 't3-no-services' '{ "region": "eu-west", "services": [] }')
Test-Check 'T3 empty service list: non-zero exit code' { $r3.Exit -ne 0 }

# T4: the success message is not printed when anything failed
Test-Check 'T4 no "Provisioning complete." after a failure' { $r1.Text -notmatch 'Provisioning complete' -and $r2.Text -notmatch 'Provisioning complete' -and $r3.Text -notmatch 'Provisioning complete' }

# Static: defensive settings that catch typos early
Test-Check 'script sets StrictMode (typo detection)' { (Get-Content $script -Raw) -match 'Set-StrictMode\s+-Version\s+(Latest|[2-9])' }
Test-Check 'script reads $LASTEXITCODE after the native command' { (Get-Content $script -Raw) -match '\$LASTEXITCODE' }

Remove-Item (Join-Path $lab 'scenarios') -Recurse -Force -ErrorAction SilentlyContinue
if ($script:failed -gt 0) { Write-Output "$($script:failed) check(s) failed."; exit 1 }
Write-Output 'All checks passed.'
