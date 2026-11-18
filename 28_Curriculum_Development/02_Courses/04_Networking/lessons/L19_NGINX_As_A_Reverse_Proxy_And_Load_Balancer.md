---
id: C04-L19
course: C04
module: C04-M6
title: NGINX as a reverse proxy and load balancer
level: intermediate
type: hands-on
estimated_minutes: 150
prerequisites: [C04-L18, C04-L15]
environment: local-containers
cost: "Free"
tools: ["Ubuntu Server 24.04 VM ubu1", "Docker Engine 27+ with Compose v2", "nginx:1.28-alpine image (verify current tag)", "python:3.12-slim image (verify current tag)", "curl 8.5", "OpenSSL 3.0"]
diagrams: [C04-D21]
labs: [C04-LAB19]
deprecations: [DEP-04]
owner_links: [C12-L13]
status: draft
last_reviewed: 2026-11-12
validated_on: null
---

# NGINX as a reverse proxy and load balancer

## 1. Lesson introduction

Brewbase's orders-api has outgrown one container. The team now runs three identical copies (replicas) so that one crash, one deploy or one busy minute does not take ordering offline. That raises practical questions the previous lesson answered only in principle. Which address do customers use, when there are three servers? Who holds the TLS certificate? How does each replica learn the customer's real address for fraud checks and logs, when every connection it receives comes from the proxy? What happens to a customer whose request lands on the replica that just died? And what stops one buggy till from sending a thousand orders a second?

The usual answer is a **reverse proxy**: one program at the front door that accepts every client connection, decides where each request should go, forwards it to a backend, and passes the answer back. **NGINX** (pronounced "engine-x") is one of the most widely deployed reverse proxies and web servers. You will meet it in front of Python and Node.js APIs, inside container images that serve single-page applications, as the TLS endpoint on a single cloud VM, and in countless older Kubernetes guides.

In this lesson you configure NGINX from first principles: how its configuration is structured, how it chooses a server block and a location, how `proxy_pass` and `upstream` spread requests across replicas, which headers carry client information, how TLS termination and HTTP/2 are switched on, which timeouts and buffers matter, how to rate-limit an endpoint, and how to change configuration without dropping a single connection. You will also clear up a confusion that catches many people in 2026: the retirement of the Kubernetes **ingress-nginx** controller, which is not the same thing as NGINX.

**The problem this lesson solves:** without a working front door, scaling an API to several replicas does not make it more available. With one, you can add, remove, drain and replace replicas while customers see a single, stable, encrypted address.

## 2. Prerequisites

- Load-balancing vocabulary: layer 4 versus layer 7, algorithms, health checks, client IP preservation ([C04-L18](L18_Load_Balancing_Concepts.md)).
- TLS, certificates, a lab certificate authority and `curl --cacert` ([C04-L15](L15_TLS_Certificates_And_HTTPS.md)).
- HTTP requests, status codes and `curl -v`, `-H`, `-w` ([C04-L14](L14_HTTP_From_Request_Line_To_HTTP3.md)).
- Docker Engine and `docker compose` on `ubu1`, installed in C04-L14. Refresher: a **container** is an isolated process started from an **image**; a Compose file (`compose.yaml`) describes several containers and the private network that joins them, and containers on that network find each other by service name through Docker's built-in DNS server at `127.0.0.11`. Compose itself is taught properly in [C12-L13](../../12_Docker/lessons/) .

**Self-check:**
1. What is the difference between a layer 4 and a layer 7 load balancer?
2. Why does a backend behind a proxy see the proxy's IP address as the source of every connection?
3. What file does a client need to trust a certificate issued by your lab CA?

## 3. Learning objectives

After this lesson you will be able to:

1. **Configure** NGINX server blocks, `proxy_pass` and `upstream` groups (weights, `max_fails`, `fail_timeout`) to route and balance requests for a multi-instance API, and validate and reload the configuration safely.
2. **Terminate** TLS at NGINX with HTTP-to-HTTPS redirection and HTTP/2, and **forward** client information with the `Host`, `X-Real-IP`, `X-Forwarded-For` and `X-Forwarded-Proto` headers.
3. **Tune** proxy timeouts and buffering for an endpoint, **configure** WebSocket upgrade headers, and **apply** `limit_req` rate limiting to an endpoint.
4. **Explain** the difference between NGINX the web server and the retired Kubernetes ingress-nginx controller, and what Kubernetes uses instead.

## 4. Conceptual explanation

### 4.1 Forward proxies and reverse proxies

A **proxy** is a program that receives a request from a client and makes a new request on the client's behalf. There are two kinds, named after whose side they work on:

| | Forward proxy | Reverse proxy |
|---|---|---|
| Works for | The **clients** (an office, a school) | The **servers** (a web site, an API) |
| Clients know about it? | Yes, they are configured to use it | No; to them it *is* the site |
| Typical jobs | Filtering, caching and logging outbound web access | TLS termination, routing, load balancing, caching, rate limiting, hiding backends |

