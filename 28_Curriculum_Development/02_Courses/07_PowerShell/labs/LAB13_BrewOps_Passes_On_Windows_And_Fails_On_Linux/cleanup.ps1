$lab = if ($env:LAB_DIR) { $env:LAB_DIR } else { Join-Path ([IO.Path]::GetTempPath()) 'c07-lab13' }
if ((Split-Path $lab -Leaf) -like 'c07-lab13*' -and (Test-Path $lab)) { Remove-Item $lab -Recurse -Force; Write-Host "Removed $lab" }
