# C04-LAB19 Put NGINX in front of three orders-api replicas

> Lesson: [C04-L19 NGINX as a reverse proxy and load balancer](../../lessons/L19_NGINX_As_A_Reverse_Proxy_And_Load_Balancer.md) · Tier: `local-containers` · Cost: free · About 75 minutes · Status: draft (scripts syntax-checked only; not yet run on Ubuntu)

## Objective

Turn a single-replica, plain-HTTP setup into a production-shaped front door: NGINX terminates TLS for `shop.brewbase.test`, serves the static web front end, spreads `/api/` requests over three orders-api replicas, tells the API who the real client is, rate-limits order creation and keeps answering when one replica dies.

## Environment and cost

The course VM `ubu1` (Ubuntu Server 24.04) with Docker Engine and the Compose v2 plugin, installed in C04-L14. Free. Two container images are downloaded once (about 60 MB in total). Everything listens on the VM only (ports 8080 and 8443).

## Prerequisites

- C04-L19 sections 4-7 read.
- Docker works without sudo for your user (`docker run --rm hello-world` succeeds). If you never added yourself to the `docker` group, prefix every `docker` and `bash *.sh` command with `sudo`.
- The course repository is on the VM (C04-L02). The commands below assume you are in this lab's folder:
  `cd ~/devops/28_Curriculum_Development/02_Courses/04_Networking/labs/LAB19_Put_NGINX_In_Front_Of_Three_Orders_API_Replicas` (adjust the first part to where you cloned it).
- Nothing else listens on ports 8080 or 8443 of the VM (`ss -ltn | grep -E ':(8080|8443) '` prints nothing).

## Tools and versions

| Tool | Version written against | Notes |
|---|---|---|
| Ubuntu Server | 24.04 LTS | VM `ubu1` |
| Docker Engine / Compose | 27.x or newer / v2.29 or newer | `docker compose version` |
| `nginx` image | `nginx:1.28-alpine` | Official image, stable branch when written. Verify the current tag on Docker Hub; anything from 1.25.1 on understands `http2 on;` |
| `python` image | `python:3.12-slim` | Official image; runs the orders-api stand-in |
| orders-api stand-in | `files/orders-api/orders_api.py` | Our single-file imitation of the Brewbase orders-api (the real one is a later deliverable). Tested with Python 3.13 on Windows 11 |
| curl, openssl | Ubuntu 24.04 packages (curl 8.5, OpenSSL 3.0) | Preinstalled on Ubuntu Server |

## What you will build (sketch)

```text
ubu1 (Ubuntu 24.04)
  curl / browser ──► :8080 ─┐                      Docker network c04-lab19_default
                            │  ┌──────────────────────────┐      ┌───────────────────┐
  curl / browser ──► :8443 ─┴─►│ nginx  :80  -> 301 HTTPS │ ───► │ orders-1   :3000  │
                               │        :443 TLS, HTTP/2  │ ───► │ orders-2   :3000  │
                               │  /      static web files │ ───► │ orders-3   :3000  │
                               │  /api/  upstream pool    │      └───────────────────┘
                               └──────────────────────────┘
```

## Steps

All commands run on `ubu1` in a terminal. Container addresses, times and counts in the expected output are examples: yours will differ.

### 1. Start the starting state

```bash
# Ubuntu 24.04, in the lab folder
bash setup.sh
cd ~/c04-lab19 && ls
```

```text
Starting state is up in /home/you/c04-lab19:
  http://127.0.0.1:8080 (Host shop.brewbase.test) -> NGINX -> orders-1 only
Work through the README steps, then run: bash check.sh
certs  compose.yaml  load.sh  nginx  orders-api  web
```

**Why:** `setup.sh` copied the project into `~/c04-lab19`, created a lab certificate authority (`certs/ca.crt`) and a certificate for `shop.brewbase.test` (C04-L15 explains each `openssl` option), and started four containers. Look at `compose.yaml`: the three replicas share one definition through a YAML anchor and differ only in `INSTANCE`.

### 2. See the problem

```bash
for i in 1 2 3 4 5 6; do curl -s -H 'Host: shop.brewbase.test' http://127.0.0.1:8080/api/whoami; echo; done
```

```text
{"instance": "orders-1", "peer": "172.20.0.5", "host": "orders-1:3000", "x_real_ip": "", "x_forwarded_for": "", "x_forwarded_proto": ""}
... five more lines, all "orders-1"
```

**Why:** the starting `nginx/conf.d/brewbase.conf` hard-wires `proxy_pass http://orders-1:3000/`. Three facts are wrong for production: one replica does all the work, the API sees NGINX's address (`peer`) and no client headers, and the `Host` it receives is the upstream name, not the site name.

