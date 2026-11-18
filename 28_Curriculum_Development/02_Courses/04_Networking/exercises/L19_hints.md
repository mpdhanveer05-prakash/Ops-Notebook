# L19 Practical Assignment — Hints

## C04-L19 · NGINX as a reverse proxy and load balancer

Work through the hints in order. Try each step on your own before opening the next hint level.

---

### Step 1 — Create the backend service

<details>
<summary>Hint 1.1 — What the service needs to do</summary>

The backend just needs to respond to `GET /orders` and `POST /orders` and return its hostname so you can verify load balancing. A five-line Flask or Python `http.server` app is enough.
</details>

<details>
<summary>Hint 1.2 — Minimal Flask app</summary>

```python
import os
from flask import Flask, jsonify, request

app = Flask(__name__)

@app.route("/orders", methods=["GET", "POST"])
def orders():
    return jsonify({"hostname": os.uname().nodename, "method": request.method})

if __name__ == "__main__":
    app.run(host="0.0.0.0", port=5000)
```

Build this into a small Docker image based on `python:3.12-slim`.
</details>

---

### Step 2 — Docker Compose with three replicas

<details>
<summary>Hint 2.1 — Naming the replicas</summary>

Use distinct service names (`orders-api-1`, `orders-api-2`, `orders-api-3`) rather than the `deploy.replicas` key so you get predictable container names for the NGINX upstream block.
</details>

<details>
<summary>Hint 2.2 — Compose structure</summary>

```yaml
services:
  orders-api-1:
    build: ./api
    networks: [brewnet]
  orders-api-2:
    build: ./api
    networks: [brewnet]
  orders-api-3:
    build: ./api
    networks: [brewnet]
  nginx:
    image: nginx:1.28-alpine
    ports:
      - "80:80"
      - "443:443"
    volumes:
      - ./nginx.conf:/etc/nginx/nginx.conf:ro
      - ./certs:/etc/nginx/certs:ro
    networks: [brewnet]
networks:
  brewnet:
```
</details>

---

### Step 3 — Round-robin upstream

<details>
<summary>Hint 3.1 — Upstream block</summary>

Inside the `http` context in `nginx.conf`:

```nginx
upstream orders_backend {
    zone orders_zone 64k;
    server orders-api-1:5000;
    server orders-api-2:5000;
    server orders-api-3:5000;
}
```

The `zone` directive is required for shared health state.
</details>

<details>
<summary>Hint 3.2 — Verifying round-robin</summary>

```bash
for i in $(seq 1 9); do curl -s http://localhost/orders | python3 -c "import sys,json; print(json.load(sys.stdin)['hostname'])"; done
```

You should see each of the three hostnames three times (in some order).
</details>

---

### Step 4 — Forwarding headers

<details>
<summary>Hint 4.1 — The four headers</summary>

In the `location /` block:

```nginx
proxy_set_header Host              $host;
proxy_set_header X-Real-IP         $remote_addr;
proxy_set_header X-Forwarded-For   $proxy_add_x_forwarded_for;
proxy_set_header X-Forwarded-Proto $scheme;
```
</details>

---

### Step 5 — TLS termination

<details>
<summary>Hint 5.1 — Generating a self-signed certificate</summary>

```bash
openssl req -x509 -newkey rsa:2048 \
  -keyout certs/brewbase.key \
  -out certs/brewbase.crt \
  -days 365 -nodes \
  -subj "/CN=brewbase.test" \
  -addext "subjectAltName=DNS:brewbase.test"
```
</details>

<details>
<summary>Hint 5.2 — NGINX HTTPS server block</summary>

```nginx
server {
    listen 443 ssl;
    http2 on;
    server_name brewbase.test;

    ssl_certificate     /etc/nginx/certs/brewbase.crt;
    ssl_certificate_key /etc/nginx/certs/brewbase.key;
    ssl_protocols       TLSv1.2 TLSv1.3;

    location / {
        proxy_pass http://orders_backend;
        # ... forwarding headers ...
    }
}

server {
    listen 80;
    server_name brewbase.test;
    return 301 https://$host$request_uri;
}
```
</details>

---

### Step 6 — Rate limiting POST /orders

<details>
<summary>Hint 6.1 — Defining the zone</summary>

At the top of the `http` context:

```nginx
limit_req_zone $binary_remote_addr zone=orders_post:10m rate=10r/m;
```
</details>

<details>
<summary>Hint 6.2 — Applying the limit to POST requests only</summary>

```nginx
location = /orders {
    limit_except GET HEAD {
        limit_req zone=orders_post burst=2 nodelay;
        limit_req_status 429;
        proxy_pass http://orders_backend;
    }
    proxy_pass http://orders_backend;
}
```
</details>

<details>
<summary>Hint 6.3 — Testing the rate limit</summary>

```bash
for i in $(seq 1 15); do
  curl -s -o /dev/null -w "%{http_code}\n" -X POST -k https://brewbase.test/orders
done
```

The first 12 (10 rate + 2 burst) should return 200; subsequent ones should return 429.
</details>
