---
id: C04-L18
title: "Load balancing concepts"
course: C04
module: C04-M6
type: concept
level: intermediate
duration: 90
lab_id: null
status: draft
last_reviewed: 2026-11-18
validated_on: null
---

# Load balancing concepts

## 1. Lesson introduction

The Brewbase morning rush hits at 08:00. Five thousand customers open the app simultaneously and place orders. The orders-api can handle about two thousand requests per second on a single instance. With five thousand arriving at once, one server is not enough.

The engineering team has three options:
1. **Vertical scaling:** buy a bigger server. Fast to implement, but has limits and creates a single point of failure.
2. **Horizontal scaling:** run multiple identical servers. More resilient, but now there is a problem: when a customer's browser connects to `api.brewbase.com`, which server does it reach?
3. **A load balancer** sits in front of multiple servers and distributes incoming connections among them. The customer's browser connects to the load balancer; the load balancer picks a server and forwards the connection. The servers are hidden behind one address.

A load balancer solves more than capacity. It also:
- **Removes single points of failure:** if one server crashes, the load balancer stops sending traffic to it.
- **Enables zero-downtime deployments:** you can update servers one at a time (rolling deploys) while the load balancer keeps traffic flowing to the healthy ones.
- **Terminates TLS:** one certificate, managed in one place, instead of one on every backend server.
- **Routes traffic by content:** send `/api/*` to the API cluster and `/static/*` to the CDN or static file servers.

This lesson explains what load balancers are, how the main algorithms work, what the difference between layer 4 and layer 7 load balancing is, and how health checks keep unhealthy servers out of rotation.

## 2. Prerequisites

- **C04-L11 TCP and UDP:** connections, ports and what happens during a TCP handshake.
- **C04-L14 HTTP from request line to HTTP/3:** HTTP methods, headers and status codes.
- **C04-L15 TLS, certificates and HTTPS:** TLS termination and what a TLS handshake costs.
- **C04-L07 Routing and the path a packet takes:** how packets reach their destination.

## 3. Learning objectives

After this lesson you will be able to:

1. **Explain** what a load balancer does and why horizontal scaling needs one.
2. **Describe** the three most common load-balancing algorithms (round-robin, least-connections, IP hash) and when to use each.
3. **Distinguish** between layer 4 and layer 7 load balancing and list the capabilities each layer adds.
4. **Explain** how health checks work and what happens when a backend fails.
5. **Define** session persistence (sticky sessions) and explain the trade-off it introduces.
6. **Explain** active-passive and active-active high-availability configurations for load balancers themselves.

## 4. Conceptual explanation

### 4.1 What a load balancer is

A load balancer is a network service that accepts incoming connections on a **virtual IP (VIP)** or hostname, selects a backend server from a pool, and forwards the connection to it. From the client's perspective, there is one endpoint. From the server's perspective, the load balancer is a client.

The load balancer maintains a **pool** of backend servers (also called upstream servers or members). It monitors their health and distributes new connections among the healthy ones.

### 4.2 Load-balancing algorithms

**Round-robin:**
Connections are distributed evenly in sequence: server 1, server 2, server 3, server 1, ... This is the simplest algorithm and works well when all requests take roughly the same amount of time.

Limitation: if some requests are slow (e.g., a report query), a server can accumulate a backlog even though it is "getting its turn." The load balancer does not know how busy the server actually is.

**Weighted round-robin:**
Like round-robin, but each server gets a weight. A server with weight 3 gets 3× as many connections as one with weight 1. Useful when servers have different capacities.

**Least connections:**
The load balancer tracks the number of active connections to each server and always sends the next connection to the server with the fewest. This handles variable-duration requests better than round-robin.

Limitation: requires the load balancer to track connection state, which adds complexity.

**IP hash (or consistent hash):**
The client's IP address (or some other attribute) is hashed, and the result determines which server receives the connection. The same client always reaches the same server as long as the pool size is unchanged. Used for session affinity without cookies.

Limitation: if the pool changes size (a server is added or removed), most clients remap to different servers, which can disrupt sessions.

**Least response time:**
Routes to the server with both the fewest connections and the lowest average response time. Used in high-performance setups; requires telemetry from backends.

