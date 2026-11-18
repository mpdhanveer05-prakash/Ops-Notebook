---
id: C04-L20
title: "HAProxy for layer 4 and layer 7 balancing"
course: C04
module: C04-M6
type: hands-on
level: intermediate
duration: 90
lab_id: C04-LAB20
status: draft
last_reviewed: 2026-11-18
validated_on: null
---

# HAProxy for layer 4 and layer 7 balancing

## 1. Lesson introduction

The Brewbase team has decided to put a dedicated load balancer in front of their services. NGINX handles their static files and API proxying, but they need a tool that is easier to configure for mixed TCP and HTTP traffic, has a built-in stats dashboard and supports powerful ACL-based routing rules without requiring a programming language.

That tool is **HAProxy** (High Availability Proxy). It is one of the most widely deployed load balancers in production infrastructure, known for its performance, reliability and readable configuration language.

This lesson teaches HAProxy from first principles: how its configuration is structured, how to configure a TCP (layer 4) passthrough for a PostgreSQL connection, and how to configure an HTTP (layer 7) frontend with ACLs that route traffic by URL path and hostname to different backend pools.

## 2. Prerequisites

- **C04-L18 Load balancing concepts:** you must understand round-robin, least-connections, health checks, L4 vs L7, and sticky sessions before configuring them.
- **C04-L14 HTTP from request line to HTTP/3:** HTTP methods, Host header, status codes.
- Your `ubu1` VM with internet access for `apt`.
- Optional: a second VM or Docker containers to act as backends.

## 3. Learning objectives

After this lesson you will be able to:

1. **Install** HAProxy on Ubuntu and explain the configuration file structure.
2. **Configure** a layer 4 (TCP mode) frontend and backend for a database connection.
3. **Configure** a layer 7 (HTTP mode) frontend and backend with ACL-based routing.
4. **Enable** and **interpret** the HAProxy stats page.
5. **Configure** active HTTP health checks and explain what happens when a backend fails.
6. **Diagnose** common HAProxy configuration errors and test without restarting the service.

## 4. Conceptual explanation

### 4.1 HAProxy configuration structure

An HAProxy configuration file has four main sections:

**`global`:** process-level settings — logging, number of threads, the user to run as.

**`defaults`:** default values applied to all frontends and backends that follow. Avoids repetition.

**`frontend`:** a named listener — the IP address, port and protocol it accepts on. Defines ACLs and use_backend rules.

**`backend`:** a named pool of servers. Defines the balancing algorithm, health checks, server entries and options.

An optional **`listen`** block combines frontend and backend in one section, used mainly for TCP proxies.

### 4.2 Modes: tcp vs http

Every frontend and backend has a **mode**:

| Mode | Operates at | What HAProxy can read |
|------|-------------|----------------------|
| `tcp` | Layer 4 | IP addresses and ports only |
| `http` | Layer 7 | HTTP method, URL, headers, cookies, status codes |

In `tcp` mode, HAProxy simply forwards the TCP stream. In `http` mode, it parses the full HTTP request and can make routing decisions based on any part of it.

### 4.3 ACLs (Access Control Lists)

ACLs are named conditions in HAProxy. You define them in a frontend and use them to route traffic:

```haproxy
acl is_api path_beg /api/
use_backend api_servers if is_api
default_backend static_servers
```

Common ACL predicates:

| Predicate | Matches |
|-----------|---------|
| `path_beg /api/` | URL starts with `/api/` |
| `path_end .php` | URL ends with `.php` |
| `hdr(Host) -i api.example.com` | Host header equals `api.example.com` |
| `src 10.0.0.0/8` | Source IP in this range |
| `method POST` | HTTP method is POST |

Multiple conditions can be combined with `if`, `and`, `or` and `!` (not).

### 4.4 Health checks

HAProxy has two health check modes:

**TCP health check (default):** opens a TCP connection to the server. If it succeeds, the server is healthy.

**HTTP health check (`option httpchk`):** sends an HTTP request and checks the response. Configure the path and expected status code:

