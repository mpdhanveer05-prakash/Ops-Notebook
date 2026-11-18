$lab = if ($env:LAB_DIR) { $env:LAB_DIR } else { Join-Path ([IO.Path]::GetTempPath()) 'c07-lab12' }
if ((Split-Path $lab -Leaf) -like 'c07-lab12*' -and (Test-Path $lab)) { Remove-Item $lab -Recurse -Force; Write-Host "Removed $lab" }
Write-Host 'If you ran Part B: Unregister-PSResourceRepository -Name BrewLocal'
