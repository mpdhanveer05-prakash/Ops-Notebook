# L19 Practical Assignment — Reference Solution

## C04-L19 · NGINX as a reverse proxy and load balancer

This is the reference solution for the practical assignment. Work through the assignment yourself before reading this.

---

## Directory layout

```
~/nginx-lb-lab/
├── api/
│   ├── app.py
│   ├── requirements.txt
│   └── Dockerfile
├── certs/
│   ├── brewbase.crt
│   └── brewbase.key
├── nginx.conf
└── docker-compose.yml
```

---

## api/app.py

```python
import os
from flask import Flask, jsonify, request

app = Flask(__name__)

@app.route("/orders", methods=["GET", "POST"])
def orders():
    return jsonify({
        "hostname": os.uname().nodename,
        "method": request.method,
        "x_real_ip": request.headers.get("X-Real-IP", "not set"),
        "x_forwarded_for": request.headers.get("X-Forwarded-For", "not set"),
    })

@app.route("/health")
def health():
    return "ok", 200

if __name__ == "__main__":
    app.run(host="0.0.0.0", port=5000)
```

## api/requirements.txt

```
flask==3.0.3
```

## api/Dockerfile

```dockerfile
FROM python:3.12-slim
WORKDIR /app
COPY requirements.txt .
RUN pip install --no-cache-dir -r requirements.txt
COPY app.py .
CMD ["python", "app.py"]
```

---

## Generate the TLS certificate

```bash
mkdir -p certs
openssl req -x509 -newkey rsa:2048 \
  -keyout certs/brewbase.key \
  -out certs/brewbase.crt \
  -days 365 -nodes \
  -subj "/CN=brewbase.test" \
  -addext "subjectAltName=DNS:brewbase.test,DNS:localhost"
```

---

## nginx.conf

```nginx
worker_processes auto;

events {
    worker_connections 1024;
}

http {
    # Shared memory zone for rate limiting (all workers share state)
    limit_req_zone $binary_remote_addr zone=orders_post:10m rate=10r/m;

    # Upstream group with shared health zone
    upstream orders_backend {
        zone orders_zone 64k;
        server orders-api-1:5000;
        server orders-api-2:5000;
        server orders-api-3:5000;
        keepalive 32;
    }

    # Access log format including upstream details
    log_format upstream_log '$remote_addr - $remote_user [$time_local] '
                             '"$request" $status $body_bytes_sent '
                             'upstream=$upstream_addr '
                             'rt=$request_time urt=$upstream_response_time';

    access_log /var/log/nginx/access.log upstream_log;

    # HTTP → HTTPS redirect
    server {
        listen 80;
        server_name brewbase.test localhost;
        return 301 https://$host$request_uri;
    }

    # HTTPS server
    server {
        listen 443 ssl;
        http2 on;
        server_name brewbase.test localhost;

        ssl_certificate     /etc/nginx/certs/brewbase.crt;
        ssl_certificate_key /etc/nginx/certs/brewbase.key;
        ssl_protocols       TLSv1.2 TLSv1.3;
        ssl_ciphers         HIGH:!aNULL:!MD5;
        ssl_session_cache   shared:SSL:10m;
        ssl_session_timeout 10m;

        # Proxy headers
        proxy_set_header Host              $host;
        proxy_set_header X-Real-IP         $remote_addr;
        proxy_set_header X-Forwarded-For   $proxy_add_x_forwarded_for;
        proxy_set_header X-Forwarded-Proto $scheme;

        # POST /orders — rate limited
        location = /orders {
            limit_except GET HEAD OPTIONS {
                limit_req zone=orders_post burst=2 nodelay;
                limit_req_status 429;
            }
            proxy_pass http://orders_backend;
        }

        # Everything else
        location / {
            proxy_pass http://orders_backend;
        }
    }
}
```

---

## docker-compose.yml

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
    depends_on:
      - orders-api-1
      - orders-api-2
      - orders-api-3
    networks: [brewnet]

networks:
  brewnet:
```

---

## Verification commands

```bash
# Start everything
docker compose up -d --build

# Verify round-robin (should cycle through 3 hostnames)
for i in $(seq 1 9); do
  curl -sk https://localhost/orders | python3 -c "import sys,json; d=json.load(sys.stdin); print(d['hostname'])"
done

# Verify forwarding headers are set
curl -sk https://localhost/orders | python3 -m json.tool

# Verify rate limiting (429 appears after the burst)
for i in $(seq 1 15); do
  curl -s -o /dev/null -w "%{http_code}\n" -X POST -k https://localhost/orders
done

# Tear down
docker compose down
```
