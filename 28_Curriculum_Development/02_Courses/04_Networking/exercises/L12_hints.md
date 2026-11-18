# C04-L12 Practical assignment: hints

<details><summary>Hint 1: reading dig +trace output</summary>

The trace output shows three sections per delegation level: (1) the query sent, (2) the server queried, and (3) the response. Look for lines starting with the queried name and ending in `NS` (a referral) or `A`/`AAAA` (the final answer). The last server in the chain that returns an `A` record is the authoritative server.
</details>

<details><summary>Hint 2: dnsmasq configuration for local names</summary>

Add lines to `/etc/dnsmasq.conf` or a file in `/etc/dnsmasq.d/`:
```
address=/api.brewbase.test/203.0.113.10
address=/db.brewbase.test/10.10.3.5
```
Restart dnsmasq and test with `dig @127.0.0.1 api.brewbase.test`.
</details>

<details><summary>Hint 3: Kubernetes NXDOMAIN for short names</summary>

Inside a pod, `/etc/resolv.conf` has `search default.svc.cluster.local svc.cluster.local cluster.local`. When you query `orders-api`, the resolver appends search domains: `orders-api.default.svc.cluster.local` resolves. If you get NXDOMAIN for `orders-api` but not the FQDN, the issue is usually that the pod is in a different namespace than the service, so `default.svc.cluster.local` is wrong. Fix: use the FQDN or add the correct namespace to the query: `orders-api.orders.svc.cluster.local`.
</details>
