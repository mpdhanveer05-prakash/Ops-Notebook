---
id: C04-L12
title: "DNS from resolver to authoritative server"
course: C04
module: C04-M4
type: mixed
level: intermediate
duration: 90
lab_id: C04-LAB12
status: draft
last_reviewed: 2026-11-18
validated_on: null
---

# DNS from resolver to authoritative server

## 1. Lesson introduction

The Brewbase till wants to send an order to `api.brewbase.test`. It has no idea what IP address that name maps to. It asks its DNS resolver. The resolver asks a root server. The root server delegates to the `.test` TLD server. The `.test` TLD server delegates to Brewbase's authoritative server. That server answers: `203.0.113.10`. Total time: 20–50 ms on the first query, microseconds from cache.

DNS (Domain Name System) is the phonebook of the internet. It translates human-readable names into IP addresses (and much more). It is a distributed, hierarchical, cached database. When DNS breaks, everything breaks: web pages, APIs, email, cloud deployments. Engineers who understand DNS can diagnose failures in minutes; those who do not spend hours wondering why the IP address in the curl works but the hostname does not.

## 2. Prerequisites

- C04-L04: IP addresses — DNS resolves names to these.
- C04-L09: NAT — DNS queries often cross NAT boundaries.
- C04-L11: UDP — DNS primarily uses UDP port 53 (falling back to TCP for large responses).

## 3. Learning objectives

After this lesson you will be able to:

1. **Describe** the DNS hierarchy: root, TLD, authoritative, and recursive resolver.
2. **Explain** the DNS resolution process (recursive and iterative queries).
3. **Identify** common DNS record types: A, AAAA, CNAME, MX, TXT, NS, SOA, PTR.
4. **Use** `dig` and `host` to query DNS and interpret the output.
5. **Explain** DNS caching and TTL.

## 4. Conceptual explanation

### 4.1 Key terms

| Term | Definition |
|---|---|
| **DNS** | Domain Name System — the distributed database mapping names to resources |
| **Zone** | A portion of the DNS namespace managed by one organisation |
| **Domain** | A label in the DNS hierarchy: `brewbase.test`, `api.brewbase.test` |
| **FQDN** | Fully Qualified Domain Name — a domain ending with a dot: `api.brewbase.test.` |
| **Stub resolver** | The DNS client on a host (usually provided by the OS) |
| **Recursive resolver** | A server that performs the full query on behalf of the stub resolver (often called a "DNS server") |
| **Root server** | One of 13 sets of servers that answer queries for the DNS root zone |
| **TLD** | Top-Level Domain — `.com`, `.org`, `.test`, country codes |
| **Authoritative server** | The server that holds the official records for a zone |
| **A record** | Maps a domain name to an IPv4 address |
| **AAAA record** | Maps a domain name to an IPv6 address |
| **CNAME** | Canonical Name — an alias pointing to another domain name |
| **TTL** | Time To Live — how many seconds a resolver may cache the answer |
| **SOA record** | Start of Authority — metadata about a zone (primary NS, serial, refresh intervals) |

### 4.2 The DNS hierarchy

DNS is organised as a tree. The root (`.`) is at the top. Below it are TLDs (`.com`, `.org`, `.uk`, `.test`). Below TLDs are second-level domains (`brewbase.test`, `google.com`). Below those are subdomains (`api.brewbase.test`, `www.google.com`).

Each level is managed by a different organisation:
- Root zone: ICANN/IANA — 13 root server groups (Anycast, thousands of physical servers).
- `.com` TLD: Verisign.
- `brewbase.test`: Brewbase's IT team (or their DNS hosting provider).

Delegation is key: a TLD nameserver does not know the IP of `api.brewbase.test`; it knows which nameservers are authoritative for `brewbase.test` and delegates to them.

### 4.3 The resolution process

When the till queries `api.brewbase.test`:

1. **Stub resolver** on the till checks its local cache. Miss.
2. Stub resolver sends a **recursive query** to the **recursive resolver** (e.g. `8.8.8.8` or the shop router at `10.1.0.1`).
3. Recursive resolver checks its cache. Miss.
4. Recursive resolver sends an **iterative query** to a **root server** (e.g. `198.41.0.4`): "What is `api.brewbase.test`?"
5. Root server responds: "I don't know, but here are the `.test` nameservers."
6. Recursive resolver queries a `.test` TLD nameserver: "What is `api.brewbase.test`?"
7. TLD server responds: "I don't know, but here are the `brewbase.test` nameservers."
8. Recursive resolver queries the `brewbase.test` authoritative nameserver: "What is `api.brewbase.test`?"
9. Authoritative server responds: "A record: `203.0.113.10`, TTL 300."
10. Recursive resolver caches the answer (for 300 s) and returns it to the stub resolver.
11. Stub resolver caches it and returns `203.0.113.10` to the application.

