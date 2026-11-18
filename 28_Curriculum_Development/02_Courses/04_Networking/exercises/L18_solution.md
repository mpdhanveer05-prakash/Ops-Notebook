# L18 Practical Assignment — Reference Solution

## NGINX configuration

```nginx
upstream orders_api {
    least_conn;
    server 10.0.1.10:3000;
    server 10.0.1.11:3000;
    server 10.0.1.12:3000;
}

server {
    listen 443 ssl;
    server_name api.brewbase.test;

    ssl_certificate     /etc/ssl/brewbase.crt;
    ssl_certificate_key /etc/ssl/brewbase.key;
    ssl_protocols       TLSv1.3;

    location /api/ {
        proxy_pass http://orders_api;
        proxy_set_header Host $host;
        proxy_set_header X-Forwarded-For $proxy_add_x_forwarded_for;
        proxy_set_header X-Forwarded-Proto $scheme;
    }
}
```

Validate: `nginx -t` (must print `syntax is ok`).

## HAProxy backend

```haproxy
defaults
    mode http
    timeout connect 5s
    timeout client  30s
    timeout server  30s

frontend brewbase_frontend
    bind *:443 ssl crt /etc/ssl/brewbase.pem
    default_backend orders_api

backend orders_api
    balance roundrobin
    option httpchk GET /api/health HTTP/1.1\r\nHost:\ localhost
    http-check expect status 200
    server api1 10.0.1.10:3000 check
    server api2 10.0.1.11:3000 check
    server api3 10.0.1.12:3000 check
```

Validate: `haproxy -c -f haproxy.cfg`

## Weighted server answer

For a server with twice the CPU:
```nginx
# NGINX
server 10.0.1.10:3000 weight=2;  # stronger server

# HAProxy
server api1 10.0.1.10:3000 check weight 200
server api2 10.0.1.11:3000 check weight 100
server api3 10.0.1.12:3000 check weight 100
```

The stronger server will receive twice as many connections as the others.

## Sticky session answer

**Problem:** the orders-api stores the JWT session token in its in-process memory. When a user's second request lands on a different server, that server has no token, so the user is logged out.

**Without changing application code:** add cookie-based sticky sessions at the load balancer.

NGINX (using `ip_hash` as a simple workaround, or sticky directive with NGINX Plus):
```nginx
upstream orders_api {
    ip_hash;
    server 10.0.1.10:3000;
    server 10.0.1.11:3000;
    server 10.0.1.12:3000;
}
```

HAProxy:
```haproxy
backend orders_api
    balance roundrobin
    cookie BREWBASE_SRV insert indirect nocache
    server api1 10.0.1.10:3000 check cookie api1
    server api2 10.0.1.11:3000 check cookie api2
    server api3 10.0.1.12:3000 check cookie api3
```

HAProxy inserts a `BREWBASE_SRV` cookie; subsequent requests from the same browser are pinned to the same backend.

**The right fix (for the assignment write-up):** store session tokens in Valkey (Redis-compatible). All servers share the same Valkey cluster; any server can verify any token. This eliminates sticky sessions entirely and is the architecturally correct solution.

## Marking notes

| Criterion | Check |
|-----------|-------|
| NGINX config is valid | `nginx -t` passes |
| HAProxy config is valid | `haproxy -c -f` passes |
| Weighted server correctly configured | Weight=2 on the strong server in both configs |
| Sticky session explanation is correct | Explains the problem and both the workaround (cookie sticky) and proper fix (shared store) |