### 3. Add the upstream pool and forwarding headers

Edit `~/c04-lab19/nginx/conf.d/brewbase.conf` (`nano` is fine). Above the `server` block add:

```nginx
log_format upstreamlog '$remote_addr [$time_local] "$request" $status '
                       'upstream=$upstream_addr ustatus=$upstream_status '
                       'rt=$request_time urt=$upstream_response_time';

upstream orders_api {
    zone orders_api 64k;
    server orders-1:3000 max_fails=2 fail_timeout=15s;
    server orders-2:3000 max_fails=2 fail_timeout=15s;
    server orders-3:3000 max_fails=2 fail_timeout=15s;
    keepalive 16;
}
```

Inside the server block, add `access_log /var/log/nginx/access.log upstreamlog;`, the proxy settings below, and change the `/api/` location to use the pool:

```nginx
    proxy_http_version 1.1;
    proxy_set_header Connection        "";
    proxy_set_header Host              $host;
    proxy_set_header X-Real-IP         $remote_addr;
    proxy_set_header X-Forwarded-For   $proxy_add_x_forwarded_for;
    proxy_set_header X-Forwarded-Proto $scheme;
    proxy_connect_timeout 2s;
    proxy_send_timeout    10s;
    proxy_read_timeout    10s;

    location /api/ {
        proxy_pass http://orders_api/;
    }
```

Test, then reload:

```bash
docker compose exec nginx nginx -t
docker compose exec nginx nginx -s reload
bash load.sh 30
```

```text
nginx: the configuration file /etc/nginx/nginx.conf syntax is ok
nginx: configuration file /etc/nginx/nginx.conf test is successful
2026/11/12 10:15:02 [notice] 31#31: signal process started
```

`load.sh` still talks HTTPS, which you have not configured yet, so it reports every request as failed. Use plain HTTP for now:

```bash
for i in $(seq 9); do curl -s -H 'Host: shop.brewbase.test' http://127.0.0.1:8080/api/whoami | cut -c1-28; echo; done
```

```text
{"instance": "orders-1", "pe
{"instance": "orders-2", "pe
{"instance": "orders-3", "pe
... and so on in turn
```

**Why:** `upstream` names a group; `proxy_pass http://orders_api/` sends each request to the next member (round robin). `zone` puts the group's state in memory shared by all NGINX worker processes, so the rotation and the failure counters are the same whichever worker takes the request. The trailing `/` after the pool name replaces the matched `/api/` prefix with `/`, so `/api/whoami` arrives as `/whoami`. `nginx -t` parses and checks the whole configuration (including that every upstream host name resolves) without touching the running server; `nginx -s reload` starts new worker processes with the new configuration and lets the old ones finish their requests, so no connection is dropped.

### 4. Terminate TLS and redirect HTTP

Replace the `listen 80;` server with a redirect-only server, and add a TLS server that contains everything the old one had:

```nginx
server {
    listen 80;
    server_name shop.brewbase.test;
    return 301 https://$host:8443$request_uri;
}

server {
    listen 443 ssl;
    http2 on;
    server_name shop.brewbase.test;
    ssl_certificate     /etc/nginx/certs/shop.brewbase.test.crt;
    ssl_certificate_key /etc/nginx/certs/shop.brewbase.test.key;
    ssl_protocols       TLSv1.2 TLSv1.3;
    # ... access_log, proxy_* settings, root, location / and location /api/ from step 3 ...
}
```

```bash
docker compose exec nginx nginx -t && docker compose exec nginx nginx -s reload
curl -sI -H 'Host: shop.brewbase.test' http://127.0.0.1:8080/menu | head -3
curl -s -o /dev/null -w '%{http_version} %{http_code}\n' --cacert certs/ca.crt \
     --resolve shop.brewbase.test:8443:127.0.0.1 https://shop.brewbase.test:8443/
bash load.sh 30
```

```text
HTTP/1.1 301 Moved Permanently
Server: nginx/1.28.0
Date: Thu, 12 Nov 2026 10:20:41 GMT
2 200
requests: 30  succeeded: 30  failed: 0
  orders-1   10
  orders-2   10
  orders-3   10
```

**Why:** the client's TLS session now ends at NGINX, which talks plain HTTP to the replicas on the private Docker network. `--resolve` makes curl send `shop.brewbase.test` to 127.0.0.1 without editing `/etc/hosts`, and `--cacert` tells curl to trust the lab CA. `2` is the HTTP version: ALPN negotiated HTTP/2. The port in the redirect is 8443 only because the lab publishes HTTPS there; in production it would be `https://$host$request_uri`.

