---
id: C04-L21
title: "CDNs and the network edge"
course: C04
module: C04-M6
type: mixed
level: intermediate
duration: 120
lab_id: C04-LAB21
status: draft
last_reviewed: 2026-11-18
validated_on: null
---

# CDNs and the network edge

## 1. Lesson introduction

A Brewbase barista opens the ordering app to show a customer the menu. The menu images load instantly in London, Tokyo and São Paulo — even though the Brewbase origin server is a single VM in Frankfurt. The customer's order confirmation takes 200 ms everywhere, while the product images load in under 20 ms. The images look the same as yesterday's; why are they faster?

The answer is a **Content Delivery Network (CDN)**. A CDN is a geographically distributed network of cache servers (called **edge nodes** or **Points of Presence, PoPs**) placed close to users around the world. When a user requests a static asset, the nearest edge node serves it from its local cache rather than making the user wait for a round trip to the origin server.

This lesson teaches what CDNs are, how they work, how to configure caching correctly, and how the same edge infrastructure also provides DDoS mitigation, TLS termination and web application firewalling.

## 2. Prerequisites

- **C04-L14 HTTP from request line to HTTP/3:** `Cache-Control`, `ETag`, `Last-Modified` headers.
- **C04-L15 TLS, certificates and HTTPS:** TLS termination at the edge.
- **C04-L19 NGINX as a reverse proxy:** `proxy_cache` module — the lab emulates a CDN edge with NGINX.
- **C04-L07 Routing and the path a packet takes:** anycast routing is used in CDN PoP selection.

## 3. Learning objectives

After this lesson you will be able to:

1. **Explain** how a CDN uses anycast and edge caches to reduce latency and origin load.
2. **Configure** an NGINX `proxy_cache` block that emulates a CDN edge with appropriate TTLs.
3. **Choose** the correct `Cache-Control` directives for static assets, API responses and personalised pages.
4. **Explain** cache keys, TTLs, `ETag` revalidation, cache busting and cache invalidation.
5. **Describe** CDN-adjacent edge services: DDoS absorption, WAF, TLS termination and their trade-offs.

## 4. Conceptual explanation

### 4.1 Why distance matters

The speed of light limits network latency. A packet travelling from London to Frankfurt and back takes about 20 ms just for physics. From London to New York: ~70 ms. From London to Sydney: ~270 ms.

For static assets (images, CSS, JavaScript), every kilobyte and every round trip adds up. A page with 50 assets from an origin 100 ms away takes 5,000 ms even if the network is otherwise perfect. A CDN edge node 5 ms away serves the same assets in 250 ms.

### 4.2 How a CDN works

A CDN places **edge nodes** (sometimes called PoPs — Points of Presence) in data centres close to users: in major cities, internet exchange points and ISP co-location facilities. When a DNS query for `cdn.brewbase.com` arrives, the CDN uses **anycast** or DNS-based load balancing to return the IP of the nearest edge node.

When a user requests `https://cdn.brewbase.com/static/logo.png`:
1. The DNS resolver returns the nearest edge node's IP.
2. The edge node checks its local cache.
3. **Cache HIT:** the asset is served directly from the edge. The origin server is not contacted.
4. **Cache MISS:** the edge fetches the asset from the origin (or from an **origin shield**), caches it, and serves it to the user.

Subsequent requests for the same asset from any user near the same edge node get a cache hit. The origin receives at most one request per TTL per PoP, regardless of how many users request the asset.

### 4.3 Cache keys and TTLs

A **cache key** uniquely identifies a cached response. The default key is the full URL including the host and path. The edge only serves a cached response if the incoming request matches the key exactly.

Cache headers control how long a cached response is valid:

