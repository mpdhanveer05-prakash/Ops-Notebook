# L18 Practical Assignment — Hints

<details>
<summary>Hint 1 — NGINX upstream with least-connections</summary>

The directive for least-connections in an upstream block is `least_conn;`. Place it on the first line of the block before the server entries.

```nginx
upstream orders_api {
    least_conn;
    server 10.0.1.10:3000;
    ...
}
```
</details>

<details>
<summary>Hint 2 — NGINX active health checks (note: requires NGINX Plus for full active checks)</summary>

The community NGINX does passive health checks by default. To add active checks with community NGINX, use the `ngx_http_healthcheck_module` or simply validate the config works without active checks for the assignment. HAProxy has built-in active checks via `option httpchk`.
</details>

<details>
<summary>Hint 3 — HAProxy health check syntax</summary>

```haproxy
backend orders_api
    balance roundrobin
    option httpchk GET /api/health HTTP/1.1\r\nHost:\ localhost
    http-check expect status 200
    server api1 10.0.1.10:3000 check
```

The `check` keyword at the end of each `server` line activates health checking.
</details>

<details>
<summary>Hint 4 — Weighted server for the stronger machine</summary>

In NGINX:
```nginx
server 10.0.1.10:3000 weight=2;
server 10.0.1.11:3000;
server 10.0.1.12:3000;
```

In HAProxy:
```haproxy
server api1 10.0.1.10:3000 check weight 200
server api2 10.0.1.11:3000 check weight 100
```
</details>

<details>
<summary>Hint 5 — Sticky sessions without changing the application</summary>

If the application stores JWT state in memory on a specific server, the fix without code changes is to add sticky sessions to the load balancer. In NGINX (requires a sticky directive or ip_hash). In HAProxy, use `cookie BREWBASE_SERVER insert indirect nocache` on the backend. The load balancer inserts a cookie that pins the client to a specific server. This is a workaround — the right fix is to store the token in Valkey.
</details>