### 5. Read the client address the API sees

```bash
curl -s --cacert certs/ca.crt --resolve shop.brewbase.test:8443:127.0.0.1 \
     -H 'X-Forwarded-For: 203.0.113.50' https://shop.brewbase.test:8443/api/whoami; echo
docker compose logs --tail 3 orders-1 orders-2 orders-3 | grep whoami
```

```text
{"instance": "orders-2", "peer": "172.20.0.5", "host": "shop.brewbase.test", "x_real_ip": "172.20.0.1", "x_forwarded_for": "203.0.113.50, 172.20.0.1", "x_forwarded_proto": "https"}
orders-2-1  | {"time": "2026-11-12T10:24:03", "instance": "orders-2", "method": "GET", "path": "/whoami", "status": 200, "peer": "172.20.0.5", "x_forwarded_for": "203.0.113.50, 172.20.0.1", "x_real_ip": "172.20.0.1", "ms": 0}
```

**Why:** three different addresses appear, and you must know which is which:

- `peer` (172.20.0.5 here) is the TCP source the API sees: NGINX's container address.
- `x_real_ip` (172.20.0.1) is the client as NGINX saw it. On this VM the "client" is the Docker bridge gateway, because Docker's port publishing relays your connection from the VM into the container network. On a real server, this would be the visitor's public address.
- `x_forwarded_for` is a **list**. The client claimed `203.0.113.50` (anyone can send that header) and NGINX appended what it really saw. An application must trust only the entries added by its own proxies, never the leftmost one.

### 6. Rate-limit order creation

Add above the server blocks:

```nginx
map $request_method $orders_write_key {
    POST    $binary_remote_addr;
    default "";
}
limit_req_zone $orders_write_key zone=orders_write:10m rate=2r/s;
```

and inside the TLS server:

```nginx
    location = /api/orders {
        limit_req zone=orders_write burst=5 nodelay;
        limit_req_status 429;
        proxy_pass http://orders_api/orders;
    }
```

Reload, then fire 20 orders as fast as curl can:

```bash
docker compose exec nginx nginx -t && docker compose exec nginx nginx -s reload
for i in $(seq 20); do
  curl -s -o /dev/null -w '%{http_code} ' --cacert certs/ca.crt --resolve shop.brewbase.test:8443:127.0.0.1 \
       -H 'Content-Type: application/json' -d '{"item_id": 2}' https://shop.brewbase.test:8443/api/orders
done; echo
```

```text
201 201 201 201 201 201 429 429 429 429 429 429 429 429 429 429 429 429 429 429
```

**Why:** the zone allows 2 requests per second per client address, plus a burst allowance of 5 served immediately (`nodelay`). The first request and the five burst slots succeed; the rest are rejected with 429 until the allowance refills. The `map` gives GET requests an empty key, and NGINX does not count requests whose key is empty, so reading orders is never limited. You may see one or two more 201s if your loop is slow.

### 7. Kill a replica and keep serving

```bash
docker compose stop orders-2
bash load.sh 15
docker compose logs --tail 20 nginx | grep -E 'upstream' | tail -3
```

```text
requests: 15  succeeded: 15  failed: 0
  orders-1   8
  orders-3   7
nginx-1  | 2026/11/12 10:31:10 [error] 30#30: *88 upstream timed out (110: Connection timed out) while connecting to upstream, client: 172.20.0.1, server: shop.brewbase.test, request: "GET /api/whoami HTTP/1.1", upstream: "http://172.20.0.3:3000/whoami", host: "shop.brewbase.test:8443"
nginx-1  | 172.20.0.1 [12/Nov/2026:10:31:10 +0000] "GET /api/whoami HTTP/1.1" 200 upstream=172.20.0.3:3000, 172.20.0.4:3000 ustatus=504, 200 rt=2.004 urt=2.003, 0.001
```

**Why:** NGINX tried orders-2's old address, got no answer within `proxy_connect_timeout`, and passed the same request to the next replica (`proxy_next_upstream error timeout`, the default). The access log shows both attempts: two upstream addresses and two statuses for one client request. After `max_fails=2` failures within `fail_timeout=15s`, NGINX stops trying orders-2 for 15 seconds, then tests it again with one real request. This is **passive** health checking: NGINX learns about failure only from real traffic. Depending on timing the error may read "Host is unreachable" or "Connection refused" instead of "timed out"; all of them count as `error` or `timeout` for the retry.

Bring it back and reload, because NGINX looked up `orders-2`'s address when it loaded the configuration and the restarted container may get a new one:

