#Requires -RunAsAdministrator
# Cleanup on the Windows VM: undo break-windows.ps1.
Remove-NetFirewallRule -DisplayName 'LAB15-block-5985' -ErrorAction SilentlyContinue
Set-Service WinRM -StartupType Automatic; Start-Service WinRM
