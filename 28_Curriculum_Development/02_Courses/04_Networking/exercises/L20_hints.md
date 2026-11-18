# C04-L20 Practical Assignment: Hints

These hints are graded from least to most revealing. Try each step before reading the next.

---

## Step 1: Install HAProxy

<details>
<summary>Hint 1.1 — Installing HAProxy on Ubuntu 24.04</summary>

Ubuntu 24.04's package repositories include HAProxy 2.8:

```bash
sudo apt-get update
sudo apt-get install -y haproxy
haproxy -v   # should print HAProxy version 2.x
```

The service starts automatically but may fail because the default config references a certificate that does not exist. That is fine — you will replace the config.
</details>

---

## Step 2: Start mock backends with Python

<details>
<summary>Hint 2.1 — Running Python's built-in HTTP server</summary>

Python 3's `http.server` module starts a simple file-serving HTTP server. Run each in a separate terminal:

```bash
# Terminal 1 — simulates orders-api
mkdir -p /tmp/orders && cd /tmp/orders
echo '{"status":"ok","service":"orders-api"}' > health
python3 -m http.server 3001

# Terminal 2 — simulates inventory-api
mkdir -p /tmp/inventory && cd /tmp/inventory
echo '{"status":"ok","service":"inventory-api"}' > health
python3 -m http.server 5001
```

Verify each is reachable: `curl http://localhost:3001/health` and `curl http://localhost:5001/health`.
</details>

---

## Step 3: Write the HAProxy configuration

<details>
<summary>Hint 3.1 — Configuration structure</summary>

HAProxy configuration has four sections in this order: `global`, `defaults`, `frontend`, `backend`. For the assignment, your minimal structure is:

```
global
  ...

defaults
  mode http
  timeout connect 5s
  timeout client  30s
  timeout server  30s

frontend http_in
  bind *:8080
  ...acl and use_backend lines...

backend orders
  ...server lines...

backend inventory
  ...server lines...
```
</details>

<details>
<summary>Hint 3.2 — ACL-based routing</summary>

To route `/api/orders` to the orders backend and `/api/inventory` to the inventory backend:

```
frontend http_in
  bind *:8080
  acl is_orders  path_beg /api/orders
  acl is_inv     path_beg /api/inventory
  use_backend orders    if is_orders
  use_backend inventory if is_inv
  default_backend orders
```

`path_beg` matches the start of the URL path.
</details>

<details>
<summary>Hint 3.3 — Backend with health checks and stats</summary>

```
backend orders
  balance roundrobin
  option httpchk GET /health
  server orders1 127.0.0.1:3001 check

backend inventory
  balance roundrobin
  option httpchk GET /health
  server inv1 127.0.0.1:5001 check

listen stats
  bind *:8404
  stats enable
  stats uri /stats
  stats refresh 5s
```
</details>

<details>
<summary>Hint 3.4 — Validating and starting the config</summary>

```bash
# Validate syntax
sudo haproxy -c -f /etc/haproxy/haproxy.cfg

# Apply the new config (systemd reload)
sudo systemctl reload haproxy

# Or restart if reload fails
sudo systemctl restart haproxy
sudo systemctl status haproxy
```

If HAProxy fails to start, read the error from `sudo journalctl -u haproxy --since '1 minute ago'`.
</details>

---

## Step 5: Observe backend failure

<details>
<summary>Hint 5.1 — Reading the stats page from the terminal</summary>

The stats page is at `http://localhost:8404/stats`. From the terminal:

```bash
curl -s http://localhost:8404/stats | grep -E 'orders|UP|DOWN'
```

Or open it in your host browser if you have port forwarding from your VM.
</details>

<details>
<summary>Hint 5.2 — How long until HAProxy marks a backend DOWN</summary>

By default, HAProxy runs health checks every 2 seconds and marks a server DOWN after 3 consecutive failures (the `fall` parameter default). So it takes up to 2 × 3 = 6 seconds for a failed server to show as DOWN. Use `watch -n2 "curl -s http://localhost:8404/stats | grep orders"` to see it change.
</details>

<details>
<summary>Hint 5.3 — What the 503 response looks like</summary>

When all backends in a pool are DOWN, HAProxy returns:

```
HTTP/1.0 503 Service Unavailable
Content-Type: text/html

<html>...No server is available to handle this request...</html>
```

You can also see `503` in the HAProxy log: `sudo journalctl -u haproxy -f`.
</details>
