# C07-LAB07 cleanup: stops both mock servers (by the pids setup recorded) and deletes the lab folder.
$lab = if ($env:LAB_DIR) { $env:LAB_DIR } else { Join-Path $env:TEMP 'c07-lab07' }
if (-not $lab.EndsWith('c07-lab07')) { throw "Refusing to delete a folder not named c07-lab07: $lab" }
foreach ($tag in 'orders', 'payments') {
    $pidFile = Join-Path $lab "$tag.pid"
    if (Test-Path $pidFile) {
        $srv = [int](Get-Content $pidFile)
        Stop-Process -Id $srv -Force -ErrorAction SilentlyContinue
        Wait-Process -Id $srv -Timeout 10 -ErrorAction SilentlyContinue
    }
}
if (Test-Path $lab) { Remove-Item -LiteralPath $lab -Recurse -Force }
Write-Output 'Cleaned up.'
