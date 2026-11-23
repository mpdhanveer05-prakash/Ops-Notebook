# L12 Knowledge Check — Answers

1. AD-integrated zones store DNS data as AD objects, providing automatic replication via AD replication, secure dynamic updates (only domain-joined computers can register), and high availability (all DCs with the DNS role can receive updates). Standard primary zones use zone files and require separate zone transfers.

2. A forwarder sends all unresolved queries to an upstream DNS server (e.g. 8.8.8.8) for external resolution. A conditional forwarder sends queries for a specific domain to a specific DNS server (e.g. all queries for retailpartner.com go to 10.5.0.1). Forwarders are global; conditional forwarders are per-domain.

3. SRV (Service Locator) records. AD clients query for `_ldap._tcp.corp.brewbase.test` and `_kerberos._tcp.corp.brewbase.test` to find domain controllers and Kerberos servers.

4. `Add-DnsServerResourceRecordA -ZoneName "corp.brewbase.test" -Name "app01" -IPv4Address "192.168.10.20"`

5. `Clear-DnsClientCache` (PowerShell) or `ipconfig /flushdns` (cmd).

6. Enable aging on the zone: `Set-DnsServerZoneAging -Name "corp.brewbase.test" -Aging $true -NoRefreshInterval 7.00:00:00 -RefreshInterval 7.00:00:00`. Enable scavenging on the server: `Set-DnsServer -ComputerName DC01 -ScavengingInterval 7.00:00:00`. Both must be enabled — aging marks records as stale; scavenging deletes them.

7. 7 days (the default no-refresh interval). The default refresh interval is also 7 days, giving 14 days total before a record is eligible for scavenging.

8. `Get-DnsClientServerAddress` (PowerShell) or `ipconfig /all` (cmd) — look for the DNS Servers field on the network adapter.