From now on, "proxy" means reverse proxy. The machines or containers behind it are the **backends** or **upstreams** (NGINX's word). The proxy has two separate TCP connections for every request: one **downstream** to the client and one **upstream** to a backend. Everything in this lesson follows from that fact. The backend never sees the client's TCP connection, so anything it needs to know about the client (address, original scheme, original host name) must be passed to it in headers.

### 4.2 The NGINX process model

When NGINX starts, it creates one **master process** and several **worker processes**:

- The **master** runs as root (in a container, as the container's root user). It reads and checks the configuration, opens the listening ports (ports below 1024 need root), opens log files and starts the workers. It does not handle requests itself.
- Each **worker** is an ordinary process (user `nginx` in the official image) that handles thousands of connections at once with an **event loop**: instead of one thread per connection, the worker asks the kernel "which of my connections have data ready?" (epoll on Linux) and serves whichever are ready. That is why one small NGINX can hold tens of thousands of mostly idle keep-alive connections. `worker_processes auto;` starts one worker per CPU core, and `worker_connections` (1024 in the official image) caps the connections each worker may hold, counting both downstream and upstream connections.
- When caching is enabled (lesson C04-L21), a **cache manager** and **cache loader** process also appear.

This design explains how NGINX changes configuration without downtime. On a **reload** (`nginx -s reload`, which sends the master the HUP signal), the master parses the new configuration. If it is invalid, the master logs the error and carries on with the old workers: nothing breaks. If it is valid, the master starts new workers with the new configuration and tells the old workers to stop accepting new connections, finish the requests they are serving, and exit. At no moment is the port closed. A **restart** of the container or service, by contrast, stops everything and starts again, dropping connections in flight.

| Command (inside the NGINX container or host) | Effect |
|---|---|
| `nginx -t` | Parse and check the whole configuration, including that files exist and upstream host names resolve; change nothing |
| `nginx -T` | Same as `-t`, then print the complete configuration with every included file: what NGINX really sees |
| `nginx -s reload` | Graceful reload as described above |
| `nginx -s quit` | Graceful shutdown: finish requests, then exit |
| `nginx -s stop` | Fast shutdown |
| `nginx -V` | Version and the modules compiled in |

### 4.3 How the configuration is structured

NGINX configuration is made of **directives**. A **simple directive** is a name, parameters and a semicolon: `worker_processes auto;`. A **block directive** has braces and contains other directives: `server { ... }`. A block is also called a **context**. The contexts you use for proxying nest like this:

```text
main context            (worker_processes, error_log, pid ...)
├── events { }          (worker_connections)
└── http { }            (everything about HTTP: log_format, upstream, map, limit_req_zone ...)
    ├── upstream name { }     a named group of backend servers
    └── server { }            one virtual server: listen, server_name, TLS settings
        └── location /path { }  what to do with requests whose URI matches
```

The official NGINX container image ships `/etc/nginx/nginx.conf` with the main, `events` and `http` contexts filled in, and its `http` block ends with `include /etc/nginx/conf.d/*.conf;`. So a file you drop into `conf.d/` is **already inside `http { }`**: you write `upstream`, `map`, `log_format` and `server` blocks at the top level of that file, never another `http { }`.

**Inheritance** saves repetition: a directive set in `http` applies to every `server`, and one set in `server` applies to every `location`, unless the inner context sets the same directive itself. One rule surprises everyone once: directives that can appear several times, such as `proxy_set_header` and `add_header`, are inherited **only if the inner context defines none of its own**. Add a single `proxy_set_header` inside a location and all the ones from the server block vanish for that location. The lab therefore puts all proxy headers at server level and none in the locations.

### 4.4 How NGINX chooses a server and a location

For each request NGINX makes two decisions.

**Which `server` block?** First by the address and port the connection arrived on (`listen`), then by the requested host name: for HTTPS, the name in the TLS SNI extension during the handshake; for every request, the `Host` header. It compares that name with each block's `server_name`. If nothing matches, the block marked `default_server` for that port is used, or the first block defined for the port. A common production pattern is a catch-all default server that returns 444 (NGINX closes the connection without answering) for requests that name none of your sites, such as scanners that use the bare IP address.

**Which `location` block?** Locations match the request's path (the URI without the query string). The algorithm:

1. An **exact** match, `location = /api/orders`, wins immediately.
2. Otherwise NGINX finds the **longest matching prefix** among plain prefix locations (`location /api/`, `location /`). If that longest prefix is marked `^~`, it wins and regular expressions are skipped.
3. Otherwise NGINX tries the **regular-expression** locations (`~` case-sensitive, `~*` case-insensitive) in the order they appear in the file; the first match wins.
4. If no regular expression matches, the longest prefix from step 2 is used.

So a request for `/api/orders` uses `location = /api/orders`; `/api/orders/7` and `/api/menu` use `location /api/`; `/index.html` and `/assets/app.js` fall through to `location /`.

### 4.5 Testing, reloading and reading the logs

Make every configuration change in the same three steps: **edit, test (`nginx -t`), reload (`nginx -s reload`)**. A test catches typos, directives in the wrong context, missing certificate files and upstream names that do not resolve. A reload with a broken file is harmless (the old configuration keeps running), but it is easy to miss the error and believe the change is live, so always test first and read the result.

NGINX writes two logs:

- The **access log** has one line per request, in a format you choose with `log_format`. The variables most useful for a proxy are `$remote_addr` (the downstream client), `$status` (what NGINX returned), `$upstream_addr` (which backend it tried, comma-separated if it tried several), `$upstream_status` (what each backend returned), `$request_time` (total time NGINX spent) and `$upstream_response_time` (time waiting for each backend). With those you can answer "which replica served this request, and was it slow?".
- The **error log** records problems with a severity: `debug`, `info`, `notice`, `warn`, `error`, `crit`, `alert`, `emerg`. Upstream failures appear at `error` with the client, the request and the upstream address, for example `connect() failed (111: Connection refused) while connecting to upstream`. Configuration mistakes appear as `[emerg]` and stop NGINX from starting or reloading.

In the official image both logs are symbolic links to the container's standard output and standard error, so `docker compose logs nginx` shows them. On a package-installed NGINX they live in `/var/log/nginx/`.

### 4.6 `proxy_pass` and the upstream group

`proxy_pass` inside a location makes NGINX forward matching requests. Its argument is a URL: `proxy_pass http://orders-1:3000;` sends requests to one backend. To balance across several, you name a group with `upstream` (in the http context) and point `proxy_pass` at the group's name:

```nginx
upstream orders_api {
    zone orders_api 64k;
    server orders-1:3000 max_fails=2 fail_timeout=15s;
    server orders-2:3000 max_fails=2 fail_timeout=15s;
    server orders-3:3000 weight=2;
    keepalive 16;
}
```

**The trailing-slash rule.** Whether NGINX rewrites the path depends on whether `proxy_pass` contains a URI part (anything after host and port, even just `/`):

| Location | `proxy_pass` | Client asks for | Backend receives |
|---|---|---|---|
| `location /api/` | `http://orders_api` (no URI) | `/api/menu` | `/api/menu` (unchanged) |
| `location /api/` | `http://orders_api/` (URI `/`) | `/api/menu` | `/menu` (matched prefix replaced by `/`) |
| `location /api/` | `http://orders_api/v1/` | `/api/menu` | `/v1/menu` |

Most "the proxy returns 404" tickets for a fresh configuration are this rule.

**Balancing algorithms.** Without a directive, NGINX uses **weighted round robin**: each server in turn, in proportion to its `weight` (default 1). Other choices go at the top of the `upstream` block: `least_conn;` (the server with the fewest active connections, good when request durations vary), `ip_hash;` (the same client address always reaches the same server, a crude form of persistence), and `hash $key consistent;` (choose by any value, such as a cookie or URI, with consistent hashing so that adding a server moves only a fraction of keys).

**Server parameters.** `weight=N` gives a server N times the share; `max_fails=N` and `fail_timeout=T` (defaults 1 and 10 seconds) mean "after N failed attempts within T, consider the server unavailable for T"; `backup` marks a server used only when all the others are unavailable; `down` takes a server out by hand. `zone` stores the group's state in shared memory, so all workers see the same counters and failure marks; without it each worker keeps its own.

**Passive health checks.** Open-source NGINX learns that a backend is unhealthy only from **real requests** that fail: a refused or timed-out connection, or (if you say so) certain status codes. That is a **passive** health check. It has a cost: some real requests meet the failure first. When a request fails in a way listed in `proxy_next_upstream` (default `error timeout`), NGINX retries the same request on the next server, so the client usually sees only a delay. Two safety rules are built in: NGINX does not retry a request once it has started sending the client a response, and it does not retry non-idempotent requests (POST, PATCH, LOCK) unless you add `non_idempotent`, because the first backend might already have created the order. **Active** health checks (NGINX probing `/healthz` on its own schedule) are a feature of the commercial NGINX Plus, not open-source NGINX; HAProxy, in the next lesson, has them for free.

**Upstream keep-alive.** By default NGINX opens a new TCP connection to the backend for every request and speaks HTTP/1.0. With `keepalive 16;` in the upstream block, plus `proxy_http_version 1.1;` and `proxy_set_header Connection "";` in the server or location, each worker keeps up to 16 idle connections open per group and reuses them, saving a TCP handshake per request.

**Names are resolved when the configuration loads.** NGINX looks up `orders-2` once, at start or reload, and keeps the address. If the container is replaced and gets a new address, NGINX keeps using the old one until the next reload. Since version 1.27.3, open-source NGINX can re-resolve names in an upstream with the `resolve` parameter on a `server` line, a `zone`, and a `resolver` directive (Docker's is `127.0.0.11`). The lab uses the simpler reload approach and offers `resolve` as a stretch goal.

### 4.7 Telling the backend about the client

Because the backend sees only the proxy's connection, NGINX passes client facts in request headers with `proxy_set_header`:

| Header | Set to | Why the backend needs it |
|---|---|---|
| `Host` | `$host` | The site name the client asked for. NGINX's default is `$proxy_host` (here `orders_api`), which breaks virtual hosting, redirects and absolute links built by the app |
| `X-Real-IP` | `$remote_addr` | The address of the TCP client NGINX saw: one value, easy to log |
| `X-Forwarded-For` | `$proxy_add_x_forwarded_for` | A comma-separated list of every hop. The variable takes the incoming header, if any, and appends `$remote_addr` |
| `X-Forwarded-Proto` | `$scheme` | `https` or `http`: whether the client used TLS. Without it, an app behind a TLS-terminating proxy thinks every request is plain HTTP and may build `http://` redirects |

`X-Forwarded-For` deserves care. Anything a client sends can be forged, so the leftmost entries are claims, not facts. Only the entries appended by proxies **you** run are trustworthy. If a request passes through two of your proxies (for example a cloud load balancer, then NGINX), configure NGINX's `realip` module (`set_real_ip_from <the load balancer's range>; real_ip_header X-Forwarded-For; real_ip_recursive on;`) so that `$remote_addr` becomes the true client address before you log or rate-limit on it. A standard header, `Forwarded` (RFC 7239), carries the same information in one structured field, but `X-Forwarded-*` remains far more common.

At layer 4 there are no headers to add. There, the **PROXY protocol** (C04-L18) prepends a short line with the client address to the TCP stream; NGINX can send it to backends (`proxy_protocol on;` in its `stream` module) and accept it (`listen 443 ssl proxy_protocol;`).

### 4.8 TLS termination, redirecting to HTTPS and HTTP/2

**TLS termination** means the client's TLS session ends at the proxy: NGINX holds the certificate and private key, decrypts each request, and talks to the backends over the private network, either in plain HTTP (simple, common inside one host or a trusted network) or by opening a new TLS connection to them (**re-encryption**, `proxy_pass https://...` with `proxy_ssl_verify on;` and a trusted CA), which zero-trust designs require. The alternative, **passthrough**, forwards encrypted bytes untouched at layer 4 so that the backend terminates TLS; the proxy can then see nothing of the HTTP request.

The minimum TLS server block needs `listen 443 ssl;`, `ssl_certificate` (the server certificate followed by any intermediate certificates, the **full chain**: a missing intermediate is the classic "works in my browser, fails in curl" fault from C04-L15) and `ssl_certificate_key`. Restricting `ssl_protocols` to `TLSv1.2 TLSv1.3` keeps the retired TLS 1.0 and 1.1 off.

A **redirect server** on port 80 answers every plain request with `return 301 https://$host$request_uri;`. `301 Moved Permanently` tells browsers and search engines to use HTTPS from now on. For APIs, consider `308`, which, unlike 301, forbids clients to change a POST into a GET when following the redirect. Once HTTPS works everywhere, sites add the **HSTS** header (`add_header Strict-Transport-Security "max-age=31536000" always;`) so that browsers never try plain HTTP again; add it only when you are sure, because browsers remember it for the whole `max-age`.

**HTTP/2** on the client side is switched on with `http2 on;` in the server block. Browsers use HTTP/2 only over TLS, and the choice is made during the handshake by **ALPN** (application-layer protocol negotiation, C04-L15). NGINX still talks HTTP/1.1 to the backends; the two sides of a proxy can use different protocol versions. HTTP/3 (over QUIC, UDP port 443) is available in NGINX through `listen 443 quic;` but needs a build with QUIC support and is outside this lab.

**What changed: the `http2` parameter.** Before NGINX 1.25.1, HTTP/2 was enabled with `listen 443 ssl http2;`. That form still works but now logs a deprecation warning; current versions use the separate `http2 on;` directive. Expect both in older guides.

### 4.9 Timeouts and buffering

Three timeouts govern the upstream side. All default to 60 seconds:

| Directive | Measures | When exceeded |
|---|---|---|
| `proxy_connect_timeout` | Establishing the TCP connection to the backend | Treated as a failure, the next server is tried; if none works the client gets **504** (or 502 if the connection was refused) |
| `proxy_send_timeout` | The gap between two successive writes of the request to the backend | Connection closed |
| `proxy_read_timeout` | The gap between two successive reads from the backend, **not** the whole response time | Client gets **504 Gateway Time-out** |

Set them deliberately. A 60-second connect timeout means a dead backend can stall a customer for a minute before the retry; between containers on one host, 1-2 seconds is plenty. A report endpoint that computes for 90 seconds before sending its first byte needs a longer `proxy_read_timeout` in its own location, not globally. On the client side, `client_max_body_size` (default 1 MB) rejects larger request bodies with **413**, which bites the first time someone uploads a menu photo.

**Buffering.** With `proxy_buffering on` (the default), NGINX reads the backend's response as fast as the backend can send it, into memory buffers (`proxy_buffers`, `proxy_buffer_size`) and, if those fill, into a temporary file, then feeds it to the client at the client's pace. A replica is freed in milliseconds even if the customer is on a slow phone connection: NGINX, with its cheap event-driven connections, does the waiting. Turn buffering **off** (`proxy_buffering off;` in one location) for responses that must stream as they are produced, such as server-sent events or a long export the user should see arriving. Request bodies are buffered in the same way by default (`proxy_request_buffering`).

### 4.10 WebSocket upgrade headers

A **WebSocket** starts as an HTTP/1.1 request carrying `Upgrade: websocket` and `Connection: Upgrade`; the server replies `101 Switching Protocols`, and the same TCP connection then carries two-way messages for as long as both sides like. `Upgrade` and `Connection` are **hop-by-hop** headers: by the HTTP rules a proxy must not forward them, so NGINX drops them unless told otherwise. A WebSocket location therefore needs:

```nginx
map $http_upgrade $connection_upgrade {    # http context
    default upgrade;
    ''      close;
}
    location /api/live/ {                   # inside the server block
        proxy_pass http://orders_api;
        proxy_http_version 1.1;
        proxy_set_header Upgrade    $http_upgrade;
        proxy_set_header Connection $connection_upgrade;
        proxy_read_timeout 1h;              # an idle socket is not a dead backend
    }
```

Because this location sets its own `proxy_set_header` lines, it must repeat `Host` and the `X-Forwarded-*` headers too (the inheritance rule from section 4.3). Brewbase plans live order-status updates; when they arrive, this is the location they need.

### 4.11 Rate limiting with `limit_req`

`limit_req` implements the **leaky bucket** idea: requests for each key (usually the client address) may arrive at most at a fixed rate; a bucket of size `burst` absorbs short spikes; anything beyond is rejected.

```nginx
limit_req_zone $binary_remote_addr zone=orders_write:10m rate=2r/s;   # http context
...
location = /api/orders {
    limit_req zone=orders_write burst=5 nodelay;
    limit_req_status 429;
    proxy_pass http://orders_api/orders;
}
```

- `limit_req_zone` defines the key, a shared-memory zone to count in (1 MB holds roughly 16,000 IPv4 states, so 10 MB is ample) and the rate (`r/s` or `r/m`). `$binary_remote_addr` is the client address in compact binary form.
- `limit_req` applies the zone. Without `burst`, a second request within the same half second is rejected. `burst=5` lets up to 5 excess requests wait; `nodelay` serves those 5 immediately instead of spacing them out, and their slots then refill at the configured rate.
- Rejected requests get **503** by default; `limit_req_status 429;` returns the more honest `429 Too Many Requests`.
- Requests whose key is empty are not counted. A `map` from `$request_method` that yields `$binary_remote_addr` for POST and `""` for everything else therefore limits only order creation.
- `limit_req_dry_run on;` logs what would be rejected without rejecting anything: the safe way to choose a rate on a live site. `limit_conn` is the sibling that limits concurrent connections instead of rate.

Rate limiting at the proxy protects backends from accidents and simple abuse. It is not a substitute for capacity planning (C22) or a dedicated DDoS service at the edge (C04-L21).

### 4.12 What changed: NGINX is not ingress-nginx

In Kubernetes, an **Ingress** object describes HTTP routing into a cluster, and an **ingress controller** is the program that implements it. For years the most common controller was the community project **ingress-nginx** (`kubernetes/ingress-nginx`), which generated NGINX configuration from Ingress objects. Its retirement was announced in November 2025; maintenance ended in March 2026 and the repository was archived on 2026-03-24, so it receives no security fixes (DEP-04 in our deprecation register).

What did **not** change:

- **NGINX itself**, the web server and proxy in this lesson, is actively developed and unaffected.
- The separate **NGINX Ingress Controller** from F5/NGINX is a different product with a confusingly similar name; check which one a guide means.
- The Kubernetes **Ingress API** is frozen, not removed.

New Kubernetes work uses the **Gateway API** with a maintained implementation, taught in C15. If you meet a tutorial that runs `helm install ingress-nginx`, treat it as outdated. Everything you learn here about upstreams, headers, TLS and timeouts transfers directly: every Gateway implementation exposes the same ideas.

### Key terms

| Term | What it means | Often confused with |
|---|---|---|
| Reverse proxy | Server-side intermediary that accepts client requests and forwards them to backends | Forward proxy (client-side, configured by clients) |
| Upstream | NGINX's word for a backend server, or a named group of them | "Upstream" in Git (a remote repository) |
| Master / worker process | NGINX's control process and its request-handling, event-driven processes | Threads (workers are processes) |
| Context | A block directive and its contents: `http`, `server`, `location`, `upstream` | A file: one file can hold several contexts |
| `server_name` | Host names a server block answers for, compared with SNI and the `Host` header | `listen` (address and port) |
| Graceful reload | New workers start with the new configuration; old ones finish in-flight requests | Restart (drops connections) |
| Passive health check | Marking a backend failed from errors seen on real requests | Active health check (proxy sends its own probes) |
| `X-Forwarded-For` | Header listing the client and each proxy hop, comma-separated | `X-Real-IP` (one address set by the nearest proxy) |
| TLS termination | Decrypting at the proxy and forwarding to backends | TLS passthrough (proxy forwards encrypted bytes) |
| ALPN | TLS extension in which client and server agree on HTTP/2 or HTTP/1.1 | SNI (which host name the client wants) |
| Proxy buffering | NGINX reading the whole backend response before feeding a slow client | Caching (keeping responses for future requests, C04-L21) |
| `limit_req` | Rate limiting per key with a burst allowance (leaky bucket) | `limit_conn` (concurrent connections) |
| ingress-nginx | Retired community Kubernetes ingress controller built on NGINX | NGINX (the server) and F5's NGINX Ingress Controller |

## 5. Architecture and working principles

```mermaid
%% C04-D21 Brewbase behind an NGINX reverse proxy
flowchart LR
    C["Customer browser or curl<br/>shop.brewbase.test"]
    subgraph EDGE["Public side"]
      P80["NGINX :80<br/>return 301 to HTTPS"]
      P443["NGINX :443<br/>TLS termination, HTTP/2<br/>access log, limit_req"]
    end
    subgraph PRIV["Private network (Docker bridge)"]
      WEB["location /<br/>static web files<br/>/usr/share/nginx/html"]
      UP{{"upstream orders_api<br/>round robin, max_fails,<br/>keepalive"}}
      O1["orders-1 :3000"]
      O2["orders-2 :3000"]
      O3["orders-3 :3000"]
    end
    C -- "1 HTTP" --> P80
    P80 -. "2 301 Location: https://..." .-> C
    C -- "3 HTTPS (TLS 1.3, h2)" --> P443
    P443 -- "4a GET /" --> WEB
    P443 -- "4b /api/* plus Host,<br/>X-Real-IP, X-Forwarded-For,<br/>X-Forwarded-Proto" --> UP
    UP -- "5 plain HTTP/1.1" --> O1
    UP --> O2
    UP --> O3
```

*Figure C04-D21: Brewbase behind an NGINX reverse proxy, as built in the lab.*

1. A customer types `shop.brewbase.test`; the browser connects to port 80 and sends a plain HTTP request.
2. The port-80 server block answers only with `301` and a `Location` pointing at the HTTPS URL.
3. The browser opens a TLS connection to port 443. NGINX picks the server block by SNI, presents the certificate, and ALPN settles on HTTP/2.
4. NGINX picks a location by path. (a) For `/` and other static paths it reads files from its own disk. (b) For `/api/...` it applies `limit_req` if the location has one, then hands the request to the `orders_api` upstream group, adding the four forwarding headers.
5. The upstream group picks a replica (round robin, skipping any marked failed) and sends the request over a reused HTTP/1.1 connection on the private network. The answer travels back the same way, is buffered by NGINX, re-encrypted for the client, and logged with the replica's address and timings.

*Alt text: Customers reach one NGINX proxy over HTTPS. NGINX redirects plain HTTP, terminates TLS, serves the static web files itself and forwards /api/ requests with client headers to a pool of three orders-api replicas over plain HTTP on a private network.*

**The life of one proxied request.** Following one `GET /api/menu` through NGINX's internal steps helps when you read logs:

| Step | What NGINX does | Where it can fail, and what the client sees |
|---|---|---|
| Accept | A worker accepts the TCP connection | `worker_connections` exhausted: connection refused or reset |
| TLS handshake | SNI picks the certificate; ALPN picks h2 | Bad certificate: the client aborts, NGINX logs at `info` |
| Parse | Read the request line and headers | Malformed or oversized headers: 400 (414 for an over-long URI) |
| Find server, find location | `server_name`, then the location rules | No matching location: 404 from NGINX itself |
| Limits | `limit_req`, `client_max_body_size` | 429 (as configured) or 413 |
| Choose upstream server | Algorithm, skipping failed servers | No server available: 502 |
| Connect, send, read | Within the three timeouts | Refused: 502; timed out: 504; retried on the next server if allowed |
| Respond and log | Buffer, send to client, write the access-log line | Client gone early: status 499 in the log (NGINX's own code) |

Two consequences matter in daily work. First, a status code alone does not tell you who produced it: a 404 might come from NGINX (no location) or from the backend (no route), and a 502 is always NGINX reporting that it could not get a usable answer. The access log's `$upstream_status` separates them. Second, the proxy is a single front door. One NGINX is a single point of failure; production pairs two with a floating address (C04-L18 explained VRRP; C24 builds it) or uses a cloud load balancer in front.

## 6. Real-world engineering examples

These are illustrative scenarios of the kind operations teams report, not accounts of particular companies.

**Every customer is in the data centre.** A shop's fraud rule blocks an address after ten failed card payments. After moving the payment API behind a new proxy, the rule blocks *everyone* within minutes: every request appears to come from the proxy's address. The proxy forwarded no client headers, and the application read the TCP peer address. The fix has two halves: the proxy sets `X-Real-IP` and `X-Forwarded-For`, and the application is configured to trust those headers only when the connection comes from the proxy's address.

**The monthly report that always fails at one minute.** A finance export runs for 70-90 seconds before the backend writes its first byte. Users get `504 Gateway Time-out` at exactly 60 seconds, while the backend logs success a little later. The default `proxy_read_timeout` is 60 seconds. Raising it globally would let every stuck request hold a connection for longer, so the team gives only `location /api/reports/` a 120-second read timeout and later changes the export to run as a background job with a download link.

**Deploys that drop orders.** A team applies configuration changes with `systemctl restart nginx`. Each change cuts a few hundred in-flight requests, and the till app shows "order failed" for some of them. Switching to `nginx -t && systemctl reload nginx` (or `nginx -s reload` in a container) makes the same changes invisible to customers.

**A live dashboard that updates in bursts.** Server-sent events from an order board arrive in clumps every few seconds instead of one by one. NGINX is buffering the stream until a buffer fills. `proxy_buffering off;` in that one location (or the response header `X-Accel-Buffering: no` from the application) makes events flow immediately.

**A Kubernetes migration plan built on a retired controller.** A platform team's 2026 migration document installs ingress-nginx because an older tutorial did. A reviewer flags DEP-04; the plan switches to a Gateway API implementation (C15), while the team keeps NGINX on its standalone VMs, where nothing has changed.

## 7. Technical demonstration

A two-container experiment on `ubu1` shows the process model, the trailing-slash rule, a read timeout and a failed configuration test. It uses the lab's stand-in API. **These commands were not run while writing this lesson** (no Docker host was available); the outputs show what the configuration is designed to produce, and container addresses and timings will differ.

```bash
# Ubuntu 24.04 (ubu1), Docker Engine; LAB is the C04-LAB19 folder in your copy of the repository
LAB=~/devops/28_Curriculum_Development/02_Courses/04_Networking/labs/LAB19_Put_NGINX_In_Front_Of_Three_Orders_API_Replicas
mkdir -p ~/l19-demo/conf.d && cd ~/l19-demo
cp "$LAB/files/orders-api/orders_api.py" .
cat > conf.d/demo.conf <<'EOF'
server {
    listen 80;
    location /keep/  { proxy_pass http://demo-api:3000; }                           # no URI part
    location /strip/ { proxy_pass http://demo-api:3000/; }                          # URI "/"
    location /short/ { proxy_pass http://demo-api:3000/; proxy_read_timeout 2s; }   # impatient
}
EOF
docker network create l19-demo
docker run -d --name demo-api --network l19-demo -e INSTANCE=demo-api \
       -v "$PWD":/app:ro python:3.12-slim python -u /app/orders_api.py
docker run -d --name demo-nginx --network l19-demo -p 8090:80 \
       -v "$PWD/conf.d":/etc/nginx/conf.d:ro nginx:1.28-alpine
docker exec demo-nginx ps -o pid,user,args
```

```text
PID   USER     COMMAND
    1 root     nginx: master process nginx -g daemon off;
   30 nginx    nginx: worker process
   31 nginx    nginx: worker process
```

One master running as root and one worker per CPU (two on a 2-vCPU VM), running as `nginx`.

```bash
curl -s localhost:8090/keep/whoami; echo
curl -s localhost:8090/strip/whoami; echo
curl -s -o /dev/null -w '%{http_code} after %{time_total}s\n' 'localhost:8090/short/slow?ms=5000'
docker logs --tail 1 demo-nginx
```

```text
{"error": "no such path", "path": "/keep/whoami", "instance": "demo-api"}
{"instance": "demo-api", "peer": "172.21.0.3", "host": "demo-api:3000", "x_real_ip": "", "x_forwarded_for": "", "x_forwarded_proto": ""}
504 after 2.004s
2026/11/12 11:02:41 [error] 31#31: *3 upstream timed out (110: Connection timed out) while reading response header from upstream, client: 172.21.0.1, server: , request: "GET /short/slow?ms=5000 HTTP/1.1", upstream: "http://172.21.0.2:3000/slow?ms=5000", host: "localhost:8090"
```

**What to notice:**
- `/keep/` forwarded the path unchanged and the API had no `/keep/whoami` route; `/strip/` replaced the prefix and reached `/whoami`.
- Without `proxy_set_header`, the API received `Host: demo-api:3000` (NGINX's default `$proxy_host`) and no client headers at all.
- The slow request ended with 504 after the 2-second read timeout, and the error log names the phase ("reading response header"), the client and the upstream.

Now break the configuration on purpose and watch the safety net:

```bash
sed -i 's|listen 80;|listen 80;\n    limit_req_zone $binary_remote_addr zone=x:1m rate=1r/s;|' conf.d/demo.conf
docker exec demo-nginx nginx -t
docker exec demo-nginx nginx -s reload
curl -s -o /dev/null -w '%{http_code}\n' localhost:8090/strip/healthz
```

```text
nginx: [emerg] "limit_req_zone" directive is not allowed here in /etc/nginx/conf.d/demo.conf:3
nginx: configuration file /etc/nginx/nginx.conf test failed
nginx: [emerg] "limit_req_zone" directive is not allowed here in /etc/nginx/conf.d/demo.conf:3
200
```

The reload was refused (the `nginx -s reload` command parses the file before signalling the master, and a running master would also reject it), the old workers kept serving, and the site still answers 200. Remove the demonstration afterwards:

```bash
docker rm -f demo-nginx demo-api && docker network rm l19-demo && rm -rf ~/l19-demo
```

**Common errors:** `docker: Error response from daemon: ... port is already allocated` means something already uses port 8090; pick another. `host not found in upstream "demo-api:3000"` means NGINX started before the API container existed or on a different network; start the API first, on the same `--network`.

## 8. Hands-on lab

The full lab is in [`../labs/LAB19_Put_NGINX_In_Front_Of_Three_Orders_API_Replicas/README.md`](../labs/LAB19_Put_NGINX_In_Front_Of_Three_Orders_API_Replicas/README.md). Summary:

- **Objective:** put NGINX in front of three orders-api replicas and the web front end with TLS, path-based routing and round-robin balancing; stop a replica and show requests still succeed; read the client address the API logs.
- **Environment and cost:** `ubu1` with Docker Engine and Compose v2; free; about 75 minutes. `setup.sh` creates the starting state (plain HTTP, one replica), a lab CA and a certificate for `shop.brewbase.test`.
- **You will:** add an upstream group, the forwarding headers, a redirect server, a TLS server with HTTP/2, explicit timeouts, and a rate limit on order creation; then kill a replica and read the retry in the access log.
- **Validation:** `files/load.sh` shows how requests were distributed; `check.sh` verifies the redirect, certificate trust, HTTP/2, distribution, headers, rate limiting, failover and timeouts, printing `PASS`/`FAIL` lines.

## 9. Common mistakes and troubleshooting

| Symptom | Likely cause | Fix |
|---|---|---|
| Backend logs the proxy's IP for every request | No `X-Real-IP`/`X-Forwarded-For`, or the app reads the TCP peer | Set the headers in NGINX; configure the app to trust them from the proxy only |
| App builds `http://` links or redirect loops after enabling HTTPS | `X-Forwarded-Proto` missing, so the app thinks the request was plain HTTP | `proxy_set_header X-Forwarded-Proto $scheme;` and enable "trust proxy" in the app framework |
| Headers set in the server block are missing in one location | That location has its own `proxy_set_header`, which cancels inheritance | Repeat all headers there, or keep them only at server level |
| 404 from the backend with the `/api` prefix still in the path | `proxy_pass` without a URI part | Add the trailing `/` (or the intended path) to `proxy_pass` |
| 502 Bad Gateway | Backend refused the connection, closed it early, or every server is marked failed | Error log `connect() failed (111...)`; check the port and that backends are running |
| 504 Gateway Time-out at exactly 60 s | Default `proxy_read_timeout` | Raise it only for the slow location, or make the work asynchronous |
| 413 Request Entity Too Large on uploads | `client_max_body_size` default 1 MB | Raise it in the location that accepts uploads |
| Change "has no effect" | File edited but not reloaded; reload rejected by a test failure you did not read | Always run `nginx -t` and read it; check `nginx -T` for what is loaded |
| Requests keep going to a replaced container's old address | NGINX resolved the name at load time | Reload after replacing containers, or use `resolve` with a `resolver` |
| WebSocket connects then fails, or gets 400 | `Upgrade`/`Connection` not forwarded, or HTTP/1.0 upstream | The four WebSocket lines in section 4.10 |
| `[warn] the "listen ... http2" directive is deprecated` | Old syntax | Replace with `http2 on;` |

## 10. Best practices

- **Edit, test, reload** every time; never restart a production proxy to apply configuration.
- **Keep proxy headers in one place** (server level or an included snippet) and set all four: `Host`, `X-Real-IP`, `X-Forwarded-For`, `X-Forwarded-Proto`.
- **Trust forwarded headers only from known proxies** (`set_real_ip_from`), and log the address you trust.
- **Set timeouts on purpose**: short connect timeouts inside a data centre, read timeouts per endpoint based on its real behaviour.
- **Log the upstream**: `$upstream_addr`, `$upstream_status`, `$request_time` and `$upstream_response_time` turn "the site is slow" into "replica 3 is slow".
- **Use `zone` in upstream groups** so all workers share health and balancing state.
- **Rate-limit expensive or abusable endpoints** with `429`, starting in `limit_req_dry_run` mode to learn real traffic.
- **Terminate TLS with a full chain and modern protocols only**, redirect HTTP to HTTPS, and add HSTS once HTTPS is solid.
- **Keep the configuration in Git** and test it in CI with `nginx -t` in a container (C11).
- **Plan for the proxy's own failure**: two instances with a floating address or a managed load balancer in front.

## 11. Knowledge check

**Q1.** Which NGINX configuration block is the correct nesting order from outermost to innermost?

a) `location` → `server` → `http`
b) `server` → `http` → `location`
c) `http` → `server` → `location` *
d) `http` → `location` → `server`

**Q2.** You write `proxy_pass http://backend/;` (trailing slash). The request URI is `/api/v1/orders`. What URI does NGINX forward to the upstream?

a) `/api/v1/orders`
b) `/v1/orders`
c) `/orders`
d) `/` *