**Random:**
Selects a backend at random. Surprisingly effective at scale (the random approach is used in some Nginx Plus and Envoy configurations).

### 4.3 Layer 4 vs layer 7 load balancing

This is the most important distinction to understand.

**Layer 4 (transport-layer) load balancing:**
The load balancer works at the TCP/UDP level. It sees the destination IP and port, selects a backend, and forwards the TCP stream. It does *not* read the HTTP headers, URLs or cookies — it cannot, because TLS has not been terminated.

Properties:
- Very fast — no need to parse application-layer data.
- Transparent — the backend server receives the actual client IP (with PROXY protocol or IP transparency).
- Cannot make routing decisions based on URL path, HTTP headers or cookies.
- Cannot terminate TLS (the backend must handle it).

**Layer 7 (application-layer) load balancing:**
The load balancer terminates the TCP connection (and optionally TLS), reads the full HTTP request, and then opens a new connection to the backend. This is a **proxy**, not a simple forwarder.

Properties:
- Can route based on URL path, Host header, cookies, JWT claims — any part of the request.
- Can terminate TLS centrally.
- Can rewrite URLs, add headers, inject authentication.
- Can return cached responses without forwarding to the backend.
- More CPU-intensive per connection.
- The backend sees the load balancer's IP, not the client's (unless `X-Forwarded-For` or `PROXY protocol` is used).

| Feature | L4 | L7 |
|---------|----|----|
| Works with any TCP/UDP protocol | Yes | No (HTTP only unless extensible) |
| TLS termination | No | Yes |
| URL-based routing | No | Yes |
| Cookie-based session affinity | No | Yes |
| Header injection | No | Yes |
| Client IP visible to backend | Yes (with PROXY proto) | Via X-Forwarded-For |
| Performance overhead | Low | Higher |

### 4.4 Health checks

A health check is a probe the load balancer sends to each backend to determine whether it should receive traffic.

**Passive health checks:** the load balancer watches real traffic. If a backend returns too many errors (e.g., 5xx responses) or times out, it is marked unhealthy and removed from the pool.

**Active health checks:** the load balancer probes each backend at a fixed interval, independent of real traffic. A common pattern is an HTTP GET to `/health` that returns `200 OK` when the server is ready.

**Health check parameters:**
- **Interval:** how often to probe (e.g., every 5 seconds).
- **Timeout:** how long to wait for a response (e.g., 2 seconds).
- **Healthy threshold:** how many consecutive successes before marking a backend healthy.
- **Unhealthy threshold:** how many consecutive failures before removing a backend.

When a backend is removed from the pool, the load balancer either drains it (stops sending new connections but lets existing ones complete) or immediately closes all connections to it.

### 4.5 Session persistence (sticky sessions)

Some applications store state in memory on a specific server (e.g., a shopping cart). If the user's subsequent requests reach a different server, their state is gone.

Session persistence (also called sticky sessions) solves this by ensuring a client always reaches the same backend:
- **Cookie-based:** the load balancer sets a cookie that identifies the backend. On subsequent requests, the load balancer reads the cookie and routes to the same server.
- **IP-hash based:** the client's IP determines the server (see section 4.2).

**Trade-off:** sticky sessions undermine load distribution. If one "sticky" user is making very heavy requests, that server becomes a hotspot. The modern recommendation is to design stateless applications — store session data in a shared store (Redis, Valkey) so any server can handle any request.

### 4.6 Key terms

| Term | Meaning |
|------|---------|
| **Virtual IP (VIP)** | The IP address the load balancer presents to clients; not bound to any single server |
| **Backend / upstream / member** | A server in the pool that handles requests |
| **Connection pool** | Reused connections from the load balancer to backends; avoids the overhead of a new TCP handshake per request |
| **Health check** | A probe used to determine if a backend is ready to receive traffic |
| **Sticky sessions** | Routing subsequent requests from the same client to the same backend |
| **TLS termination** | Decrypting TLS at the load balancer; backends receive plain HTTP |
| **TLS pass-through** | Forwarding encrypted TLS without decrypting it; the backend terminates TLS |
| **Active-passive HA** | Two load balancers; one is active, one is standby and takes over if the active fails |
| **Active-active HA** | Two or more load balancers, all handling traffic simultaneously |
| **ECMP** | Equal-Cost Multi-Path — a routing technique used in L4 load balancers to distribute flows across multiple paths |

