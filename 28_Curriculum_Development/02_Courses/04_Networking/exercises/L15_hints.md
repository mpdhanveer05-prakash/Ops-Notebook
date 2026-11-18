# L15 Practical Assignment — Hints

## C04-L15 · TLS, certificates and HTTPS

Work through the hints in order. Try each step on your own before opening the next hint level.

---

### Step 1 — Create the root CA

<details>
<summary>Hint 1.1 — What you need</summary>

You need a root CA key (kept offline in real life) and a self-signed root certificate that marks itself as a CA using the `basicConstraints` extension. For this lab, a 2048-bit RSA key and a 10-year validity is fine.
</details>

<details>
<summary>Hint 1.2 — OpenSSL command</summary>

```bash
mkdir -p ~/tls-chain-lab && cd ~/tls-chain-lab

openssl req -x509 -newkey rsa:4096 -nodes \
  -keyout root-ca.key \
  -out root-ca.crt \
  -days 3650 \
  -subj "/CN=Brewbase Root CA" \
  -addext "basicConstraints=critical,CA:TRUE,pathlen:1" \
  -addext "keyUsage=critical,keyCertSign,cRLSign"
```

Verify: `openssl x509 -noout -text -in root-ca.crt | grep -A2 "Basic Constraints"`
</details>

---

### Step 2 — Create the intermediate CA

<details>
<summary>Hint 2.1 — Two-step process</summary>

For the intermediate you need to: (1) generate a key and CSR, then (2) sign the CSR with the root CA. The intermediate must also have `CA:TRUE` but with `pathlen:0` so it cannot sign further CAs.
</details>

<details>
<summary>Hint 2.2 — Generate key and CSR</summary>

```bash
openssl genrsa -out intermediate-ca.key 4096

openssl req -new \
  -key intermediate-ca.key \
  -out intermediate-ca.csr \
  -subj "/CN=Brewbase Intermediate CA"
```
</details>

<details>
<summary>Hint 2.3 — Sign with the root CA</summary>

```bash
openssl x509 -req \
  -in intermediate-ca.csr \
  -CA root-ca.crt -CAkey root-ca.key \
  -CAcreateserial \
  -out intermediate-ca.crt \
  -days 1825 \
  -extfile <(printf "basicConstraints=critical,CA:TRUE,pathlen:0\nkeyUsage=critical,keyCertSign,cRLSign\n")
```
</details>

---

### Step 3 — Create the leaf certificate

<details>
<summary>Hint 3.1 — SAN is required</summary>

Modern TLS clients ignore `commonName` for hostname validation. You must include the SAN extension. Use `-addext` or an extension config file.
</details>

<details>
<summary>Hint 3.2 — Generate key and CSR</summary>

```bash
openssl genrsa -out shop.brewbase.test.key 2048

openssl req -new \
  -key shop.brewbase.test.key \
  -out shop.brewbase.test.csr \
  -subj "/CN=shop.brewbase.test"
```
</details>

<details>
<summary>Hint 3.3 — Sign with the intermediate CA</summary>

```bash
openssl x509 -req \
  -in shop.brewbase.test.csr \
  -CA intermediate-ca.crt -CAkey intermediate-ca.key \
  -CAcreateserial \
  -out shop.brewbase.test.crt \
  -days 90 \
  -extfile <(printf "basicConstraints=CA:FALSE\nsubjectAltName=DNS:shop.brewbase.test,DNS:www.brewbase.test\n")
```
</details>

---

### Step 4 — Build the chain bundle

<details>
<summary>Hint 4.1 — Order matters</summary>

The bundle must have the leaf certificate first, then the intermediate. The root CA is NOT included in the bundle — it is in the client's trust store, not served by the server.
</details>

<details>
<summary>Hint 4.2 — Concatenate</summary>

```bash
cat shop.brewbase.test.crt intermediate-ca.crt > fullchain.pem
```

Verify the chain: `openssl verify -CAfile root-ca.crt -untrusted intermediate-ca.crt shop.brewbase.test.crt`
Should print: `shop.brewbase.test.crt: OK`
</details>

---

### Step 5 — Configure NGINX

<details>
<summary>Hint 5.1 — Minimal nginx.conf</summary>

```nginx
events {}
http {
    server {
        listen 443 ssl;
        server_name shop.brewbase.test localhost;

        ssl_certificate     /certs/fullchain.pem;
        ssl_certificate_key /certs/shop.brewbase.test.key;
        ssl_protocols       TLSv1.2 TLSv1.3;

        location / {
            return 200 "Brewbase shop\n";
            add_header Content-Type text/plain;
        }
    }
}
```
</details>

<details>
<summary>Hint 5.2 — Docker run command</summary>

```bash
docker run -d --name tls-lab \
  -p 443:443 \
  -v "$(pwd)/fullchain.pem:/certs/fullchain.pem:ro" \
  -v "$(pwd)/shop.brewbase.test.key:/certs/shop.brewbase.test.key:ro" \
  -v "$(pwd)/nginx.conf:/etc/nginx/nginx.conf:ro" \
  nginx:stable-alpine
```
</details>

---

### Step 6 — Verify with openssl s_client

<details>
<summary>Hint 6.1 — Command and expected output</summary>

```bash
openssl s_client -connect localhost:443 \
  -CAfile root-ca.crt \
  -verify_return_error \
  -servername shop.brewbase.test
```

Look for:
- `depth=2 CN=Brewbase Root CA`
- `depth=1 CN=Brewbase Intermediate CA`
- `depth=0 CN=shop.brewbase.test`
- `Verify return code: 0 (ok)`
</details>

---

### Step 7 — Verify with curl

<details>
<summary>Hint 7.1 — Using --cacert and --resolve</summary>

```bash
# Using --resolve to map the hostname to localhost
curl --cacert root-ca.crt \
     --resolve shop.brewbase.test:443:127.0.0.1 \
     https://shop.brewbase.test/

# Without --cacert should fail (exit code 60)
curl --resolve shop.brewbase.test:443:127.0.0.1 \
     https://shop.brewbase.test/ 2>&1 | grep "curl: (60)"
```
</details>
