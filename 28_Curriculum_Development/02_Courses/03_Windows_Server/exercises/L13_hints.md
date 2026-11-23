# L13 Knowledge Check — Hints

1. The four steps form an acronym. The client starts and ends with a broadcast; the server's first response is an offer, not a binding assignment.

2. This is an AD security feature that prevents rogue DHCP servers on the network. The cmdlet starts with Add-DhcpServer.

3. Both modes provide high availability, but differ in whether both servers are simultaneously active. Which mode serves clients from both servers at the same time?

4. The cmdlet starts with Add-DhcpServer and ends with v4Scope. It needs a name, start and end of the range, subnet mask, and state.

5. DHCP options are numbered. The default gateway is one of the first options defined. Its number is a single digit.

6. DHCP failover is not standard DHCP traffic (port 67/68). It uses a dedicated TCP port for server-to-server synchronization. The number is in the 600s.

7. The cmdlet starts with Get-DhcpServer and specifies a ScopeId parameter.

8. An exclusion is a range of addresses inside the scope that is reserved and not assigned. The cmdlet starts with Add-DhcpServer.