### 4.7 High availability for the load balancer itself

The load balancer is a critical component. If it fails, everything behind it fails. High-availability configurations for load balancers:

**Active-passive:** one load balancer handles all traffic. A second is in standby. They share a **Virtual IP (VIP)** using VRRP (Virtual Router Redundancy Protocol). If the active load balancer fails, the standby takes over the VIP. Failover typically completes in 1-2 seconds.

**Active-active:** two or more load balancers handle traffic simultaneously. DNS round-robin or anycast routes clients to both. This provides both high availability and additional capacity.

Cloud managed load balancers (AWS ALB, GCP Load Balancing, Azure Load Balancer) handle their own HA internally — the user sees a single endpoint backed by a fleet of load-balancer nodes.

## 5. Architecture and working principles

```mermaid
%% C04-D20 Layer 4 versus layer 7 load balancing
flowchart TD
    subgraph ALGOS["Load Balancing Algorithms"]
        direction LR
        subgraph RR["Round Robin"]
            LB1([Load Balancer]) -->|"Request 1"| S1A([Server A])
            LB1 -->|"Request 2"| S1B([Server B])
            LB1 -->|"Request 3"| S1C([Server C])
            LB1 -->|"Request 4"| S1A
        end
        subgraph LC["Least Connections"]
            LB2([Load Balancer\nS1:5 conns\nS2:12 conns\nS3:3 conns]) -->|"Next request"| S3A([Server 3\n3 connections])
        end
    end

    subgraph LAYERS["L4 vs L7 Load Balancing"]
        direction LR
        subgraph L4["Layer 4 (Transport)"]
            CL4([Client]) -->|"TCP/UDP by IP+port"| L4LB([L4 Load Balancer])
            L4LB -->|"Forwards TCP stream"| BE1([Backend 1])
            L4LB -->|"Forwards TCP stream"| BE2([Backend 2])
        end
        subgraph L7["Layer 7 (Application)"]
            CL7([Client]) -->|"Full HTTP request"| L7LB([L7 Load Balancer\nterminates TLS\nreads headers])
            L7LB -->|"GET /api → "| API([API servers])
            L7LB -->|"GET /static → "| STAT([Static servers])
        end
    end
```

*Figure C04-D20: Top: round-robin cycles through servers in order; least-connections sends the next request to the server with fewest active connections. Bottom: layer 4 forwards TCP streams without reading them; layer 7 terminates TLS and routes based on URL path.*

**Flow explanation:**
1. **Round-robin:** the load balancer maintains a pointer to the next server in the list and advances it with each new connection. All servers share the connection count equally.
2. **Least-connections:** the load balancer reads the active connection counter for each server and always picks the minimum. Good for long-lived or variable-duration requests.
3. **L4:** the load balancer does a NAT-like operation — it rewrites the destination IP from the VIP to the backend's real IP and forwards the TCP SYN. The TCP stream passes through without inspection.
4. **L7:** the load balancer terminates the TCP (and TLS) connection, reads the HTTP request, makes a routing decision (by URL, Host header, etc.), opens a new connection to the selected backend, and forwards the request. The backend sees a request from the load balancer's IP, not the client's real IP.

## 6. Real-world engineering examples

**Scenario 1 — Brewbase orders-api horizontal scale:**
Three instances of the orders-api run on separate VMs. An NGINX or HAProxy load balancer listens on port 443 with a wildcard certificate. It terminates TLS and routes all `POST /orders` requests in round-robin across the three instances. If one instance fails its health check (`GET /health` returns non-200), it is removed from the pool and the other two absorb its traffic.

**Scenario 2 — Routing by path:**
The Brewbase frontend serves React assets from `/` (static files) and API calls from `/api/`. A single layer 7 load balancer uses path-based routing:
- `^/api/` → API server pool
- `^/` → CDN or static file server pool

This eliminates the need for CORS configuration and simplifies the domain structure.