| Header | Meaning |
|--------|---------|
| `Cache-Control: max-age=86400` | Cache for 86400 seconds (1 day) in any cache |
| `Cache-Control: s-maxage=3600` | Cache for 1 hour in shared caches (CDN) only |
| `Cache-Control: no-store` | Never cache |
| `Cache-Control: private` | Only cache in the user's browser, not in a CDN |
| `Cache-Control: no-cache` | Cache but always revalidate before serving |
| `ETag: "abc123"` | A fingerprint; browsers send `If-None-Match: "abc123"` to revalidate |

### 4.4 Cache busting

A cached asset cannot be updated until its TTL expires. If you deploy new CSS but the CDN is caching the old version for 7 days, users see the stale version.

**Cache busting** avoids this by changing the URL when the content changes:
- Versioned filenames: `app.v2.3.1.js` or `app.a3f8b2d.js` (hash of content)
- Query strings: `app.js?v=2.3.1`

When the filename changes, it is a new cache key — the CDN fetches the new version on the next request. The old URL can still be cached with a long TTL (even 1 year) because it will never change.

### 4.5 Origin shield and tiered caching

A large CDN may have hundreds of edge nodes. Without an origin shield, a cache miss at any edge means a request to the origin. With a popular asset and a short TTL, the origin could receive thousands of requests per second from edge nodes worldwide.

An **origin shield** is an additional caching layer between the edge nodes and the origin:
- Edge nodes check the shield on a miss before going to the origin.
- Only the shield contacts the origin.
- The origin sees at most one request per asset per TTL, regardless of how many edge nodes miss.

### 4.6 What the CDN terminates

Modern CDNs do more than cache:

| Service | What it does |
|---------|-------------|
| **TLS termination** | The CDN holds the certificate and terminates TLS at the edge. Connections to the origin use a separate (possibly private) TLS session. |
| **DDoS absorption** | The CDN's edge network has massive bandwidth. Volumetric attacks are absorbed at the edge before reaching the origin. |
| **WAF (Web Application Firewall)** | Inspect HTTP requests for SQL injection, XSS, bad bots and known CVEs before they reach the application. |
| **Edge compute** | Run lightweight code (Cloudflare Workers, Lambda@Edge) at the edge to modify requests/responses without round-tripping to the origin. |

**The trust boundary:** when the CDN terminates TLS, the origin no longer sees the client's certificate or IP directly. The original client IP must be forwarded in the `X-Forwarded-For` header. For the connection from CDN to origin to be secure, the origin must only accept HTTPS connections from known CDN IP ranges.

### 4.7 Key terms

| Term | Meaning |
|------|---------|
| **PoP (Point of Presence)** | A CDN edge location; a data centre with caching servers |
| **Anycast** | Routing technique where many servers share one IP; DNS or BGP routes clients to the nearest one |
| **Cache HIT / MISS** | Whether the requested resource was found in the edge cache |
| **TTL (Time To Live)** | How long a cached response is valid |
| **Cache key** | The identifier used to look up a cached response (usually URL + selected headers) |
| **Cache busting** | Changing a resource's URL when its content changes so CDN caches the new version |
| **Origin shield** | A central cache tier between edge nodes and the origin server |
| **s-maxage** | The TTL for shared/CDN caches specifically (overrides `max-age` for CDN) |
| **Stale-while-revalidate** | Serve a stale cached response immediately while fetching a fresh one in the background |
| **Edge compute** | Code that runs on CDN edge nodes (Cloudflare Workers, Lambda@Edge) |

## 5. Architecture and working principles

```mermaid
%% C04-D23 CDN request flow with edge and origin shield
sequenceDiagram
    participant B as Browser
    participant E as CDN Edge PoP<br/>(nearest city)
    participant S as Origin Shield<br/>(central cache)
    participant O as Origin Server<br/>(Brewbase)

    Note over B,O: First request — cache cold

    B->>E: GET /static/logo.png
    E-->>B: X-Cache-Status: MISS
    E->>S: GET /static/logo.png
    S-->>E: X-Cache-Status: MISS
    S->>O: GET /static/logo.png
    O-->>S: 200 OK + Cache-Control: max-age=86400
    S-->>E: 200 OK (now cached at shield)
    E-->>B: 200 OK (now cached at edge)

    Note over B,O: Subsequent requests — edge cache warm

    B->>E: GET /static/logo.png
    E-->>B: 200 OK + X-Cache-Status: HIT<br/>(origin not contacted)

    Note over B,O: API endpoint — not cached

    B->>E: GET /api/orders (no-store)
    E->>O: GET /api/orders (bypasses cache)
    O-->>E: 200 OK + Cache-Control: no-store
    E-->>B: 200 OK (not cached)
```