```haproxy
option httpchk GET /health HTTP/1.1\r\nHost:\ localhost
http-check expect status 200
```

Health check parameters:
- `inter`: check interval (default 2000ms)
- `rise`: number of consecutive successes before marking UP (default 2)
- `fall`: number of consecutive failures before marking DOWN (default 3)

```haproxy
server api1 10.0.1.10:3000 check inter 5s rise 2 fall 3
```

### 4.5 Stats page

HAProxy includes a built-in statistics HTTP page. Enable it with a listen block:

```haproxy
listen stats
    bind *:8404
    stats enable
    stats uri /stats
    stats refresh 10s
```

Navigating to `http://server:8404/stats` shows all frontends and backends, their state (UP/DOWN), traffic counts and error rates in real time.

### 4.6 Key terms

| Term | Meaning |
|------|---------|
| **frontend** | The listener: what HAProxy binds to and accepts connections on |
| **backend** | The pool of servers traffic is forwarded to |
| **ACL** | A named condition evaluated per request to make routing decisions |
| **`mode tcp`** | Layer 4 passthrough; HAProxy does not read application data |
| **`mode http`** | Layer 7 proxy; HAProxy parses HTTP requests |
| **`balance`** | The load-balancing algorithm: `roundrobin`, `leastconn`, `source`, `random` |
| **`check`** | Keyword on a server line that enables health checking |
| **`stats`** | The built-in dashboard showing backend health and traffic |
| **`option forwardfor`** | Adds the `X-Forwarded-For` header with the real client IP |
| **`maxconn`** | Maximum concurrent connections at the global, frontend or server level |

## 5. Architecture and working principles

```mermaid
%% C04-D22 How a reverse proxy produces 502, 503 and 504
flowchart LR
    subgraph L4["HAProxy Layer 4 — TCP Passthrough"]
        CDB([DB client]) -->|"TCP :5432"| FE4([frontend db_frontend\nmode tcp\nbind *:5432])
        FE4 -->|"balance leastconn"| BE4A([db-primary\n10.0.1.1:5432])
        FE4 -->|"balance leastconn"| BE4B([db-replica\n10.0.1.2:5432])
    end

    subgraph L7["HAProxy Layer 7 — HTTP ACL Routing"]
        CH([HTTP client]) -->|"HTTP :80"| FE7([frontend http_frontend\nmode http\nbind *:80])
        FE7 -->|"ACL: path_beg /api"| BE7A([backend api_servers\n3 × orders-api])
        FE7 -->|"default_backend"| BE7B([backend static_servers\nnginx static files])
        BE7A -->|"option httpchk\nGET /api/health"| HC1([Health check])
        BE7B -->|"option httpchk\nGET /ping"| HC2([Health check])
    end
```

*Figure C04-D22: Left: HAProxy in TCP mode forwarding database connections to a primary and replica. Right: HAProxy in HTTP mode routing /api requests to the API pool and all other traffic to the static pool, with active HTTP health checks on both.*

**Flow explanation:**
1. The TCP frontend binds port 5432. Any database client connecting to HAProxy's IP is forwarded to one of the database servers using least-connections. HAProxy does not read the PostgreSQL protocol; it passes bytes through.
2. The HTTP frontend reads each incoming request. It evaluates ACLs: if the path starts with `/api/`, traffic goes to `api_servers`; otherwise it goes to `static_servers`. HAProxy sends `GET /api/health` to each API server every 2 seconds and removes those that fail.

## 6. Real-world engineering examples

**Scenario 1 — Brewbase frontend with path-based routing:**
One HAProxy instance on port 80 routes:
- `GET /api/orders` → `orders_api` pool (Node.js, port 3000)
- `GET /api/inventory` → `inventory_api` pool (.NET, port 5000)
- `GET /static/` → CDN origin server pool

A single external IP handles three distinct services. Backends can be scaled independently.

