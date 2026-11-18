# C07-LAB09 cleanup: deletes the lab folder.
$lab = if ($env:LAB_DIR) { $env:LAB_DIR } else { Join-Path $env:TEMP 'c07-lab09' }
if (-not $lab.EndsWith('c07-lab09')) { throw "Refusing to delete a folder not named c07-lab09: $lab" }
if (Test-Path $lab) { Remove-Item -LiteralPath $lab -Recurse -Force }
Write-Output 'Cleaned up.'
