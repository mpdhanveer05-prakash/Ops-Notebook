# L19 Knowledge Check — Answers

## C04-L19 · NGINX as a reverse proxy and load balancer

---

**Q1. Correct answer: c) `http` → `server` → `location`**

NGINX configuration follows a strict hierarchy. The `http` context is the outermost HTTP-layer block; it contains one or more `server` blocks that define virtual hosts (distinguished by `listen` port and `server_name`); each `server` block contains `location` blocks that match request URIs. Directives at an outer context are inherited by inner contexts unless overridden.

---

**Q2. Correct answer: d) `/`**

When `proxy_pass` includes a URI (even just a trailing slash), NGINX replaces the part of the request URI matched by the `location` with the URI in `proxy_pass`. For `location /api/` and `proxy_pass http://backend/;`, the prefix `/api/` is stripped and the remainder is appended to `/`. A request to `/api/v1/orders` becomes `/v1/orders`. For `location /` and `proxy_pass http://backend/;`, the entire URI `/api/v1/orders` is replaced by `/`.

---

**Q3. Correct answer: b) `zone`**

The `zone name size;` directive inside an `upstream` block allocates a named shared-memory zone. All NGINX worker processes read and write this shared memory, so health state (a failed backend is marked down for all workers) and balancing counters (round-robin position) are consistent. Without `zone`, each worker maintains independent state and can send requests to a backend that another worker has already marked unhealthy.

---

**Q4. Correct answer: b) Reloads the config and starts new workers while old workers drain gracefully**

`nginx -s reload` sends a `HUP` signal to the master process. The master re-reads and validates the configuration, spawns new worker processes using the new config, and signals the old workers to stop accepting new connections. Old workers finish serving their current requests before exiting — no connections are dropped. A full restart closes all listening sockets immediately, dropping in-flight connections.

---

**Q5. Correct answer: b) `203.0.113.5` appended to any existing XFF header**

`$proxy_add_x_forwarded_for` is a built-in NGINX variable that evaluates to the existing `X-Forwarded-For` request header (if any) with the client's IP address (`$remote_addr`) appended. Because the client reaches NGINX directly with IP `203.0.113.5` and there is no prior XFF header, the upstream sees `X-Forwarded-For: 203.0.113.5`. If the request had already passed through another proxy that set `X-Forwarded-For: 192.0.2.1`, the upstream would see `X-Forwarded-For: 192.0.2.1, 203.0.113.5`.

---

**Q6. Correct answer: c) Accepts bursts of up to 5 over the zone's rate; excess requests beyond the burst receive 503 immediately**

`burst=5` allows up to 5 requests to be queued above the zone's base rate. `nodelay` means those burst slots are consumed immediately rather than being metered out at the zone's rate — requests in the burst window are served right away. Any request that arrives when both the base rate and all burst slots are exhausted receives `503 Service Unavailable` (or `429` if `limit_req_status 429` is set). Without `nodelay`, burst requests are queued and delayed.

---

**Q7. Correct answer: b) NGINX could not connect to the upstream, or the upstream returned a malformed response**

`502 Bad Gateway` means the proxy received an invalid response from the upstream — including connection refused, connection reset, or a response that does not conform to HTTP. `504 Gateway Timeout` (the distracting alternative) means the upstream accepted the connection but did not respond within `proxy_read_timeout`. A `502` points to upstream availability or crash; a `504` points to upstream slowness.

---

**Q8. Correct answer: c) Keeps up to 32 idle upstream connections alive per worker, reusing them for subsequent requests**

`keepalive 32;` sets the maximum number of idle keepalive connections to upstream servers that each NGINX worker process caches. When a request finishes, the connection is returned to the pool rather than closed, so the next request to the same upstream reuses the existing TCP connection. This eliminates the TCP three-way handshake and (for HTTPS upstreams) the TLS handshake for cached connections, reducing latency and upstream connection overhead.
