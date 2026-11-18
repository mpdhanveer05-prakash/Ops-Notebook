# C07-LAB08 cleanup: deletes the lab folder.
$lab = if ($env:LAB_DIR) { $env:LAB_DIR } else { Join-Path $env:TEMP 'c07-lab08' }
if (-not $lab.EndsWith('c07-lab08')) { throw "Refusing to delete a folder not named c07-lab08: $lab" }
if (Test-Path $lab) { Remove-Item -LiteralPath $lab -Recurse -Force }
Write-Output 'Cleaned up.'