```bash
docker compose start orders-2
docker compose exec nginx nginx -s reload
bash load.sh 30
```

### 8. Compare with the reference and check

`files/solution/brewbase.conf` in the lab folder is the reference configuration. Compare it with yours, then run the checker from the lab folder:

```bash
diff ~/c04-lab19/nginx/conf.d/brewbase.conf files/solution/brewbase.conf
bash check.sh
```

## Validation

`check.sh` prints one `PASS`/`FAIL` line per check and exits 0 only if all pass. It checks: four containers running; `nginx -t` succeeds; port 8080 answers `301` to `https://shop.brewbase.test:8443/...`; the web page is served over HTTPS with a certificate trusted by the lab CA; HTTP/2 is negotiated; 30 requests to `/api/whoami` all succeed and every replica answers at least 5; `Host`, `X-Real-IP`, `X-Forwarded-For` (appended) and `X-Forwarded-Proto` reach the API correctly; 20 rapid `POST /api/orders` produce some 201 and at least five 429 answers while `GET /api/orders` is never limited; with orders-2 stopped, 15 of 15 requests still succeed (it then restarts orders-2 and reloads NGINX); `proxy_connect_timeout` and `proxy_read_timeout` are set.

```text
PASS nginx and three orders-api replicas are running
PASS nginx -t: the configuration test is successful
...
PASS proxy_connect_timeout and proxy_read_timeout are set explicitly

All checks passed.
```

## Troubleshooting

| Symptom | Likely cause | Fix |
|---|---|---|
| `nginx: [emerg] host not found in upstream "orders-2:3000"` on `nginx -t` or reload | That replica is stopped, so Docker's DNS has no record for it | `docker compose start orders-2`, then test and reload again |
| `nginx: [emerg] "limit_req_zone" directive is not allowed here` | An http-level directive was put inside `server` or `location` | Move `limit_req_zone`, `map`, `upstream` and `log_format` above the `server` blocks |
| `nginx: [emerg] cannot load certificate "/etc/nginx/certs/..."` | Certificate files missing or the `certs` volume not mounted | Rerun `setup.sh` (it keeps existing certificates); check `ls ~/c04-lab19/certs` |
| `curl: (60) SSL certificate problem: unable to get local issuer certificate` | curl does not trust the lab CA | Add `--cacert certs/ca.crt` (run from `~/c04-lab19`) |
| `curl: (6) Could not resolve host: shop.brewbase.test` | No `--resolve` and no hosts entry | Add `--resolve shop.brewbase.test:8443:127.0.0.1` |
| `/api/menu` returns the API's 404 with `"path": "/api/menu"` | `proxy_pass http://orders_api;` without the trailing slash passes the URI unchanged | Use `proxy_pass http://orders_api/;` in `location /api/` |
| Every request still goes to orders-1 after editing | Not reloaded, or you edited the copy in the lab folder instead of `~/c04-lab19` | Edit `~/c04-lab19/nginx/conf.d/brewbase.conf`; `nginx -t`; `nginx -s reload` |
| `502 Bad Gateway` for every API call | No replica reachable (all stopped, or a wrong port in the `server` lines) | `docker compose ps`; ports must be `3000`; read `docker compose logs nginx` |
| The first request after stopping a replica takes about 2 seconds | NGINX waited `proxy_connect_timeout` before trying the next replica | Expected; the replica is then skipped for `fail_timeout` |
| `permission denied while trying to connect to the Docker daemon socket` | Your user is not in the `docker` group | `sudo usermod -aG docker $USER`, log out and in, or prefix commands with `sudo` |

## Cleanup

```bash
bash cleanup.sh
bash check.sh --cleaned
```

```text
Removed the c04-lab19 containers, network and /home/you/c04-lab19 (images are kept; remove them with docker image rm if you wish).
PASS /home/you/c04-lab19 has been removed
PASS no c04-lab19 containers remain
PASS nothing listens on port 8080
PASS nothing listens on port 8443
```

## Stretch goals

1. Change the pool to `least_conn;` and mix in requests to `/api/slow?ms=500` from a second terminal. Explain how the distribution changes.
2. Give orders-3 `weight=3` and confirm with `bash load.sh 50` that it takes about 60% of requests.
3. Add `resolve` to each `server` line (NGINX 1.27.3 and later, needs the `zone`) with `resolver 127.0.0.11 valid=10s;` so NGINX follows container address changes without a reload. Repeat step 7 and note what changes.
4. Add a `location /api/live/` with the WebSocket upgrade headers from the lesson. The stand-in API has no WebSocket endpoint, so check only that `nginx -t` accepts it.