**Q3.** Which directive makes health-check state and round-robin counters visible across all NGINX worker processes?

a) `keepalive`
b) `zone` *
c) `state`
d) `least_conn`

**Q4.** What does `nginx -s reload` do that a full service restart does not?

a) Forces all in-flight connections to close immediately
b) Reloads the config and starts new workers while old workers drain gracefully *
c) Re-reads SSL certificates but leaves worker count unchanged
d) Flushes the cache zone and resets rate-limit counters

**Q5.** A client reaches your proxy at `203.0.113.5`. The proxy passes the request upstream. The upstream app reads `X-Forwarded-For`. What value does it see, assuming NGINX is configured with `proxy_set_header X-Forwarded-For $proxy_add_x_forwarded_for`?

a) The proxy's own outbound address
b) `203.0.113.5` appended to any existing XFF header *
c) `127.0.0.1` because NGINX loops back internally
d) The value is not forwarded unless `real_ip_header` is set

**Q6.** You add `limit_req zone=api burst=5 nodelay;` to a `location` block. What does this do?

a) Caps connections at 5 concurrent, dropping extras
b) Accepts the first 5 requests instantly and queues the rest
c) Accepts bursts of up to 5 over the zone's rate; excess requests beyond the burst receive 503 immediately *
d) Logs burst events but takes no action

