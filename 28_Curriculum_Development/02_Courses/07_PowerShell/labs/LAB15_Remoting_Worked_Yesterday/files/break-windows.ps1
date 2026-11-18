#Requires -RunAsAdministrator
# Fault injection for C07-LAB15, run on the Windows Server VM: stop WinRM and block 5985 with a firewall rule.
$ErrorActionPreference = 'Stop'
Stop-Service WinRM -Force
Set-Service WinRM -StartupType Disabled
New-NetFirewallRule -DisplayName 'LAB15-block-5985' -Direction Inbound -Protocol TCP -LocalPort 5985 -Action Block | Out-Null
'Windows faults injected (rule LAB15-block-5985; WinRM stopped and disabled)'
