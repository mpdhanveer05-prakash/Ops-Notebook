# C04-L12 Knowledge check: answers

1. **a) A.** An A record maps a domain name to an IPv4 address. AAAA maps to IPv6, CNAME creates an alias, and PTR maps an IP to a name (reverse DNS).

2. **b) It performs the full iterative query chain on behalf of the client, consulting root servers, TLD servers, and authoritative servers.** A stub resolver (OS libc) sends one recursive query and waits for the final answer. The recursive resolver does all the iterative work and returns only the final answer to the stub.

3. **c) The resolver discards the cached entry and queries again on the next request.** TTL is a maximum cache duration. After 300 s, the entry expires. The next query will go to the upstream resolver (or authoritative server) to fetch a fresh answer.

4. **b) Shows each step of the iterative resolution from the root downward.** `dig +trace` bypasses the configured resolver and starts the query at the root servers, showing each referral and answer at each level of the hierarchy.

5. **c) Creating an alias that points one name to another name.** `www.brewbase.test CNAME brewbase.test` means "www.brewbase.test is another name for brewbase.test." The resolver then resolves `brewbase.test` to get the final IP. CNAME cannot coexist with other record types at the apex of a zone.

6. **b) UDP 53 (with TCP 53 for large responses).** DNS uses UDP for speed; responses over 512 bytes (or 4096 with EDNS0) fall back to TCP. DNS over TLS (DoT) uses TCP 853.

7. **c) The queried name does not exist in the DNS.** NXDOMAIN (Non-eXistent Domain) means the authoritative server confirmed the name does not exist in the zone. This is different from SERVFAIL (resolver error) or REFUSED (resolver declined the query).

8. **c) CoreDNS answers queries for `service.namespace.svc.cluster.local` with the Service's ClusterIP.** Each Kubernetes pod has CoreDNS as its DNS resolver. When a pod queries a service by its short name (e.g. `orders-api`), the search domains in `/etc/resolv.conf` expand it to the FQDN `orders-api.default.svc.cluster.local`, which CoreDNS resolves from its in-memory service registry.
