# L13 Knowledge Check — Solutions

1. DORA sequence: (1) Discover — the client broadcasts a DHCPDISCOVER packet to 255.255.255.255 on UDP port 67; (2) Offer — one or more DHCP servers respond with a DHCPOFFER containing an available IP, lease duration, and options; (3) Request — the client broadcasts a DHCPREQUEST to signal which offer it accepts (broadcasts so other servers know the client chose elsewhere); (4) Acknowledge — the chosen server responds with a DHCPACK containing the IP, lease time, and all configured options (gateway, DNS, domain). The client then configures its NIC with the leased address.

2. AD authorization: `Add-DhcpServerInDC -DnsName "dc01.corp.brewbase.test" -IPAddress 192.168.10.10`. This writes a record to the DomainDnsZones partition. When the DHCP Server service starts, it checks AD for its own record — if not found, it enters an unauthorized state and does not serve leases. Run `Get-DhcpServerInDC` to list authorized servers. Note: third-party DHCP servers (Linux ISC DHCP) ignore this AD check; only Windows DHCP servers enforce it.

3. Load balance: DC01 handles 50% of Discover packets (by hashing the client's MAC address), DC02 handles the other 50%. Both are always active. If one fails, the other automatically takes over the full pool using the Maximum Client Lead Time (MCLT). Hot standby: DC01 serves all requests; DC02 stays in standby, receiving lease sync, but only responds to Discovers after a timeout when DC01 is unreachable. Load balance is better for production because there is no failover delay.

4. Full command: `Add-DhcpServerv4Scope -Name "CorpLAN" -StartRange 192.168.10.100 -EndRange 192.168.10.200 -SubnetMask 255.255.255.0 -State Active -LeaseDuration (New-TimeSpan -Days 8)`. Verify: `Get-DhcpServerv4Scope`.

5. Option 3 (Router). The full option set command: `Set-DhcpServerv4OptionValue -ScopeId 192.168.10.0 -Router 192.168.10.1 -DnsServer 192.168.10.10,192.168.10.11 -DnsDomain "corp.brewbase.test"`. Option numbers: 1=Subnet Mask, 3=Router, 6=DNS Servers, 15=DNS Domain Name, 51=Lease Time.

6. TCP port 647. The failover relationship must have TCP 647 allowed through Windows Defender Firewall on both servers. The firewall rule is created automatically when you configure failover. Verify connectivity: `Test-NetConnection -ComputerName dc02 -Port 647`. Check failover health: `Get-DhcpServerv4Failover`.

7. `Get-DhcpServerv4Lease -ScopeId 192.168.10.0`. Output columns include IPAddress, ClientId (MAC), HostName, LeaseExpiryTime, AddressState. Active leases show AddressState "Active"; expired but not yet released leases show "Expired". To find a specific client: `Get-DhcpServerv4Lease -ScopeId 192.168.10.0 | Where-Object HostName -eq "CLIENT01"`.

8. `Add-DhcpServerv4ExclusionRange -ScopeId 192.168.10.0 -StartRange 192.168.10.1 -EndRange 192.168.10.20`. The exclusion range must be within the scope's start/end range. Addresses in the exclusion range are part of the scope definition but are never assigned dynamically. Use exclusions for statically assigned devices (DCs, printers, switches) so their addresses are not accidentally offered to a DHCP client.