**Q7.** A client receives `502 Bad Gateway`. Which interpretation is correct?

a) The upstream server accepted the connection but took too long to respond
b) NGINX could not connect to the upstream, or the upstream returned a malformed response *
c) The rate-limit zone is exhausted
d) The SSL handshake with the client failed

**Q8.** What is the purpose of `keepalive 32;` inside an `upstream` block?

a) Limits each upstream server to 32 concurrent connections
b) Sets the upstream connection timeout to 32 seconds
c) Keeps up to 32 idle upstream connections alive per worker, reusing them for subsequent requests *
d) Enables HTTP/2 multiplexing with 32 streams per connection

## 12. Practical assignment

### Goal

Deploy NGINX as a reverse proxy and load balancer in front of three replicas of Brewbase's `orders-api` service. Demonstrate that NGINX distributes traffic, forwards client identity headers, terminates TLS, and enforces a rate limit on order creation.

### Environment

`ubu1` with Docker Engine and Compose v2 installed. The lab directory is `~/nginx-lb-lab/`.

### Steps

1. **Create the backend service.** Write a minimal Python/Flask `orders-api` that responds to `GET /orders` and `POST /orders` and returns its hostname so you can tell replicas apart.

2. **Write a Docker Compose file** that starts three replicas (`orders-api-1`, `orders-api-2`, `orders-api-3`) and an NGINX container on a shared bridge network.