**Scenario 2 — PostgreSQL connection pooling helper:**
The orders-api opens a new PostgreSQL connection for every request. With 300 concurrent API requests, that is 300 database connections. HAProxy in TCP mode in front of PostgreSQL limits the pool: it queues new connections when all backends are at their `maxconn` limit, preventing PostgreSQL from being overwhelmed.

**Scenario 3 — Zero-downtime deployment:**
To deploy a new version of the inventory-api:
1. Remove `inv-api-02` from HAProxy with `disable server inventory_api/inv-api-02`.
2. Deploy the update to that server.
3. Re-enable it: `enable server inventory_api/inv-api-02`.
4. HAProxy begins health-checking; after 2 successes it returns the server to rotation.

HAProxy's runtime API (via a Unix socket) allows these changes without restarting or reloading the config.

## 7. Technical demonstration

### 7.1 Install HAProxy

```bash
sudo apt-get update && sudo apt-get install -y haproxy
haproxy -v
```

Expected output: `HAProxy version 2.x.x` (Ubuntu 24.04 ships HAProxy 2.8).

### 7.2 Basic configuration file structure

HAProxy's config is at `/etc/haproxy/haproxy.cfg`. Always back it up before editing:

```bash
sudo cp /etc/haproxy/haproxy.cfg /etc/haproxy/haproxy.cfg.bak
```

### 7.3 Full example configuration

```haproxy
global
    log /dev/log local0
    maxconn 50000
    user haproxy
    group haproxy
    daemon

defaults
    log     global
    mode    http
    option  httplog
    option  dontlognull
    timeout connect 5s
    timeout client  30s
    timeout server  30s
    retries 3

#-----------------------------------------------------------
# Stats page
#-----------------------------------------------------------
listen stats
    bind *:8404
    stats enable
    stats uri /stats
    stats refresh 10s
    stats show-node
    no log

#-----------------------------------------------------------
# Layer 7 — HTTP frontend
#-----------------------------------------------------------
frontend brewbase_http
    bind *:80
    mode http
    option forwardfor

    acl is_orders_api  path_beg /api/orders
    acl is_inventory   path_beg /api/inventory
    acl is_static      path_beg /static/

    use_backend orders_api     if is_orders_api
    use_backend inventory_api  if is_inventory
    use_backend static_files   if is_static
    default_backend orders_api

backend orders_api
    mode http
    balance leastconn
    option httpchk GET /api/health HTTP/1.1\r\nHost:\ localhost
    http-check expect status 200
    server orders-01 10.0.1.10:3000 check inter 5s rise 2 fall 3
    server orders-02 10.0.1.11:3000 check inter 5s rise 2 fall 3

backend inventory_api
    mode http
    balance roundrobin
    option httpchk GET /health HTTP/1.1\r\nHost:\ localhost
    http-check expect status 200
    server inv-01 10.0.1.20:5000 check
    server inv-02 10.0.1.21:5000 check

backend static_files
    mode http
    balance roundrobin
    server static-01 10.0.1.30:80 check

#-----------------------------------------------------------
# Layer 4 — TCP frontend for PostgreSQL
#-----------------------------------------------------------
frontend db_frontend
    bind *:5432
    mode tcp
    default_backend db_pool

backend db_pool
    mode tcp
    balance leastconn
    option tcp-check
    server db-primary 10.0.1.1:5432 check
    server db-replica 10.0.1.2:5432 check
```

### 7.4 Validate without restarting

```bash
sudo haproxy -c -f /etc/haproxy/haproxy.cfg
```

Expected: `Configuration file is valid`

### 7.5 Apply and test

```bash
sudo systemctl reload haproxy
sudo haproxy -c -f /etc/haproxy/haproxy.cfg
```

Test with curl (replace localhost with actual backend if available):
```bash
curl -s http://localhost/api/orders | head
curl -s http://localhost:8404/stats | grep -i "backend\|frontend"
```

### 7.6 Runtime API

HAProxy exposes a command socket for live changes:

