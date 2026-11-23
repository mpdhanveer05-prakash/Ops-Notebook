# L12 Knowledge Check — Hints

1. Think about where DNS data is stored and how it moves between domain controllers. What AD feature handles zone replication automatically?

2. One is global (applies to all unknown domains); the other is scoped to a specific domain name. Which is which?

3. AD clients query for a special record type that maps a service name to a host. It is not an A record or CNAME. Its name starts with an underscore.

4. The cmdlet starts with Add-DnsServer and ends with the record type. It needs a zone name, a host name (the left-hand part), and an IP address.

5. There are two ways — a PowerShell cmdlet and a classic cmd command. Both clear the local resolver cache on the Windows client.

6. Two things need to be enabled: one on the zone (marks records as candidates for removal), and one on the DNS server (actually removes them). What are the two settings?

7. The default intervals are symmetrical. Each is one week. Together they give a two-week grace period.

8. Two commands show adapter settings including DNS server IPs — one is a PowerShell cmdlet; the other is a classic network utility that shows "all" adapter details.
