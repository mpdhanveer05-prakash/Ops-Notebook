# L21 Practical Assignment — Reference Solution

## Full NGINX configuration

```nginx
proxy_cache_path /var/cache/nginx levels=1:2 keys_zone=edge_cache:10m
                 max_size=100m inactive=60m use_temp_path=off;

server {
    listen 8081;
    server_name localhost;

    # Static assets — cache 24 hours
    location /static/ {
        proxy_pass http://127.0.0.1:8080;
        proxy_cache edge_cache;
        proxy_cache_valid 200 301 302 24h;
        proxy_cache_use_stale error timeout updating;
        add_header X-Cache-Status $upstream_cache_status;
        proxy_set_header Host $host;
    }

    # Health endpoint — cache 10 seconds
    location /api/health {
        proxy_pass http://127.0.0.1:8080;
        proxy_cache edge_cache;
        proxy_cache_valid 200 10s;
        add_header X-Cache-Status $upstream_cache_status;
    }

    # Personalised/order endpoints — never cache
    location /api/orders/ {
        proxy_pass http://127.0.0.1:8080;
        proxy_cache off;
        add_header X-Cache-Status "BYPASS";
    }

    # Default — pass through uncached
    location / {
        proxy_pass http://127.0.0.1:8080;
        proxy_cache off;
    }
}
```

## Setup commands

```bash
# 1. Origin server
mkdir -p /tmp/origin/static /tmp/origin/api/health
echo '{"status":"ok"}' > /tmp/origin/api/health
dd if=/dev/urandom bs=1024 count=50 | base64 > /tmp/origin/static/logo.png
(cd /tmp/origin && python3 -m http.server 8080) &

# 2. Cache directory
sudo mkdir -p /var/cache/nginx
sudo chown www-data:www-data /var/cache/nginx

# 3. Write config and reload NGINX
sudo nginx -t && sudo systemctl reload nginx

# 4. Add latency
sudo tc qdisc add dev lo root netem delay 50ms

# 5. Measure MISS
time curl -sI http://localhost:8081/static/logo.png | grep X-Cache

# 6. Measure HIT
time curl -sI http://localhost:8081/static/logo.png | grep X-Cache

# 7. Verify never-cache
curl -sI http://localhost:8081/api/orders/anything | grep X-Cache

# 8. Cleanup
sudo tc qdisc del dev lo root
```

## Expected output

```
# First request (MISS):
X-Cache-Status: MISS
real    0m0.106s   # ~50ms upstream + network overhead

# Second request (HIT):
X-Cache-Status: HIT
real    0m0.003s   # <5ms from local cache

# Orders endpoint:
X-Cache-Status: BYPASS
```

## Marking notes

| Criterion | Check |
|-----------|-------|
| `/static/logo.png` HIT on second request | `X-Cache-Status: HIT` shown |
| Response time ≥40ms less on HIT | `time curl` output compared |
| `/api/orders/anything` always bypasses cache | `X-Cache-Status: BYPASS` shown |
| `/api/health` cached for 10 seconds | Second request within 10s is HIT; after 10s is MISS |
