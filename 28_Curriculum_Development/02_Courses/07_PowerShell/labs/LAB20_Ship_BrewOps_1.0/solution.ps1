#Requires -Version 5.1
# C07-LAB20 reference solution: copies the finished repository over the working folder, builds 1.0.0 and publishes it to
# the local repository folder, then writes review.md. Add -CertificateThumbprint to sign (see C07-L19).
[CmdletBinding()]
param(
    [string]$Root = (Join-Path ([IO.Path]::GetTempPath()) 'c07-lab20'),
    [string]$CertificateThumbprint
)
$ErrorActionPreference = 'Stop'
Copy-Item -Path (Join-Path $PSScriptRoot 'files\reference\*') -Destination $Root -Recurse -Force
Copy-Item -LiteralPath (Join-Path $PSScriptRoot 'files\reference\.github') -Destination $Root -Recurse -Force
$repo = Join-Path $Root 'repo'
if (Test-Path -LiteralPath $repo) { Remove-Item -LiteralPath $repo -Recurse -Force }
$buildArgs = @{ Version = '1.0.0'; RepositoryPath = $repo }
if ($CertificateThumbprint) { $buildArgs['CertificateThumbprint'] = $CertificateThumbprint }
& (Join-Path $Root 'build.ps1') @buildArgs | Format-List
$review = @'
# Review of the 0.9.0 starter against REVIEW_CHECKLIST.md

- **src/BrewOps/BrewOps.psd1** - exports only two commands. Why it matters: onboarding, reporting and cleanup do not exist, so the toolkit cannot be called 1.0. Fix: add the commands and list them explicitly.
- **tests/BrewOps.Tests.ps1** - three tests only; Warning and Critical thresholds, the endpoint check and retries are not tested. Why: coverage is far below the 70 percent gate and the riskiest branches are untested. Fix: add tests with mocked Get-BrewDiskInfo and Invoke-WebRequest.
- **(missing) build.ps1** - no repeatable build. Why: a package built by hand differs on every machine. Fix: a build script that gates on the changelog and writes a checksum.
- **(missing) .github/workflows/ci.yml** - no automated test run on Windows and Linux. Why: portability bugs appear only on the other platform. Fix: a matrix workflow running PSScriptAnalyzer and Pester.
- **README.md** - no commands table, no run instructions. Why: a new operator cannot tell which commands are safe to repeat. Fix: document each command, its safety and the config precedence.
- **Get-BrewHealth.ps1** - a single check path swallows endpoint failures into Critical, which is right, but the failure reason is only in Detail. Why: a scheduler needs an exit code. Fix: an entry script that maps overall status to exit codes.
'@
Set-Content -LiteralPath (Join-Path $Root 'review.md') -Value $review
'Solution applied: repository completed, 1.0.0 built and published to the local repo folder.'
