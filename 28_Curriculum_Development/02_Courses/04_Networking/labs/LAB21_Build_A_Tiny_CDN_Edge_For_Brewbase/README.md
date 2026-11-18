# LAB21 — Build a Tiny CDN Edge for the Brewbase Web Front End

**Course:** C04 Networking  
**Lesson:** C04-L21  
**Duration:** 60 minutes  
**Platform:** Ubuntu 24.04 Server VM with NGINX

## Overview

You will configure NGINX with `proxy_cache` to simulate a CDN edge in front of a mock Brewbase origin. Artificial network latency makes the cache benefit measurable, and you will verify that static assets are cached while API responses bypass the cache.

## Prerequisites

- NGINX installed: `sudo apt-get install -y nginx`
- `iproute2` tools (for `tc netem`): usually pre-installed on Ubuntu
- Python 3 (for the mock origin)

## Tasks

### Task 1 — Set up the mock origin

```bash
mkdir -p /tmp/origin/static /tmp/origin/api/orders
# Create a fake image (50 KB)
dd if=/dev/urandom bs=512 count=100 > /tmp/origin/static/logo.png 2>/dev/null
echo '{"status":"ok","version":"1.0"}' > /tmp/origin/api/health
echo '{"orders":[{"id":1,"item":"Latte"}]}' > /tmp/origin/api/orders/list

# Start origin on port 8080
(cd /tmp/origin && python3 -m http.server 8080) &
echo "Origin running at http://localhost:8080"
curl -s http://localhost:8080/static/logo.png | wc -c  # should print ~51200
```

### Task 2 — Add artificial upstream latency

Simulate the latency to a distant origin server:

```bash
sudo tc qdisc add dev lo root netem delay 50ms
ping -c 3 127.0.0.1  # Confirm ~50ms RTT
```

### Task 3 — Configure NGINX as CDN edge

Create `/etc/nginx/sites-available/cdn-edge`:

```nginx
proxy_cache_path /var/cache/nginx-cdn levels=1:2 keys_zone=cdn_cache:10m
                 max_size=100m inactive=60m use_temp_path=off;

server {
    listen 8081;
    server_name localhost;

    location /static/ {
        proxy_pass http://127.0.0.1:8080;
        proxy_cache cdn_cache;
        proxy_cache_valid 200 24h;
        proxy_cache_use_stale error timeout updating;
        add_header X-Cache-Status $upstream_cache_status;
        add_header X-Served-By "cdn-edge";
    }

    location /api/health {
        proxy_pass http://127.0.0.1:8080;
        proxy_cache cdn_cache;
        proxy_cache_valid 200 10s;
        add_header X-Cache-Status $upstream_cache_status;
    }

    location /api/orders/ {
        proxy_pass http://127.0.0.1:8080;
        proxy_cache off;
        add_header X-Cache-Status "BYPASS";
    }

    location / {
        proxy_pass http://127.0.0.1:8080;
        proxy_cache off;
    }
}
```

Enable it:
```bash
sudo mkdir -p /var/cache/nginx-cdn
sudo chown www-data:www-data /var/cache/nginx-cdn
sudo ln -s /etc/nginx/sites-available/cdn-edge /etc/nginx/sites-enabled/cdn-edge
sudo nginx -t && sudo systemctl reload nginx
```

### Task 4 — Measure cache impact

```bash
echo "--- First request (MISS) ---"
time curl -sI http://localhost:8081/static/logo.png | grep -E "X-Cache|HTTP"

echo "--- Second request (HIT) ---"
time curl -sI http://localhost:8081/static/logo.png | grep -E "X-Cache|HTTP"
```

Expected: MISS takes ~100ms (50ms latency × 2 for round-trip); HIT takes <5ms.

### Task 5 — Verify never-cache for orders

```bash
for i in 1 2 3; do
    curl -sI http://localhost:8081/api/orders/list | grep X-Cache
done
# All three should show BYPASS
```

### Task 6 — Inspect the cache directory

```bash
sudo find /var/cache/nginx-cdn -type f | head -5
# Shows cached files from /static/ requests
# API endpoints should produce no cache files
```

## Verification checklist

- [ ] `/static/logo.png` returns `X-Cache-Status: HIT` on the second request
- [ ] HIT response is at least 40ms faster than MISS
- [ ] `/api/orders/list` always returns `X-Cache-Status: BYPASS`
- [ ] `/api/health` returns HIT within 10 seconds of first request

## Cleanup

```bash
sudo tc qdisc del dev lo root 2>/dev/null || true
sudo rm -f /etc/nginx/sites-enabled/cdn-edge
sudo systemctl reload nginx
kill $(lsof -ti:8080) 2>/dev/null || true
```