```bash
# Show all servers and their state
echo "show servers state" | sudo socat stdio /run/haproxy/admin.sock

# Disable a server for maintenance
echo "disable server orders_api/orders-01" | sudo socat stdio /run/haproxy/admin.sock

# Re-enable it
echo "enable server orders_api/orders-01" | sudo socat stdio /run/haproxy/admin.sock
```

## 8. Hands-on lab

**Lab C04-LAB20 — HAProxy with health checks and ACL routing**

See `labs/LAB20_HAProxy_L4_And_L7_Balancing/README.md` for the full lab guide.

**Summary of tasks:**
1. Install HAProxy on `ubu1`.
2. Spin up two lightweight Python HTTP servers on different ports as mock backends.
3. Configure an HTTP frontend with ACL routing between the two backends.
4. Enable the stats page and observe traffic distribution.
5. Kill one backend and verify HAProxy routes all traffic to the remaining one.
6. Restore the backend and verify it re-enters rotation after health checks pass.
7. Add a TCP frontend that proxies connections to SSH (port 22) to simulate L4 load balancing.

## 9. Common mistakes and troubleshooting

| Symptom | Cause | Fix |
|---------|-------|-----|
| `Configuration file is valid` but service won't start | Port already in use, or permissions issue | `sudo ss -tlnp | grep <port>`, check for another process |
| All traffic goes to one backend | ACL never matches; falls through to default | Test ACL with `haproxy -c -f` and check the `use_backend` logic |
| `option httpchk` causes errors | HTTP/1.1 health check missing `\r\nHost:\ ` trailer | Use exact syntax: `GET /health HTTP/1.1\r\nHost:\ localhost` |
| Stats page not loading | Stats listen block port not open in firewall | `sudo ufw allow 8404/tcp` |
| `X-Forwarded-For` not set | Missing `option forwardfor` in frontend | Add it and reload |
| Backend stuck DOWN after recovery | `rise` counter not met yet | Wait for `rise` × `inter`; or manually enable via admin socket |

**Useful diagnostic commands:**
```bash
# Check effective config
sudo haproxy -c -f /etc/haproxy/haproxy.cfg

# Check process status
sudo systemctl status haproxy

# View logs
sudo journalctl -u haproxy -f

# Runtime state
echo "show info" | sudo socat stdio /run/haproxy/admin.sock
echo "show stat" | sudo socat stdio /run/haproxy/admin.sock | column -t -s,
```

## 10. Best practices

1. **Always validate before reload:** `sudo haproxy -c -f /etc/haproxy/haproxy.cfg`.
2. **Use `reload` not `restart`:** `systemctl reload haproxy` applies the new config with zero dropped connections; `restart` drops all.
3. **Set `maxconn` at all levels:** global (total), frontend (per listener) and per server to prevent overwhelming backends.
4. **Use specific ACL names:** name ACLs after what they match (`is_api_path`) not how they're used (`acl1`).
5. **Enable logging** and send it to syslog. HAProxy log format includes everything needed for traffic analysis.
6. **Enable the stats page on a non-public port** protected by a username and password (`stats auth`).
7. **Use connection draining** (`option http-server-close` or `server ... weight 0`) for graceful backend removal.
8. **Monitor the error rate.** HAProxy tracks `4xx` and `5xx` responses per backend. Sudden spikes indicate application problems.

## 11. Knowledge check

1. In HAProxy, what is the difference between a `frontend` and a `backend`?
   - a) Frontend handles authentication; backend handles load balancing
   - b) *Frontend is the listener (what clients connect to); backend is the pool of servers traffic is sent to*
   - c) Frontend runs in the kernel; backend runs in userspace
   - d) They are interchangeable names for the same concept

2. You need to route `/api/*` to one pool and all other traffic to another. Which HAProxy feature do you use?
   - a) `balance source`
   - b) `option forwardfor`
   - c) *ACLs with `path_beg` and `use_backend`*
   - d) `option httpchk`

3. HAProxy `mode tcp` is used for which scenario?
   - a) HTTP proxying with header inspection
   - b) *Forwarding raw TCP streams without reading application data, e.g. for a database connection*
   - c) Terminating TLS connections
   - d) URL rewriting