**Scenario 3 — Zero-downtime deployment:**
The team deploys a new version of the orders-api. They remove server 1 from the load balancer pool (it drains existing connections), deploy the update to server 1, verify it passes the health check, add it back. Repeat for servers 2 and 3. During the entire process, the load balancer continues sending traffic to the remaining healthy servers.

## 7. Technical demonstration

### 7.1 Minimal NGINX upstream block

```nginx
upstream orders_api {
    least_conn;
    server 10.0.1.10:3000;
    server 10.0.1.11:3000;
    server 10.0.1.12:3000;
}

server {
    listen 443 ssl;
    ssl_certificate /etc/ssl/brewbase.crt;
    ssl_certificate_key /etc/ssl/brewbase.key;

    location /api/ {
        proxy_pass http://orders_api;
        proxy_set_header X-Forwarded-For $proxy_add_x_forwarded_for;
        proxy_set_header Host $host;
    }
}
```

This is a layer 7 load balancer: NGINX terminates TLS, reads the HTTP request, and forwards to the upstream pool using the least-connections algorithm.

### 7.2 Minimal HAProxy backend

```haproxy
backend orders_api
    balance roundrobin
    option httpchk GET /health HTTP/1.0
    server api1 10.0.1.10:3000 check
    server api2 10.0.1.11:3000 check
    server api3 10.0.1.12:3000 check
```

`option httpchk` enables HTTP health checks. `check` after each server address activates health checking for that server.

### 7.3 Check the load balancer's view of backends

HAProxy provides a stats page (enable with `stats enable` in a listen block). It shows each backend: its state (UP/DOWN), response time, active sessions and error rate.

NGINX can be monitored via `nginx_status` or the NGINX Plus dashboard. For OSS NGINX, the `nginx -T` command prints the effective configuration.

## 8. Hands-on lab

This lesson (L18) is a concept lesson with no attached lab. The hands-on work is in:
- **C04-L19 (NGINX reverse proxy and load balancer):** configure NGINX as an L7 load balancer.
- **C04-L20 (HAProxy for L4 and L7):** configure HAProxy with health checks and stats.

## 9. Common mistakes and troubleshooting

| Symptom | Cause | Fix |
|---------|-------|-----|
| All traffic goes to one backend | Algorithm not configured; default is round-robin but a previous sticky-session cookie is in effect | Clear cookies; verify the balancing algorithm in config |
| Backend removed despite being healthy | Health check URL wrong or returning unexpected status code | Test the health check URL directly with curl |
| Client IP seen as load balancer IP in logs | L7 proxy does not forward X-Forwarded-For | Add `proxy_set_header X-Forwarded-For $proxy_add_x_forwarded_for` in NGINX or `option forwardfor` in HAProxy |
| Slow connections after a backend fails | Load balancer timeout is too long before marking backend down | Tune health check interval and unhealthy threshold down |
| SSL errors in backend logs | Load balancer does TLS passthrough instead of termination; or backend has no cert | Decide: terminate at LB (L7) or use passthrough (L4) with cert on backends |

## 10. Best practices

1. **Design stateless backends.** Store sessions in Redis/Valkey, not in-process memory. This eliminates the need for sticky sessions and makes horizontal scaling trivial.
2. **Use active health checks.** Do not rely only on passive checks — a backend can appear healthy from the outside but be serving errors.
3. **Define a meaningful `/health` endpoint.** It should check that the application can connect to its database and cache, not just that the HTTP server is running.
4. **Use connection draining.** When removing a backend, let existing connections finish rather than dropping them.
5. **Set connection limits.** Configure `max_conns` per backend to prevent overwhelming a single server.
6. **Monitor the load balancer itself.** Track connection rate, error rate and backend availability; alert on threshold crossings.
7. **Use TLS termination at the load balancer.** One cert to renew, one place to enforce cipher suites, one place to log TLS errors.
8. **Consider layer 7 for HTTP workloads.** The routing flexibility (path-based, header-based) is worth the overhead.

## 11. Knowledge check

1. What is the primary purpose of a load balancer?
   - a) Encrypting traffic between clients and servers
   - b) Caching static assets to reduce origin load
   - c) *Distributing incoming connections across multiple backend servers*
   - d) Translating domain names to IP addresses

