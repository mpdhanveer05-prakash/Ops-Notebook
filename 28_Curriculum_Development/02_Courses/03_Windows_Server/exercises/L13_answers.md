# L13 Knowledge Check — Answers

1. DORA: Discover (client broadcasts to find DHCP servers), Offer (server responds with available IP and lease terms), Request (client broadcasts which offer it accepts), Acknowledge (server confirms the lease and sends all scope options).

2. Authorize the server in Active Directory using `Add-DhcpServerInDC -DnsName "dc01.corp.brewbase.test" -IPAddress 192.168.10.10`. An unauthorized Windows DHCP server will start but will not issue leases to clients.

3. Load-balance: both servers are active simultaneously and share the address pool by percentage (default 50/50). Both respond to client requests. Hot standby: one server is active; the standby server only takes over when the active server is offline. Load-balance provides better performance and resilience; hot standby is simpler to manage for dedicated standby configurations.

4. `Add-DhcpServerv4Scope -Name "CorpLAN" -StartRange 192.168.10.100 -EndRange 192.168.10.200 -SubnetMask 255.255.255.0 -State Active`

5. Option 3 is the router (default gateway). Set with `Set-DhcpServerv4OptionValue -ScopeId 192.168.10.0 -Router 192.168.10.1`.

6. TCP port 647. Both servers must allow inbound TCP 647 through Windows Defender Firewall for failover synchronization to work.

7. `Get-DhcpServerv4Lease -ScopeId 192.168.10.0` shows all active leases for a scope, including IP address, client hostname, MAC address, and lease expiry time.

8. `Add-DhcpServerv4ExclusionRange -ScopeId 192.168.10.0 -StartRange 192.168.10.1 -EndRange 192.168.10.20`. Excluded ranges are within the scope's start/end range but are never assigned to clients.
