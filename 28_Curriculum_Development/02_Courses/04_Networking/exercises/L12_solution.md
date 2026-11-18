# C04-L12 Practical assignment: reference solution

## 1. dig +trace walkthrough (using google.com as example)

```
$ dig +trace google.com A

; <<>> DiG 9.18 <<>> +trace google.com A

.                       518400  IN  NS  a.root-servers.net.
...
# Step 1: queried root server 198.41.0.4 → referral to .com TLD NS

com.                    172800  IN  NS  a.gtld-servers.net.
...
# Step 2: queried .com TLD server → referral to google.com authoritative NS

google.com.             345600  IN  NS  ns1.google.com.
...
# Step 3: queried google.com NS → final A record answer

google.com.             300     IN  A   142.250.x.x
# Answer from authoritative server
```

Each step: (1) root → referral to .com TLD, (2) .com TLD → referral to google.com NS, (3) google.com NS → A record answer. The last server responding with an `A` record (not an `NS` record) is the authoritative server.

## 2. dnsmasq local zone configuration

```
# /etc/dnsmasq.d/brewbase.conf

# Suppress forwarding of these names to upstream resolvers
local=/brewbase.test/

# A records for Brewbase hosts
address=/api.brewbase.test/203.0.113.10
address=/db.brewbase.test/10.10.3.5
address=/orders-api.brewbase.test/203.0.113.10

# Set TTL for local answers (optional, default is 0 — no caching)
local-ttl=300
```

Test:
```bash
sudo systemctl restart dnsmasq
dig @127.0.0.1 api.brewbase.test A
# ;; ANSWER SECTION:
# api.brewbase.test.      300  IN  A  203.0.113.10
dig @127.0.0.1 missing.brewbase.test A
# ;; status: NXDOMAIN
```

## 3. Kubernetes short-name NXDOMAIN

**Root cause**: the pod's `/etc/resolv.conf` search domain is `<namespace>.svc.cluster.local`. If the service is in namespace `orders` but the pod is in namespace `default`, the query `orders-api` expands to `orders-api.default.svc.cluster.local` — which does not exist.

```
# Inside pod in 'default' namespace
nslookup orders-api          # NXDOMAIN — wrong namespace
nslookup orders-api.orders   # resolves via orders.svc.cluster.local
nslookup orders-api.orders.svc.cluster.local  # FQDN — always works
```

**Fix options**:
1. Use the full service FQDN in the application configuration: `orders-api.orders.svc.cluster.local`.
2. If the pod and service are in the same namespace, the short name works.
3. Add a Kubernetes ExternalName service in the same namespace that proxies to the service in the other namespace.

## Marking notes

- dig trace must correctly identify root → TLD → authoritative chain and name the final authoritative server.
- dnsmasq config must use `address=` directive; must include `local=/brewbase.test/` to prevent external lookups.
- Kubernetes answer must name the namespace mismatch as the cause and the FQDN as the fix.