3. **Configure round-robin load balancing.** Create `nginx.conf` with an `upstream orders_backend` block containing the three replica addresses. Confirm requests cycle through all three replicas using `curl -s http://localhost/orders | grep hostname`.

4. **Add forwarding headers.** Set `proxy_set_header Host`, `X-Real-IP`, `X-Forwarded-For`, and `X-Forwarded-Proto` in the proxy location.

5. **Terminate TLS.** Generate a self-signed certificate with `openssl req -x509` for `brewbase.test`. Add a second `server` block listening on port 443 with `ssl_certificate` and `ssl_certificate_key`. Add an HTTP-to-HTTPS redirect in the port 80 block.

6. **Rate-limit POST /orders.** Define `limit_req_zone $binary_remote_addr zone=orders:10m rate=10r/m;`. Apply `limit_req zone=orders burst=2 nodelay;` to `location = /orders` for POST requests (use `limit_except GET` or a separate location).

7. **Run `check.sh`** from the LAB19 directory. All items must print `PASS`.

### Acceptance criteria

- `check.sh` prints `PASS` for every check item with no `FAIL` lines.
- `curl -k https://brewbase.test/orders` returns HTTP 200 with a hostname field cycling across the three replicas on successive calls.
- Sending 15 POST requests in quick succession results in some `429 Too Many Requests` responses.
- NGINX access log entries include `$upstream_addr` values for all three replicas.