**Iterative vs recursive**: a recursive query asks "give me the final answer, doing all the work"; an iterative query asks "give me the best answer you have or a referral." Stubs use recursive; resolvers use iterative toward the hierarchy.

### 4.4 Common record types

| Type | Purpose | Example |
|---|---|---|
| **A** | IPv4 address | `api.brewbase.test. 300 IN A 203.0.113.10` |
| **AAAA** | IPv6 address | `api.brewbase.test. 300 IN AAAA 2001:db8::1` |
| **CNAME** | Alias to another name | `www.brewbase.test. CNAME brewbase.test.` |
| **MX** | Mail exchanger | `brewbase.test. MX 10 mail.brewbase.test.` |
| **TXT** | Arbitrary text (SPF, DKIM, verification) | `brewbase.test. TXT "v=spf1 mx ~all"` |
| **NS** | Nameservers for a zone | `brewbase.test. NS ns1.brewbase.test.` |
| **SOA** | Zone authority information | `brewbase.test. SOA ns1 admin 2026111801 ...` |
| **PTR** | Reverse DNS (IP→name) | `10.113.0.203.in-addr.arpa. PTR api.brewbase.test.` |

### 4.5 TTL and caching

Each DNS record has a TTL (Time To Live) in seconds. Resolvers cache the record for the TTL duration. A short TTL (60 s) means changes propagate quickly but DNS traffic is higher. A long TTL (86400 s = 1 day) reduces traffic but means old records linger.

**Negative TTL (NXDOMAIN)**: if a name does not exist, the SOA record's minimum field specifies how long to cache the negative response.

**DNS propagation**: when you change a DNS record, different resolvers around the world see the change at different times, depending on when their cached copies expire. This is why "DNS changes take up to 48 hours to propagate" — it is the old TTL expiring.

## 5. Architecture and working principles

```mermaid
%% C04-D13
sequenceDiagram
    participant S as Stub Resolver<br/>(Till OS)
    participant R as Recursive Resolver<br/>(8.8.8.8 or shop router)
    participant Root as Root Nameserver<br/>(one of 13 groups)
    participant TLD as .test TLD NS
    participant Auth as brewbase.test<br/>Authoritative NS

    S->>R: Recursive query: A? api.brewbase.test
    Note over R: Cache miss
    R->>Root: Iterative: A? api.brewbase.test
    Root-->>R: Referral: .test NS = ns1.iana.test
    R->>TLD: Iterative: A? api.brewbase.test
    TLD-->>R: Referral: brewbase.test NS = ns1.brewbase.test
    R->>Auth: Iterative: A? api.brewbase.test
    Auth-->>R: Answer: 203.0.113.10 TTL 300
    Note over R: Cache answer for 300 s
    R-->>S: Answer: 203.0.113.10
    Note over S: Cache for 300 s; return to app
```

## 6. Real-world engineering examples

**Brewbase scenario — DNS-based load balancing**: The authoritative server for `api.brewbase.test` returns three A records with different IP addresses (round-robin DNS). Each till's resolver gets a different one (DNS does not guarantee order). This distributes load across three API server IPs without a load balancer. Drawback: if one server goes down, DNS still returns its IP until the TTL expires; all tills that cached it will see failures for up to 300 s.

**DevOps scenario — CoreDNS in Kubernetes**: Every Kubernetes cluster runs CoreDNS as the in-cluster DNS resolver. When a pod queries `orders-api.default.svc.cluster.local`, CoreDNS answers with the Service's ClusterIP. Kubernetes uses DNS for all service discovery. Debugging `CrashLoopBackOff` with network issues: check `kubectl exec pod -- nslookup orders-api` first.

## 7. Technical demonstration

```bash
# Full recursive query with trace
dig +trace api.brewbase.test A

# Query a specific resolver
dig @8.8.8.8 api.brewbase.test A

# Check TTL and all record types
dig api.brewbase.test ANY

# Reverse DNS
dig -x 203.0.113.10

# Short output for scripting
host api.brewbase.test

# Query NS records (which servers are authoritative?)
dig brewbase.test NS

# Check SOA (zone serial for change detection)
dig brewbase.test SOA

# Check DNSSEC validation
dig +dnssec example.com A
```

Expected `dig` output for an A record:
```
;; ANSWER SECTION:
api.brewbase.test.  300  IN  A  203.0.113.10

;; Query time: 22 msec
;; SERVER: 8.8.8.8#53(8.8.8.8)
;; MSG SIZE rcvd: 56
```

## 8. Hands-on lab

**Lab C04-LAB12**: Configure a local DNS resolver using `systemd-resolved` or `dnsmasq`. Add a custom zone for `brewbase.test`. Use `dig +trace` to follow a query from the stub resolver to a root server. Verify that the Brewbase hosts resolve correctly and that negative caching (NXDOMAIN) works. See `labs/LAB12_Local_DNS_Resolver_And_Custom_Zone/README.md`.

