# L16 Knowledge Check — Answers

1. Domain profile: active when the machine can contact a domain controller; intended for internal trusted networks. Private profile: for home or trusted office networks; manually assigned. Public profile: default for unknown networks (hotel WiFi, public hotspot); most restrictive. Each profile has its own rule set and default actions. A machine with two NICs (one internal, one on a public network) can have both Domain and Public profiles active simultaneously.

2. The default action for inbound traffic with no matching rule is Block. For outbound traffic with no matching rule, the default is Allow. This "default deny inbound, default allow outbound" posture means you must explicitly allow inbound services.

3. The NetSecurity module. It is built into Windows Server 2025 and Windows 11. Import with `Import-Module NetSecurity`. Key cmdlets: `Get-NetFirewallRule`, `New-NetFirewallRule`, `Set-NetFirewallRule`, `Remove-NetFirewallRule`, `Enable-NetFirewallRule`, `Disable-NetFirewallRule`.

4. `New-NetFirewallRule -Name "Allow-HTTPS-Inbound" -DisplayName "Allow HTTPS Inbound" -Direction Inbound -Protocol TCP -LocalPort 443 -Action Allow -Profile Domain`

5. Block rules always override Allow rules, regardless of rule priority or order. If a Block rule and an Allow rule both match the same packet, the packet is dropped. To allow traffic, you must remove or disable the Block rule — you cannot "out-prioritize" it with an Allow rule.

6. `Set-NetFirewallProfile -Profile Domain -LogBlocked True -LogFileName "%systemroot%\system32\LogFiles\Firewall\pfirewall.log" -LogMaxSizeKilobytes 4096`. After enabling, dropped packets are written to the log file. Read with `Get-Content $env:SystemRoot\System32\LogFiles\Firewall\pfirewall.log -Tail 100`.

7. GPO-delivered rules survive server rebuilds, are automatically applied to new machines in the OU, cannot be accidentally deleted by administrators (without also changing the GPO), and are auditable through GPMC. Manually configured rules are lost when the OS is reinstalled and require per-machine management.

8. `Test-NetConnection -ComputerName APP01 -Port 443`. It reports TcpTestSucceeded: True (port open) or False (filtered/closed). It also shows the round-trip time. `Test-NetConnection` is the PowerShell replacement for `telnet host port` for port connectivity testing.