*Figure C04-D23: First request (cold cache): browser → edge PoP → origin shield → origin server. Each layer caches the response. Subsequent requests: browser → edge PoP → cache HIT (origin not contacted). API endpoint with `no-store` always passes through to origin.*

**Flow explanation:**
1. The first browser request arrives at the nearest edge PoP. No cached copy exists, so the edge fetches from the origin shield.
2. The shield also has no copy, so it fetches from the origin. The origin returns `Cache-Control: max-age=86400`.
3. Both the shield and the edge cache the response. Future requests from any user near this edge PoP get a cache HIT — the origin receives zero additional requests for 24 hours.
4. The API endpoint sets `no-store`; the CDN never caches it and always forwards to the origin.

## 6. Real-world engineering examples

**Scenario 1 — Brewbase menu images:**
The Brewbase menu has 40 product images, each about 150 KB. Without a CDN, each of the 5,000 morning-rush customers fetching all images means 200,000 origin requests and 30 GB of origin bandwidth. With a CDN and `s-maxage=86400`, the first request per PoP per day fetches from the origin; every other request is a cache HIT. Origin requests drop from 200,000 to roughly 1 per PoP (there are ~20 PoPs) = 20 requests.

**Scenario 2 — Cache busting after a menu redesign:**
The Brewbase frontend team deploys a new menu layout. The CSS file changes from `menu.css` to `menu.a3f8b2d.css` (content hash). Old browsers with `menu.css` cached get the old version for its remaining TTL. New requests use `menu.a3f8b2d.css`, which the CDN fetches fresh. No cache invalidation needed.

**Scenario 3 — Personalised order history:**
The `/orders/history` endpoint returns a different list for every user. If the CDN cached this, every user would see someone else's orders. The correct header: `Cache-Control: private, no-store`. CDNs respect `private` and do not store these responses.

## 7. Technical demonstration

### 7.1 NGINX as a CDN edge (proxy_cache)

```nginx
proxy_cache_path /var/cache/nginx levels=1:2 keys_zone=edge_cache:10m
                 max_size=1g inactive=60m use_temp_path=off;

server {
    listen 8081;

    proxy_cache edge_cache;
    proxy_cache_use_stale error timeout updating;
    add_header X-Cache-Status $upstream_cache_status;

    location /static/ {
        proxy_pass http://origin:8080;
        proxy_cache_valid 200 24h;
        # Let origin Cache-Control override our default
    }

    location /api/ {
        proxy_pass http://origin:8080;
        proxy_cache off;  # Never cache API responses
    }
}
```

The `$upstream_cache_status` variable is `HIT`, `MISS`, `EXPIRED` or `BYPASS` — this is the equivalent of the `X-Cache-Status` header that CDNs expose.

### 7.2 Measure cache effect

```bash
# First request — MISS
curl -sI http://localhost:8081/static/logo.png | grep X-Cache-Status
# X-Cache-Status: MISS

# Second request — HIT
curl -sI http://localhost:8081/static/logo.png | grep X-Cache-Status
# X-Cache-Status: HIT

# Measure the difference
time curl -s http://localhost:8081/static/logo.png > /dev/null  # MISS: includes upstream latency
time curl -s http://localhost:8081/static/logo.png > /dev/null  # HIT: served from cache
```

### 7.3 Verify non-caching for API

