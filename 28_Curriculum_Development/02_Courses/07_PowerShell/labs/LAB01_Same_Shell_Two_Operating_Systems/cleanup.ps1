# C07-LAB01 cleanup. Removes the working folder; touches nothing else (your $PROFILE edits are yours to revert).
$lab = if ($env:LAB_DIR) { $env:LAB_DIR } else { Join-Path ([IO.Path]::GetTempPath()) 'c07-lab01' }
if ((Split-Path $lab -Leaf) -notlike '*c07-lab01') { throw "Refusing to delete $lab" }
if (Test-Path $lab) { Remove-Item -LiteralPath $lab -Recurse -Force; Write-Host "Removed $lab" } else { Write-Host 'Nothing to clean' }
