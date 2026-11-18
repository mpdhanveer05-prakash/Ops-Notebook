#Requires -RunAsAdministrator
# Run ON APP01 in an elevated Windows PowerShell 5.1 or PowerShell 7 session. Registers the JEA endpoint 'BrewHelpDesk'.
$ErrorActionPreference = 'Stop'
$module = 'C:\Program Files\WindowsPowerShell\Modules\BrewHelpDesk'      # JEA role capability files must live in a module's RoleCapabilities folder
New-Item -ItemType Directory -Force -Path (Join-Path $module 'RoleCapabilities') | Out-Null
Copy-Item (Join-Path $PSScriptRoot 'BrewHelpDesk.psrc') (Join-Path $module 'RoleCapabilities') -Force
New-ModuleManifest -Path (Join-Path $module 'BrewHelpDesk.psd1') -ModuleVersion '1.0.0' -Author 'Brewbase Ops' -Description 'Holder for the BrewHelpDesk JEA role capability'
if (-not (Test-PSSessionConfigurationFile -Path (Join-Path $PSScriptRoot 'BrewHelpDesk.pssc'))) { throw 'Session configuration file is invalid' }
New-Item -ItemType Directory -Force -Path 'C:\ProgramData\JEAConfiguration\Transcripts' | Out-Null
Register-PSSessionConfiguration -Name BrewHelpDesk -Path (Join-Path $PSScriptRoot 'BrewHelpDesk.pssc') -Force
Get-PSSessionConfiguration -Name BrewHelpDesk | Format-List Name, Permission, RunAsVirtualAccount