## 9. Common mistakes and troubleshooting

| Symptom | Likely cause | Fix |
|---|---|---|
| Name resolves to old IP after change | TTL not yet expired at resolver | Lower TTL before changes; wait for expiry, then change |
| `NXDOMAIN` for a name that exists | Query going to wrong resolver | Check `/etc/resolv.conf`; verify resolver IP |
| `SERVFAIL` | Recursive resolver cannot reach authoritative NS | Check authoritative NS reachability; check DNSSEC |
| Kubernetes pod cannot resolve service | CoreDNS unhealthy or wrong search domain | `kubectl exec pod -- nslookup <svc>`; check CoreDNS pods |
| Intermittent failures | Different answers from split-horizon DNS | Check if internal and external resolvers return different answers |
| Slow DNS | Resolver has no cache; querying root every time | Check resolver cache size; ensure local caching resolver is in use |

## 10. Best practices

1. Set a short TTL (60–300 s) on records you change frequently (blue-green, canary deployments); use longer TTLs (3600+) for stable records.
2. Always configure a redundant secondary nameserver (`NS` record) for every zone.
3. Use split-horizon DNS for internal names: internal resolvers return private IPs; external resolvers return public IPs.
4. Enable DNSSEC on public zones to prevent DNS spoofing.
5. Monitor your authoritative nameservers; a DNS outage is an application outage.
6. In Kubernetes, use FQDN notation (ending in `.`) or search domains carefully to avoid ambiguity between cluster-local and external names.

## 11. Knowledge check

1. What DNS record type maps a domain name to an IPv4 address?
   - **a) A** ★
   - b) AAAA
   - c) CNAME
   - d) PTR

2. What does a recursive resolver do that a stub resolver does not?
   - a) It caches records
   - **b) It performs the full iterative query chain on behalf of the client, consulting root servers, TLD servers, and authoritative servers** ★
   - c) It stores zone files
   - d) It validates DNSSEC

3. If an A record has a TTL of 300, what happens 350 seconds after it was cached?
   - a) The cache keeps it for another 300 s
   - b) The name becomes unresolvable
   - **c) The resolver discards the cached entry and queries again on the next request** ★
   - d) The TTL resets to 300 automatically

4. What does `dig +trace` do?
   - a) Shows the full TCP connection
   - **b) Shows each step of the iterative resolution from the root downward** ★
   - c) Enables DNSSEC validation
   - d) Traces the network path like traceroute

5. What is a CNAME record used for?
   - a) Mapping an IP to a name (reverse DNS)
   - b) Identifying the mail server for a domain
   - **c) Creating an alias that points one name to another name** ★
   - d) Listing the nameservers for a zone

6. Which port does DNS primarily use?
   - a) TCP 53
   - **b) UDP 53 (with TCP 53 for large responses)** ★
   - c) UDP 5353
   - d) TCP 853

7. What does `NXDOMAIN` mean in a DNS response?
   - a) The record type does not exist
   - b) The resolver timed out
   - **c) The queried name does not exist in the DNS** ★
   - d) The resolver refused the query

8. How does Kubernetes service discovery use DNS?
   - a) Services are hard-coded in `/etc/hosts` on each pod
   - b) kube-proxy handles DNS queries for service IPs
   - **c) CoreDNS answers queries for `service.namespace.svc.cluster.local` with the Service's ClusterIP** ★
   - d) Services use ARP to announce their IPs

## 12. Practical assignment

1. Use `dig +trace api.brewbase.test A` (or any real domain) and document each step in the trace: which server was queried, what was the response, and what type (referral or answer). Identify where the resolution went from iterative to authoritative.
2. Write a simple `dnsmasq` configuration snippet that would make `api.brewbase.test` resolve to `203.0.113.10` and `db.brewbase.test` resolve to `10.10.3.5` for a local test environment.
3. Explain why a Kubernetes pod might see `NXDOMAIN` for `orders-api` while `orders-api.default.svc.cluster.local` resolves correctly. What is the fix?

## 13. Lesson summary

DNS translates domain names to IP addresses (and other resources). The hierarchy has root, TLD, and authoritative nameservers; a recursive resolver queries them iteratively on behalf of clients. Each record has a TTL controlling cache duration. Common record types are A (IPv4), AAAA (IPv6), CNAME (alias), MX (mail), TXT (verification), NS (nameservers), SOA (zone metadata) and PTR (reverse). The `dig` command is the standard DNS diagnostic tool. In Kubernetes, CoreDNS provides in-cluster DNS and is the foundation of service discovery.

## 14. Further learning

- RFC 1034/1035: the original DNS specification.
- RFC 4035: DNSSEC.
- `dig(1)` man page.
- DNS and BIND, 5th edition (O'Reilly) — the authoritative reference book.
- CoreDNS documentation: coredns.io.
- C04-L13: DHCP — often delivers the resolver IP alongside the host IP.
