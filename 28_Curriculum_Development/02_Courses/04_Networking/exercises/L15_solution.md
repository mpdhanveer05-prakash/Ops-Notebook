# L15 Practical Assignment — Reference Solution

## C04-L15 · TLS, certificates and HTTPS

This is the reference solution for the practical assignment. Work through the assignment yourself before reading this.

---

## Directory layout

```
~/tls-chain-lab/
├── root-ca.key            # Root CA private key (keep offline in real life)
├── root-ca.crt            # Root CA certificate (self-signed)
├── root-ca.srl            # Root CA serial number file
├── intermediate-ca.key    # Intermediate CA private key
├── intermediate-ca.csr    # Intermediate CA CSR
├── intermediate-ca.crt    # Intermediate CA certificate
├── intermediate-ca.srl    # Intermediate CA serial number file
├── shop.brewbase.test.key # Leaf certificate private key
├── shop.brewbase.test.csr # Leaf CSR
├── shop.brewbase.test.crt # Leaf certificate
├── fullchain.pem          # leaf + intermediate (served by NGINX)
└── nginx.conf
```

---

## Full build script

```bash
#!/usr/bin/env bash
set -euo pipefail

WORKDIR=~/tls-chain-lab
mkdir -p "$WORKDIR" && cd "$WORKDIR"

# ── 1. Root CA ────────────────────────────────────────────────────────────────
openssl req -x509 -newkey rsa:4096 -nodes \
  -keyout root-ca.key \
  -out root-ca.crt \
  -days 3650 \
  -subj "/CN=Brewbase Root CA" \
  -addext "basicConstraints=critical,CA:TRUE,pathlen:1" \
  -addext "keyUsage=critical,keyCertSign,cRLSign"

echo "Root CA created."
openssl x509 -noout -subject -dates -in root-ca.crt

# ── 2. Intermediate CA ────────────────────────────────────────────────────────
openssl genrsa -out intermediate-ca.key 4096

openssl req -new \
  -key intermediate-ca.key \
  -out intermediate-ca.csr \
  -subj "/CN=Brewbase Intermediate CA"

openssl x509 -req \
  -in intermediate-ca.csr \
  -CA root-ca.crt -CAkey root-ca.key \
  -CAcreateserial \
  -out intermediate-ca.crt \
  -days 1825 \
  -extfile <(printf "basicConstraints=critical,CA:TRUE,pathlen:0\nkeyUsage=critical,keyCertSign,cRLSign\n")

echo "Intermediate CA created."
openssl x509 -noout -subject -dates -in intermediate-ca.crt

# ── 3. Leaf certificate ───────────────────────────────────────────────────────
openssl genrsa -out shop.brewbase.test.key 2048

openssl req -new \
  -key shop.brewbase.test.key \
  -out shop.brewbase.test.csr \
  -subj "/CN=shop.brewbase.test"

openssl x509 -req \
  -in shop.brewbase.test.csr \
  -CA intermediate-ca.crt -CAkey intermediate-ca.key \
  -CAcreateserial \
  -out shop.brewbase.test.crt \
  -days 90 \
  -extfile <(printf "basicConstraints=CA:FALSE\nsubjectAltName=DNS:shop.brewbase.test,DNS:www.brewbase.test\n")

echo "Leaf certificate created."
openssl x509 -noout -subject -dates -ext subjectAltName -in shop.brewbase.test.crt

# ── 4. Chain bundle ───────────────────────────────────────────────────────────
cat shop.brewbase.test.crt intermediate-ca.crt > fullchain.pem
echo "Chain bundle created: $(grep -c 'BEGIN CERTIFICATE' fullchain.pem) certificates"

# ── 5. Verify offline ─────────────────────────────────────────────────────────
openssl verify -CAfile root-ca.crt -untrusted intermediate-ca.crt shop.brewbase.test.crt

echo "All done."
```

---

## nginx.conf

```nginx
events { worker_connections 256; }

http {
    server {
        listen 443 ssl;
        server_name shop.brewbase.test localhost;

        ssl_certificate     /certs/fullchain.pem;
        ssl_certificate_key /certs/shop.brewbase.test.key;
        ssl_protocols       TLSv1.2 TLSv1.3;
        ssl_ciphers         HIGH:!aNULL:!MD5;

        location / {
            return 200 "Brewbase shop — TLS chain lab\n";
            add_header Content-Type text/plain;
        }
    }
}
```

---

## Run NGINX

```bash
cd ~/tls-chain-lab

docker run -d --name tls-chain-lab \
  -p 443:443 \
  -v "$(pwd)/fullchain.pem:/certs/fullchain.pem:ro" \
  -v "$(pwd)/shop.brewbase.test.key:/certs/shop.brewbase.test.key:ro" \
  -v "$(pwd)/nginx.conf:/etc/nginx/nginx.conf:ro" \
  nginx:stable-alpine
```

---

## Verification

```bash
# Check all three depths and verify return code 0
openssl s_client -connect localhost:443 \
  -CAfile root-ca.crt \
  -verify_return_error \
  -servername shop.brewbase.test </dev/null 2>&1 | \
  grep -E "depth|Verify return"

# Expected:
# depth=2 CN=Brewbase Root CA
# verify return:1
# depth=1 CN=Brewbase Intermediate CA
# verify return:1
# depth=0 CN=shop.brewbase.test
# verify return:1
# Verify return code: 0 (ok)

# curl with CA cert (should succeed — HTTP 200)
curl -v --cacert root-ca.crt \
     --resolve shop.brewbase.test:443:127.0.0.1 \
     https://shop.brewbase.test/

# curl without CA cert (should fail — exit code 60)
curl --resolve shop.brewbase.test:443:127.0.0.1 \
     https://shop.brewbase.test/ 2>&1; echo "exit: $?"

# Confirm SANs
openssl x509 -noout -ext subjectAltName -in shop.brewbase.test.crt
# Expected: DNS:shop.brewbase.test, DNS:www.brewbase.test
```

---

## Clean up

```bash
docker rm -f tls-chain-lab
rm -rf ~/tls-chain-lab
```