```bash
# API endpoints should always MISS
curl -sI http://localhost:8081/api/orders | grep X-Cache-Status
# X-Cache-Status: BYPASS (or no header if proxy_cache off)
```

## 8. Hands-on lab

**Lab C04-LAB21 — Build a tiny CDN edge for the Brewbase web front end**

See `labs/LAB21_Build_A_Tiny_CDN_Edge_For_Brewbase/README.md` for the full lab guide.

**Summary of tasks:**
1. Run the Brewbase web container as the origin server.
2. Configure NGINX with `proxy_cache` as the simulated CDN edge.
3. Add artificial latency (`tc netem`) to the upstream connection to make cache benefits visible.
4. Measure response times before and after the cache warms up.
5. Set `Cache-Control` headers correctly on static assets, the menu API and the orders endpoint.
6. Verify that the orders endpoint is never cached (personalised response).

## 9. Common mistakes and troubleshooting

| Symptom | Cause | Fix |
|---------|-------|-----|
| All requests show `MISS` | Cache not persisting; `proxy_cache_path` misconfigured or disk full | Check NGINX error log; verify the cache directory exists and has space |
| Static assets are `BYPASS` | Missing `proxy_cache edge_cache;` on the location | Confirm the cache zone name matches the `proxy_cache_path` zone |
| Personalised responses get cached | Missing or wrong `Cache-Control` header on the response | Add `Cache-Control: private, no-store` on the origin; add `proxy_ignore_headers Cache-Control` only if you explicitly override |
| Cache never expires | TTL set too long (`proxy_cache_valid 200 365d`) | Use realistic TTLs; set `s-maxage` on the origin to control CDN TTL separately from browser TTL |
| Client IP lost at origin | CDN terminates TLS; origin sees CDN IP | Add `proxy_set_header X-Forwarded-For $proxy_add_x_forwarded_for` and read it in the origin |

## 10. Best practices

1. **Cache static assets with long TTLs (days or weeks) and use cache busting.** Once you have content-hash filenames, a year-long TTL is safe.
2. **Use `s-maxage` to set CDN TTL independently from `max-age` (browser TTL).** `Cache-Control: max-age=60, s-maxage=86400` means: browser caches for 1 minute, CDN caches for 1 day.
3. **Never cache personalised or authenticated responses in the CDN.** Use `Cache-Control: private, no-store` on user-specific endpoints.
4. **Use `stale-while-revalidate` for near-static data.** Serve the cached response immediately while refreshing in the background.
5. **Monitor your cache hit rate.** A hit rate below 70-80% for a static-asset CDN indicates misconfigured TTLs, too many cache keys (query string variations), or a small edge cache.
6. **Understand the trust boundary.** The origin must only accept connections from known CDN IP ranges, or any user who discovers the origin IP can bypass the CDN and WAF.
7. **Test cache behaviour explicitly.** Use `curl -I` and check `X-Cache-Status` before deploying.
8. **Choose CDN TTLs based on how often content actually changes**, not on how long you think it will stay the same.

## 11. Knowledge check

1. What is the primary mechanism by which a CDN reduces latency for static assets?
   - a) Compressing responses to reduce transfer time
   - b) *Serving responses from an edge node physically closer to the user*
   - c) Upgrading the origin server to handle more connections
   - d) Using HTTP/2 to multiplex requests

2. The CDN returns `X-Cache-Status: HIT`. What happened?
   - a) The CDN forwarded the request to the origin and cached the response
   - b) The CDN forwarded the request but the origin returned an error
   - c) *The CDN served the response from its local cache without contacting the origin*
   - d) The CDN rejected the request

3. You want browsers to cache an asset for 1 hour but the CDN to cache it for 24 hours. Which header achieves this?
   - a) `Cache-Control: max-age=86400, browser-ttl=3600`
   - b) `Cache-Control: max-age=3600, cdn-ttl=86400`
   - c) *`Cache-Control: max-age=3600, s-maxage=86400`*
   - d) `Cache-Control: public=86400, private=3600`

