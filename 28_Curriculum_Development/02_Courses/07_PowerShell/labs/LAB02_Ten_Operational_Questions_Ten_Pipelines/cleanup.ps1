# C07-LAB02 cleanup. Removes the working folder only.
$lab = if ($env:LAB_DIR) { $env:LAB_DIR } else { Join-Path ([IO.Path]::GetTempPath()) 'c07-lab02' }
if ((Split-Path $lab -Leaf) -notlike '*c07-lab02') { throw "Refusing to delete $lab" }
if (Test-Path $lab) { Remove-Item -LiteralPath $lab -Recurse -Force; Write-Host "Removed $lab" } else { Write-Host 'Nothing to clean' }