4. You add `option httpchk GET /health HTTP/1.1` to a backend. When does HAProxy remove a server from the pool?
   - a) Immediately after the first failed check
   - b) After any non-200 response
   - c) *After the number of consecutive failures reaches the `fall` threshold (default 3)*
   - d) Only if the TCP connection is refused

5. What does `option forwardfor` do in an HTTP frontend?
   - a) Forwards all ports to the backend unchanged
   - b) *Adds the `X-Forwarded-For` header to backend requests with the original client IP*
   - c) Enables HTTP/2 forwarding
   - d) Forwards authentication headers

6. How do you apply a new HAProxy configuration without dropping existing connections?
   - a) `sudo systemctl restart haproxy`
   - b) `sudo kill -HUP $(pidof haproxy)`
   - c) *`sudo systemctl reload haproxy`*
   - d) `sudo haproxy -c -f /etc/haproxy/haproxy.cfg`

7. The `stats` page shows backend `orders_api` as DOWN. The orders-api process is running. What is the most likely cause?
   - a) HAProxy is out of memory
   - b) The stats page is not refreshing
   - c) The firewall between HAProxy and the backend is blocking traffic
   - d) *The health check path (`/health`) is returning a non-200 status or the backend port is unreachable*

8. What is the purpose of the `rise` parameter in a server health check?
   - a) Increase the check interval after a failure
   - b) Set the initial weight of a newly added server
   - c) *Define how many consecutive successful health checks are needed before marking a server UP after it was DOWN*
   - d) Raise the connection limit for the server

## 12. Practical assignment

**Task:** Configure HAProxy as the front door for Brewbase.

Using the configuration skeleton from section 7.3 as a starting point:
1. Install HAProxy on `ubu1`.
2. Create two mock backends using Python's built-in HTTP server:
   - `python3 -m http.server 3001` (simulates orders-api)
   - `python3 -m http.server 5001` (simulates inventory-api)
3. Write an HAProxy config that:
   - Binds port 8080 (use 8080 instead of 80 to avoid needing root).
   - Routes `/api/orders` to port 3001 and `/api/inventory` to port 5001.
   - Has active HTTP health checks (`GET /` on each).
   - Enables the stats page on port 8404.
4. Validate, start HAProxy and test with:
   - `curl http://localhost:8080/api/orders`
   - `curl http://localhost:8080/api/inventory`
5. Kill the Python server on port 3001. Observe the backend going DOWN in the stats page. Test that `curl http://localhost:8080/api/orders` returns a 503.
6. Restart the Python server on port 3001. Observe it coming back UP.

**Acceptance criteria:**
- `haproxy -c -f /etc/haproxy/haproxy.cfg` passes.
- Both `curl` commands return expected responses.
- Stats page shows both backends and their state.
- Killing a backend causes a 503 and stats show DOWN within ~15 seconds.

## 13. Lesson summary

HAProxy is a high-performance, production-proven load balancer that supports both layer 4 TCP and layer 7 HTTP modes in the same configuration file. Its configuration uses four top-level sections (`global`, `defaults`, `frontend`, `backend`) and a named ACL system for content-based routing.

In TCP mode, HAProxy passes bytes through without reading them, making it suitable for any TCP protocol including databases. In HTTP mode, it parses requests and can route by URL path, Host header, cookies and method using ACLs.

Built-in active health checks remove failed backends automatically and re-add them when they recover. The runtime API (via a Unix socket) allows zero-downtime changes to the backend pool without reloading the configuration.

## 14. Further learning

- **HAProxy documentation:** `docs.haproxy.org` — the definitive reference for every directive.
- **HAProxy starter guide:** a readable tutorial in the official docs.
- **High Performance Browser Networking (Ilya Grigorik, O'Reilly) — Chapter 2:** covers connection management and why load balancers matter for performance.
- **haproxy-wi:** an open-source web UI for HAProxy management.
