$lab = if ($env:LAB_DIR) { $env:LAB_DIR } else { Join-Path ([IO.Path]::GetTempPath()) 'c07-lab11' }
if ((Split-Path $lab -Leaf) -like 'c07-lab11*' -and (Test-Path $lab)) { Remove-Item $lab -Recurse -Force; Write-Host "Removed $lab" }
Write-Host 'If you registered a vault for the lab: Unregister-SecretVault -Name BrewVault; Reset-SecretStore -Scope CurrentUser -Force'
