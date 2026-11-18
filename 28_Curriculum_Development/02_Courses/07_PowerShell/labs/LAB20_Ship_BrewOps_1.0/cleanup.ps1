#Requires -Version 5.1
# C07-LAB20 cleanup: removes the lab folder (repository, artifacts, local repo folder). Any temp test copies are removed by the test runner.
[CmdletBinding()]
param([string]$Root = (Join-Path ([IO.Path]::GetTempPath()) 'c07-lab20'))
if (Test-Path -LiteralPath $Root) { Remove-Item -LiteralPath $Root -Recurse -Force }
Get-ChildItem -LiteralPath ([IO.Path]::GetTempPath()) -Directory -Filter 'pester3-*' -ErrorAction SilentlyContinue | Remove-Item -Recurse -Force -ErrorAction SilentlyContinue
if (-not (Test-Path -LiteralPath $Root)) { 'Cleaned: lab folder removed' } else { 'Something remains' }
