#Requires -Version 5.1
# Wrapper a scheduler runs: transcript around the health script, exit code passed through.
param(
    [Parameter(Mandatory)][string]$ScriptPath,
    [Parameter(Mandatory)][string]$WorkDir,
    [string]$HealthUrl = 'http://localhost:3000/healthz'
)
$transcriptDir = Join-Path $WorkDir 'transcripts'
if (-not (Test-Path -LiteralPath $transcriptDir)) { New-Item -ItemType Directory -Path $transcriptDir | Out-Null }
$transcript = Join-Path $transcriptDir ('run-{0:yyyyMMdd-HHmmss}.txt' -f (Get-Date))
Start-Transcript -Path $transcript | Out-Null
$code = 4
try {
    & $ScriptPath -WorkDir $WorkDir -HealthUrl $HealthUrl
    $code = $LASTEXITCODE
    Write-Output "BrewOpsHealth exit code: $code"
}
catch {
    Write-Output "Wrapper error: $($_.Exception.Message)"
}
finally {
    Stop-Transcript | Out-Null
    # keep the last 30 transcripts only
    Get-ChildItem -LiteralPath $transcriptDir -Filter 'run-*.txt' | Sort-Object LastWriteTime -Descending |
        Select-Object -Skip 30 | Remove-Item -Force
}
exit $code
