# L12 Knowledge Check — Solutions

1. AD-integrated zones replicate through AD replication — no separate DNS zone transfer configuration is needed. Every writable DC with the DNS Server role hosts a copy and can accept dynamic updates. Standard primary zones use a flat zone file and require zone transfer configuration (AXFR/IXFR) to replicate. Only the primary server accepts updates in the standard model.

2. A forwarder is configured on the DNS server globally: `Set-DnsServerForwarder -IPAddress 8.8.8.8`. Every query that is not authoritative is forwarded there. A conditional forwarder targets one specific domain: `Add-DnsServerConditionalForwarderZone -Name "retailpartner.com" -MasterServers 10.5.0.1`. Use conditional forwarders when you need queries for a partner or subsidiary domain to go to their DNS, while all other external queries go to your ISP or a public resolver.

3. SRV records. The format is `_service._protocol.domain`. AD clients look up `_ldap._tcp.corp.brewbase.test` to find LDAP/domain controllers and `_kerberos._tcp.corp.brewbase.test` for Kerberos KDCs. If SRV records are missing, clients cannot authenticate. Fix: restart the Netlogon service on the DC — it re-registers SRV records in DNS on start.

4. Full command: `Add-DnsServerResourceRecordA -ZoneName "corp.brewbase.test" -Name "app01" -IPv4Address "192.168.10.20"`. To verify: `Get-DnsServerResourceRecord -ZoneName "corp.brewbase.test" -Name "app01"`.

5. PowerShell: `Clear-DnsClientCache`. Classic: `ipconfig /flushdns`. To view before clearing: `Get-DnsClientCache` or `ipconfig /displaydns`. Clearing the cache forces the client to re-query DNS on the next request rather than using a stale cached record.

6. Step 1 — enable zone aging: `Set-DnsServerZoneAging -Name "corp.brewbase.test" -Aging $true -NoRefreshInterval 7.00:00:00 -RefreshInterval 7.00:00:00`. Step 2 — enable server scavenging: `Set-DnsServer -ComputerName DC01 -ScavengingInterval 7.00:00:00`. Both are required. Without aging, records are never marked as candidates for removal. Without scavenging, aging-marked records are never deleted.

7. Default no-refresh interval: 7 days (168 hours). Default refresh interval: 7 days. Total grace period: 14 days. During the no-refresh interval, registered records cannot refresh their timestamp (prevents refresh storms). During the refresh interval, records should refresh; if they do not, they become stale. After both intervals pass, the next scavenging run removes them.

8. PowerShell: `Get-DnsClientServerAddress -AddressFamily IPv4`. This shows per-adapter DNS server addresses. Classic: `ipconfig /all` — look for "DNS Servers" under each adapter. For AD clients, the DNS server addresses must be DC IPs (never 8.8.8.8 or 1.1.1.1 for the primary DNS server).