## 13. Lesson summary

NGINX is configured in a hierarchy of contexts: `http` holds global HTTP settings, `server` blocks define virtual hosts, and `location` blocks route individual request paths. The `proxy_pass` directive is the core of reverse-proxy behaviour; a trailing slash strips the matched prefix before forwarding, while no trailing slash forwards the original URI unchanged.

Upstream groups declared with `upstream` let NGINX balance load across multiple backend addresses. Adding a `zone` directive makes worker-shared state available so health information and balancing counters are consistent across all workers. The `least_conn` and `ip_hash` directives change the balancing policy from the default round-robin.

Proxy header directives—`proxy_set_header Host`, `X-Real-IP`, `X-Forwarded-For`, and `X-Forwarded-Proto`—pass the client's identity and original request details to the backend. Without them, the backend sees only the proxy's internal address.

TLS termination at the proxy decouples certificate management from application code. NGINX handles the TLS handshake with the client and can relay the request over plain HTTP or mutual-TLS internally. Enabling `http2 on;` requires HTTPS.

Rate limiting with `limit_req_zone` and `limit_req` protects upstream services from abuse. Zones stored in shared memory track request counts across workers.

The edit-test-reload cycle—edit `nginx.conf`, run `nginx -t`, then `nginx -s reload`—applies changes without dropping in-flight connections. Logging upstream variables (`$upstream_addr`, `$upstream_response_time`) makes performance diagnosis straightforward.

## 14. Further learning

- **NGINX official documentation** — https://nginx.org/en/docs/ — the authoritative reference for every directive used in this lesson.
- **Mozilla SSL Configuration Generator** — https://ssl-config.mozilla.org/ — generates tested `nginx.conf` TLS stanzas for modern, intermediate, and old compatibility profiles.
- **NGINX Cookbook, 2nd edition** (O'Reilly, 2022) — practical recipes for load balancing, security, media streaming, and high-availability deployments.
- **NGINX blog: rate limiting** — https://www.nginx.com/blog/rate-limiting-nginx/ — explains burst, nodelay, and two-stage rate limiting with worked examples.
