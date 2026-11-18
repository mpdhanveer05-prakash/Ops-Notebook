# C07-LAB01 reference solution. Runs the report in every PowerShell it can find on this machine.
# The real lab sets the marker in your $PROFILE; here the marker is injected for the child process so no profile is touched.
$ErrorActionPreference = 'Stop'
$lab = if ($env:LAB_DIR) { $env:LAB_DIR } else { Join-Path ([IO.Path]::GetTempPath()) 'c07-lab01' }
$script = Join-Path $lab 'Get-ShellReport.ps1'
$env:C07_PROFILE_MARKER = 'brewbase-c07'
$targets = @(
    @{ Exe = 'powershell'; File = 'report-5.1.json' }
    @{ Exe = 'pwsh';       File = 'report-7.json' }
)
foreach ($t in $targets) {
    $cmd = Get-Command $t.Exe -ErrorAction SilentlyContinue
    if (-not $cmd) { Write-Host "SKIP $($t.Exe) not found on this machine"; continue }
    & $cmd.Source -NoProfile -ExecutionPolicy Bypass -File $script -OutFile (Join-Path $lab $t.File)
    Write-Host "wrote $($t.File)"
}
Remove-Item Env:\C07_PROFILE_MARKER
$choice = @'
# Edition choice for the Brewbase estate

Decision: use PowerShell 7 (the current LTS release, recorded from $PSVersionTable) for all new scripts and for Linux hosts.
Keep Windows PowerShell 5.1 only for modules that do not load in 7 and for the in-box scheduled tasks that already call powershell.exe.
Reason: 7 is cross-platform and supported with new releases; 5.1 is in-box on Windows but receives security fixes only.
'@
Set-Content -Path (Join-Path $lab 'choice.md') -Value $choice
Write-Host 'wrote choice.md'