4. What problem does cache busting solve?
   - a) Prevents the CDN from caching sensitive data
   - b) Removes duplicate cached entries
   - c) *Allows long TTLs while still enabling immediate updates by changing the asset URL when content changes*
   - d) Reduces CDN storage costs

5. The `/api/my-orders` endpoint returns different data for each user. Which `Cache-Control` value is correct?
   - a) `max-age=60`
   - b) `s-maxage=0`
   - c) `no-cache`
   - d) *`private, no-store`*

6. What is an origin shield in a CDN?
   - a) A firewall that protects the origin from direct internet access
   - b) *An intermediate cache layer between edge nodes and the origin that reduces origin requests on cache misses*
   - c) A TLS certificate that the CDN uses to authenticate with the origin
   - d) A DDoS protection service

7. A CDN terminates TLS at the edge. What must the origin do to see the client's real IP address?
   - a) Nothing — the origin still sees the client IP directly
   - b) Read the `Host` header
   - c) *Read the `X-Forwarded-For` header added by the CDN*
   - d) Use PROXY protocol on the connection from CDN to origin

8. Which directive in an NGINX `proxy_cache` configuration tells NGINX to never cache a location?
   - a) `proxy_cache_valid 0`
   - b) `proxy_cache_bypass 1`
   - c) `proxy_cache_key none`
   - d) *`proxy_cache off`*

## 12. Practical assignment

**Task:** Configure caching for the Brewbase web front end.

Using the NGINX `proxy_cache` configuration from section 7.1 as your starting point:
1. Run any HTTP server as the origin (Python's `http.server` or the Brewbase web container).
2. Configure NGINX with a cache zone of 100 MB.
3. Add artificial latency to the upstream: `sudo tc qdisc add dev lo root netem delay 50ms`.
4. Measure the response time for `/static/logo.png` before and after the cache warms up.
5. Configure the following cache policies:
   - `/static/*`: cache for 24 hours, add `X-Cache-Status` header.
   - `/api/health`: cache for 10 seconds (useful for monitoring dashboards).
   - `/api/orders/*`: never cache.
6. Verify each policy with `curl -I` and show the `X-Cache-Status` output.
7. Remove the artificial latency after the lab: `sudo tc qdisc del dev lo root`.

**Acceptance criteria:**
- `/static/logo.png` shows `HIT` on the second request.
- Measured response time is ≥40 ms less on a HIT than on a MISS (due to the 50 ms delay).
- `/api/orders/anything` always shows `BYPASS` or no cache header.

## 13. Lesson summary

A CDN reduces latency by placing cache servers (edge nodes) close to users worldwide. When a user requests a cached asset, the nearest edge node serves it without contacting the origin, cutting round-trip times from hundreds of milliseconds to single digits.

Cache behaviour is controlled by `Cache-Control` headers. Static assets with content-hash filenames can safely use very long TTLs. Personalised or authenticated endpoints must set `private, no-store` to prevent CDN caching. `s-maxage` lets you set a different TTL for CDN caches and browser caches independently.

Modern CDNs provide more than caching: TLS termination at the edge, DDoS absorption, WAF and edge compute all sit in front of the origin. The trade-off is that the CDN becomes a trust boundary — the origin must only accept connections from the CDN, not from the open internet.

## 14. Further learning

- **Cloudflare Learning Centre — How CDNs work:** `cloudflare.com/learning/cdn/` — practical overview with real-world examples.
- **MDN — HTTP caching:** `developer.mozilla.org/en-US/docs/Web/HTTP/Caching` — definitive reference for `Cache-Control` directives.
- **NGINX proxy_cache documentation:** `nginx.org/en/docs/http/ngx_http_proxy_module.html` — every proxy_cache directive explained.
- **High Performance Browser Networking (Grigorik) — Chapter 12:** covers CDN architecture and browser caching in depth.
