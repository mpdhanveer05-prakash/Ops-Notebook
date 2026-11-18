# C04-L20 Practical Assignment: Reference Solution

## Acceptance criteria

- `haproxy -c -f /etc/haproxy/haproxy.cfg` exits with code 0 (config valid).
- `curl http://localhost:8080/api/orders` returns a 200 response from the orders backend.
- `curl http://localhost:8080/api/inventory` returns a 200 response from the inventory backend.
- The stats page at `http://localhost:8404/stats` shows both backends and their server states.
- Killing the orders Python server causes `/api/orders` to return 503 within ~6 seconds and the stats page shows server `orders1` as DOWN.
- Restarting the orders Python server causes it to return UP and requests to succeed again.

---

## Step 1: Install HAProxy

```bash
sudo apt-get update
sudo apt-get install -y haproxy
haproxy -v
```

---

## Step 2: Start mock backends

Open two extra terminals (or use `&` and `nohup`):

```bash
# Terminal 1
mkdir -p /tmp/orders
printf '{"status":"ok","service":"orders-api"}\n' > /tmp/orders/health
cd /tmp/orders && python3 -m http.server 3001

# Terminal 2
mkdir -p /tmp/inventory
printf '{"status":"ok","service":"inventory-api"}\n' > /tmp/inventory/health
cd /tmp/inventory && python3 -m http.server 5001
```

Verify:
```bash
curl -s http://localhost:3001/health
curl -s http://localhost:5001/health
```

---

## Step 3: Write the HAProxy configuration

Replace `/etc/haproxy/haproxy.cfg` with the following (back up the original first):

```bash
sudo cp /etc/haproxy/haproxy.cfg /etc/haproxy/haproxy.cfg.bak
sudo tee /etc/haproxy/haproxy.cfg > /dev/null << 'EOF'
global
    log /dev/log local0
    maxconn 4096
    daemon

defaults
    log     global
    mode    http
    option  httplog
    option  dontlognull
    timeout connect 5s
    timeout client  30s
    timeout server  30s

frontend http_in
    bind *:8080
    acl is_orders    path_beg /api/orders
    acl is_inventory path_beg /api/inventory
    use_backend orders    if is_orders
    use_backend inventory if is_inventory
    default_backend orders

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
    stats hide-version
EOF
```

---

## Step 4: Validate and start

```bash
sudo haproxy -c -f /etc/haproxy/haproxy.cfg   # should print "Configuration file is valid"
sudo systemctl restart haproxy
sudo systemctl status haproxy
```

Test routing:
```bash
curl -s http://localhost:8080/api/orders
# Expected: {"status":"ok","service":"orders-api"}

curl -s http://localhost:8080/api/inventory
# Expected: {"status":"ok","service":"inventory-api"}
```

Stats page:
```bash
curl -s http://localhost:8404/stats | grep -E 'orders|inventory|UP|DOWN'
# Expected: both servers shown as UP
```

---

## Step 5: Simulate backend failure

In the terminal running `python3 -m http.server 3001`, press `Ctrl+C` to stop it.

Watch the backend go DOWN (HAProxy checks every 2 s, marks DOWN after 3 failures ≈ 6 s):
```bash
watch -n2 "curl -s http://localhost:8404/stats | grep orders"
```

Test that orders requests now return 503:
```bash
curl -sv http://localhost:8080/api/orders 2>&1 | grep '< HTTP'
# Expected: HTTP/1.0 503 Service Unavailable
```

---

## Step 6: Restore the backend

Restart the Python server on port 3001:
```bash
cd /tmp/orders && python3 -m http.server 3001 &
```

Wait ~6 seconds and verify:
```bash
curl -s http://localhost:8080/api/orders
# Expected: {"status":"ok","service":"orders-api"}
```

---

## Marking notes

| Criterion | Evidence |
|-----------|---------|
| Config is syntactically valid | `haproxy -c` exits 0 |
| ACL routing works | `/api/orders` → Python 3001; `/api/inventory` → Python 5001 |
| Health checks active | Stats page shows `check: ... UP` |
| Stats page responds | `curl http://localhost:8404/stats` returns HTML |
| Failure detection | 503 within ~10 s of killing port 3001 server |
| Recovery detection | 200 within ~10 s of restarting port 3001 server |

Deduct one mark if: `default_backend` is missing (causes 503 on `/`), health check path is wrong (server stays UP even when it shouldn't), or stats page is not configured.
