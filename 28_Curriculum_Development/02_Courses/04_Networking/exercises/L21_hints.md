# L21 Practical Assignment — Hints

<details>
<summary>Hint 1 — Setting up the origin server</summary>

Use Python's http.server as a simple origin:
```bash
mkdir -p /tmp/origin/static
echo "brewbase-logo-data" > /tmp/origin/static/logo.png
(cd /tmp/origin && python3 -m http.server 8080) &
```
</details>

<details>
<summary>Hint 2 — NGINX proxy_cache_path location</summary>

Create the cache directory first:
```bash
sudo mkdir -p /var/cache/nginx
sudo chown www-data:www-data /var/cache/nginx
```

Then in the NGINX config:
```nginx
proxy_cache_path /var/cache/nginx levels=1:2 keys_zone=edge_cache:10m
                 max_size=100m inactive=60m use_temp_path=off;
```
</details>

<details>
<summary>Hint 3 — Adding 50ms of latency with tc netem</summary>

```bash
# Add latency
sudo tc qdisc add dev lo root netem delay 50ms

# Verify
ping -c 3 127.0.0.1  # should show ~50ms RTT

# Remove when done
sudo tc qdisc del dev lo root
```
</details>

<details>
<summary>Hint 4 — Measuring response time with curl</summary>

```bash
curl -o /dev/null -s -w "Total: %{time_total}s\n" http://localhost:8081/static/logo.png
```

Run this twice. The first shows the MISS time (includes 50ms upstream delay). The second shows the HIT time (served from cache, no upstream delay).
</details>

<details>
<summary>Hint 5 — Cache policies for different paths</summary>

```nginx
location /static/ {
    proxy_pass http://127.0.0.1:8080;
    proxy_cache edge_cache;
    proxy_cache_valid 200 24h;
    add_header X-Cache-Status $upstream_cache_status;
}

location /api/health {
    proxy_pass http://127.0.0.1:8080;
    proxy_cache edge_cache;
    proxy_cache_valid 200 10s;
    add_header X-Cache-Status $upstream_cache_status;
}

location /api/orders/ {
    proxy_pass http://127.0.0.1:8080;
    proxy_cache off;
    add_header X-Cache-Status "BYPASS";
}
```
</details>