2. The least-connections algorithm routes the next request to:
   - a) The server that has processed the fewest requests in total
   - b) *The server with the fewest currently active connections*
   - c) The server with the lowest CPU usage
   - d) A randomly selected server

3. What can a layer 7 load balancer do that a layer 4 load balancer cannot?
   - a) Handle TCP connections
   - b) Distribute connections across multiple servers
   - c) *Read the HTTP URL and route different paths to different backend pools*
   - d) Terminate UDP connections

4. Why might sticky sessions (session persistence) cause problems under load?
   - a) They prevent the load balancer from using HTTPS
   - b) They require extra CPU on the load balancer
   - c) *They pin clients to specific servers, potentially creating hotspots and preventing even distribution*
   - d) They are incompatible with health checks

5. A backend fails its health check. What should a well-configured load balancer do?
   - a) Continue sending new connections to it but flag them as degraded
   - b) Restart the backend process automatically
   - c) *Remove the backend from the pool, let existing connections drain, and distribute new connections among remaining healthy backends*
   - d) Return a 503 to all clients immediately

6. What does "TLS termination at the load balancer" mean?
   - a) The load balancer generates a new TLS certificate for each request
   - b) The load balancer discards the TLS session after one use
   - c) *The load balancer decrypts incoming HTTPS traffic and forwards plain HTTP to the backends*
   - d) The load balancer forwards encrypted traffic without reading it

7. Which algorithm ensures a given client IP always reaches the same backend?
   - a) Round-robin
   - b) Least-connections
   - c) Random
   - d) *IP hash*

8. VRRP is used for load balancer high availability. What does it do?
   - a) Routes traffic between multiple backends
   - b) *Allows two load balancers to share a virtual IP; the standby takes over the IP if the active fails*
   - c) Encrypts communication between load balancer nodes
   - d) Balances load between two data centres

## 12. Practical assignment

**Task:** Design a load-balanced architecture for Brewbase.

The Brewbase team needs to handle the morning rush. You are given three orders-api instances at IPs `10.0.1.10`, `10.0.1.11` and `10.0.1.12`, each listening on port 3000. The `/api/health` endpoint returns `200 OK` when the server is healthy.

Write out (no need to deploy):
1. The NGINX `upstream` block using the least-connections algorithm with active HTTP health checks.
2. The `server` block that terminates HTTPS on port 443 and proxies `/api/` to the upstream.
3. The HAProxy equivalent `backend` block.
4. What would you change if one of the three servers had twice the CPU of the others?
5. What problem would arise if the orders-api stored the JWT session token in memory instead of in Valkey, and how would you fix it without changing the application code?

**Acceptance criteria:**
- NGINX config is syntactically correct (copy it to a VM and run `nginx -t`).
- HAProxy config is correct (run `haproxy -c -f your.cfg`).
- The weighted server and sticky sessions questions are answered with a clear explanation.

## 13. Lesson summary

A load balancer distributes incoming connections across a pool of backend servers, hiding them behind a single address. It enables horizontal scaling, removes single points of failure, and allows zero-downtime deployments.

The three main algorithms — round-robin, least-connections and IP hash — trade simplicity for adaptability to variable workloads and session affinity requirements.

Layer 4 load balancers work at the TCP level and are fast but blind to application content. Layer 7 load balancers parse HTTP requests and can route by URL, headers and cookies, terminate TLS centrally and inject headers — at the cost of higher CPU usage per connection.

Health checks keep unhealthy backends out of rotation automatically. The best way to avoid sticky-session complexity is to design stateless applications that keep session data in a shared store rather than in-process.

## 14. Further learning

- **NGINX documentation — upstream module:** `nginx.org/en/docs/http/ngx_http_upstream_module.html` — every load-balancing option NGINX supports.
- **HAProxy documentation:** `docs.haproxy.org` — configuration reference and architecture guide.
- **Google SRE Book — Chapter 11, Being On-Call:** discusses load-balancing strategies in the context of reliability.
- **The Load Balancing Handbook (F5):** overview of algorithms, health checks and session persistence patterns.
