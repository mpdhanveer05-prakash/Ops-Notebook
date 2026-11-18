# C04-LAB15 Customers see 'Your connection is not private'

> Lesson: [C04-L15 TLS, certificates and HTTPS](../../lessons/L15_TLS_Certificates_And_HTTPS.md) · Tier: `local-containers` · Cost: free · About 75 minutes · Status: draft (not yet run on a VM or in CI)

## Objective

Build a private certificate authority, issue certificates for `shop.brewbase.test` and `api.brewbase.test`, and serve both over HTTPS from one NGINX container. Verify them as a strict client would. Then a fault script performs a "bad deployment". Using only client-side evidence (`curl` and `openssl s_client`), find the expired certificate, the missing intermediate and the name mismatch, fix them, and write a short incident note. Finally, capture one HTTPS request and decrypt it in Wireshark with a key log.

## Environment and cost

- `ubu1` (Ubuntu Server 24.04) from C04-L02, with internet access for `apt` and for pulling the `nginx:stable-alpine` image (about 20 MB).
- Docker Engine. If `docker --version` fails, install Ubuntu's package with `sudo apt-get install -y docker.io`; C12-L01 shows the official installation from Docker's repository.
- Wireshark on your host computer for Part C.
- Free. Nothing in this lab contacts a real certificate authority; every certificate comes from your own lab CA and is trusted only where you explicitly say so.

## Prerequisites

- Lesson C04-L15 sections 4.5-4.9 and the demonstration in section 7.
- C04-L14 (`curl -v`, HTTP/2) and C04-L11 (ports, TCP).
- Being able to copy a file from `ubu1` to your host (for example `scp`, or a shared folder).

## Tools and versions

| Tool | Version | Notes |
|---|---|---|
| OpenSSL | 3.0.x (Ubuntu 24.04 package) | `openssl version` |
| curl | 8.5.x (Ubuntu 24.04 package), built with OpenSSL | Honours `SSLKEYLOGFILE` |
| Docker Engine | Ubuntu `docker.io` or Docker CE, any current version | Runs one container |
| NGINX | `nginx:stable-alpine` image (1.26 or newer) | `http2 on;` needs NGINX 1.25.1 or newer |
| tcpdump | 4.99.x (Ubuntu 24.04) | Part C |
| Wireshark | 4.x on your host | Part C |

## What you will build

```text
 ubu1 (Ubuntu 24.04)
 ┌────────────────────────────────────────────────────────────────────────────────┐
 │ ~/c04-lab15/                                                                    │
 │   pki/   root.key root.crt  intermediate.key intermediate.crt  <host>.key/.crt  │
 │   tls/   <host>.fullchain.crt  <host>.key   ──mounted read-only──┐              │
 │   nginx/ brewbase.conf                       ──mounted read-only──┤             │
 │                                                                   ▼             │
 │  curl --resolve shop.brewbase.test:8443:127.0.0.1    container c04-lab15-nginx │
 │       --cacert pki/root.crt  ── TLS ──▶ 127.0.0.1:8443 ──▶ :443  server blocks  │
 │                                                         shop.brewbase.test      │
 │                                                         api.brewbase.test       │
 └────────────────────────────────────────────────────────────────────────────────┘
```

The private keys of the CA stay in `pki/` and are never mounted into the container. NGINX only sees what it needs: the full chains and the leaf keys.

## Steps

**Expected outputs:** the OpenSSL outputs below match what was captured while writing the lesson (OpenSSL 3.5.9); the Docker, NGINX and curl outputs are written from the tools' documented behaviour and have not yet been captured on `ubu1`. Small formatting differences are normal.

All commands run on `ubu1` in Bash, from this lab folder (for example `~/DevOps/28_Curriculum_Development/02_Courses/04_Networking/labs/LAB15_Customers_See_Your_Connection_Is_Not_Private` in your copy of the repository).

> **Short on time?** `bash setup.sh` performs all of Part A and then runs `break.sh`, leaving you at the start of Part B. Doing Part A by hand is how you learn the commands, so use the script only if you have done Part A before.

### Part A: a working HTTPS site

#### A1. Tools and work folders

```bash
openssl version; curl --version | head -n 1; docker --version
mkdir -p ~/c04-lab15/{pki,tls,nginx}
cp files/brewbase.conf ~/c04-lab15/nginx/
```

```text
OpenSSL 3.0.13 30 Jan 2024 (Library: OpenSSL 3.0.13 30 Jan 2024)
curl 8.5.0 (x86_64-pc-linux-gnu) libcurl/8.5.0 OpenSSL/3.0.13 ...
Docker version 2x.y.z, build ...
```

Illustrative: your patch versions will differ. What matters is that curl says `OpenSSL/3.x` (so it honours `SSLKEYLOGFILE` in Part C). If `docker` is "command not found", run `sudo apt-get install -y docker.io` and try again. Read `files/brewbase.conf`: two `server` blocks on the same port, one per name, each pointing at a full-chain file and a key.

#### A2. Create the lab CA

These are the commands from lesson section 7.1, writing into `~/c04-lab15/pki`:

```bash
cd ~/c04-lab15/pki
LAB=~/DevOps/28_Curriculum_Development/02_Courses/04_Networking/labs/LAB15_Customers_See_Your_Connection_Is_Not_Private  # adjust to your copy
openssl genpkey -algorithm EC -pkeyopt ec_paramgen_curve:P-256 -out root.key
openssl req -x509 -new -config "$LAB/files/root-ca.cnf" -key root.key -sha256 -days 3650 -out root.crt
openssl genpkey -algorithm EC -pkeyopt ec_paramgen_curve:P-256 -out intermediate.key
openssl req -new -key intermediate.key -subj "/O=Brewbase Lab/CN=Brewbase Lab Issuing CA 1" -out intermediate.csr
openssl x509 -req -in intermediate.csr -CA root.crt -CAkey root.key -CAcreateserial \
  -days 1825 -sha256 -extfile "$LAB/files/intermediate.ext" -out intermediate.crt
chmod 600 *.key
openssl x509 -in intermediate.crt -noout -subject -issuer -ext basicConstraints
```

```text
Certificate request self-signature ok
subject=O=Brewbase Lab, CN=Brewbase Lab Issuing CA 1
subject=O=Brewbase Lab, CN=Brewbase Lab Issuing CA 1
issuer=O=Brewbase Lab, CN=Brewbase Lab Root CA
X509v3 Basic Constraints: critical
    CA:TRUE, pathlen:0
```

**Why:** the root signs only the intermediate; the intermediate signs the sites. `CA:TRUE, pathlen:0` means "may sign leaves, not other CAs".

#### A3. Issue a certificate per site

```bash
for host in shop.brewbase.test api.brewbase.test; do
  printf 'basicConstraints = critical, CA:FALSE\nkeyUsage = critical, digitalSignature\nextendedKeyUsage = serverAuth\nsubjectKeyIdentifier = hash\nauthorityKeyIdentifier = keyid:always\nsubjectAltName = DNS:%s\n' "$host" > "$host.ext"
  openssl genpkey -algorithm EC -pkeyopt ec_paramgen_curve:P-256 -out "$host.key"
  openssl req -new -key "$host.key" -subj "/CN=$host" -out "$host.csr"
  openssl x509 -req -in "$host.csr" -CA intermediate.crt -CAkey intermediate.key -CAcreateserial \
    -days 30 -sha256 -extfile "$host.ext" -out "$host.crt"
  cat "$host.crt" intermediate.crt > ../tls/"$host".fullchain.crt
  install -m 600 "$host.key" ../tls/"$host".key
done
grep -c 'BEGIN CERTIFICATE' ../tls/*.fullchain.crt
```

```text
../tls/api.brewbase.test.fullchain.crt:2
../tls/shop.brewbase.test.fullchain.crt:2
```

(The loop also prints a `... signature ok` / `subject=` pair per site.) Each full chain holds two certificates: leaf first, then the intermediate. **Why 30 days?** Short lifetimes are where the industry is heading (lesson section 4.11); a lab certificate should be short-lived too.

#### A4. Start NGINX and test as a strict client

```bash
docker run -d --name c04-lab15-nginx -p 127.0.0.1:8443:443 \
  -v ~/c04-lab15/nginx:/etc/nginx/conf.d:ro -v ~/c04-lab15/tls:/etc/nginx/tls:ro nginx:stable-alpine
curl --resolve shop.brewbase.test:8443:127.0.0.1 --cacert ~/c04-lab15/pki/root.crt https://shop.brewbase.test:8443/
curl --resolve api.brewbase.test:8443:127.0.0.1 --cacert ~/c04-lab15/pki/root.crt https://api.brewbase.test:8443/
```

```text
Brewbase shop: order-ahead is open
{"service":"orders-api","status":"ok"}
```

(Use `sudo docker` if your user is not in the `docker` group; C12 explains that group and why membership is equivalent to root.) `--resolve` maps the name to 127.0.0.1 without touching DNS, so SNI and the name check use the real name. `--cacert` makes the lab root the **only** trusted root for this command. Never add `-k`.

Now look at the handshake:

```bash
echo | openssl s_client -connect 127.0.0.1:8443 -servername shop.brewbase.test \
  -CAfile ~/c04-lab15/pki/root.crt -alpn h2 2>/dev/null | grep -E '^ [0-9] s:|^Verif|^Protocol|^ALPN|Temp Key'
curl -sI --resolve shop.brewbase.test:8443:127.0.0.1 --cacert ~/c04-lab15/pki/root.crt https://shop.brewbase.test:8443/ | grep -i -E '^HTTP|strict'
```

```text
 0 s:CN = shop.brewbase.test
 1 s:O = Brewbase Lab, CN = Brewbase Lab Issuing CA 1
Server Temp Key: X25519, 253 bits
Verification: OK
Protocol: TLSv1.3
ALPN protocol: h2
HTTP/2 200
strict-transport-security: max-age=300
```

Two certificates sent, verification OK, TLS 1.3, HTTP/2 agreed through ALPN, HSTS present. (OpenSSL 3.0 prints subjects with spaces around `=`; 3.5 does not.) **This is the healthy baseline. Save it**: comparing against a known-good output is the fastest way to diagnose the broken state.

### Part B: the bad deployment

```bash
bash break.sh
```

```text
Part B: a new certificate deployment just went out. Customers are reporting browser warnings.
```

Don't read `break.sh` yet. Work only from what a client sees.

#### B1. Reproduce what customers see

```bash
for h in shop.brewbase.test api.brewbase.test; do
  echo "== $h"
  curl -sS -o /dev/null --resolve "$h:8443:127.0.0.1" --cacert ~/c04-lab15/pki/root.crt "https://$h:8443/"
done
```

```text
== shop.brewbase.test
curl: (60) SSL certificate problem: unable to get local issuer certificate
== api.brewbase.test
curl: (60) SSL: no alternative certificate subject name matches target host name 'api.brewbase.test'
```

Two different messages, so at least two different faults. Write both messages down in `~/c04-lab15/notes.txt` now, word for word: the exact text is your best search term and your evidence.

#### B2. Diagnose shop.brewbase.test

"Unable to get local issuer certificate" means the client could not build a chain from the leaf to a root it trusts. Either the root is not trusted, or a link in the middle is missing. Ask the server what it sends:

```bash
echo | openssl s_client -connect 127.0.0.1:8443 -servername shop.brewbase.test -showcerts \
  -CAfile ~/c04-lab15/pki/root.crt 2>/dev/null | grep -E '^ [0-9] |verify error|Verify return'
```

Compare the chain lines with your healthy baseline from A4. How many certificates are listed now? What is the issuer (`i:`) of certificate 0, and is that certificate present anywhere in the list? Then read the dates of what is served:

```bash
echo | openssl s_client -connect 127.0.0.1:8443 -servername shop.brewbase.test 2>/dev/null \
  | openssl x509 -noout -subject -issuer -dates
```

Compare `notAfter` with `date -u`. Expect to find **two** problems on this site. Clients report the chain problem first because they cannot even reach the date check on a chain they cannot build; fix one, retest, and the second message appears.

**Fix:** issue a fresh leaf from your intermediate (repeat the A3 commands for this one host only) and deploy the **full chain**. Then make NGINX re-read the files:

```bash
docker exec c04-lab15-nginx nginx -t
docker exec c04-lab15-nginx nginx -s reload
```

```text
nginx: the configuration file /etc/nginx/nginx.conf syntax is ok
nginx: configuration file /etc/nginx/nginx.conf test is successful
```

Rerun B1 for the shop. Until NGINX reloads, it keeps serving the old certificate from memory.

#### B3. Diagnose api.brewbase.test

"No alternative certificate subject name matches" means the chain and dates were fine but the **SAN** does not contain the name the client asked for.

```bash
echo | openssl s_client -connect 127.0.0.1:8443 -servername api.brewbase.test 2>/dev/null \
  | openssl x509 -noout -subject -ext subjectAltName
```

Which name was the certificate issued for? Re-issue the API certificate with the correct SAN (A3 commands for `api.brewbase.test`; check the `.ext` file before signing), deploy the full chain, test the configuration and reload.

#### B4. Prove the fix and write the note

Rerun B1 (both lines must print nothing, because `-o /dev/null` hides the body and `-sS` shows only errors), then repeat the `s_client` command from A4 for both names. Finish `~/c04-lab15/notes.txt` with: the two original error messages, what you found for each site (mention the intermediate or issuer, the expiry and the name mismatch), the fix, and one prevention measure per fault.

### Part C: decrypt your own session in Wireshark

Capture one request on `ubu1` while curl writes its session secrets to a key log:

```bash
sudo tcpdump -i any -U -Z root -w ~/c04-lab15/shop.pcap 'tcp port 8443 or tcp port 443' &
sleep 2
SSLKEYLOGFILE=~/c04-lab15/keys.log curl -sS -o /dev/null --http2 \
  --resolve shop.brewbase.test:8443:127.0.0.1 --cacert ~/c04-lab15/pki/root.crt https://shop.brewbase.test:8443/
sleep 2
sudo pkill -INT -x tcpdump
sudo chown "$USER:" ~/c04-lab15/shop.pcap
grep -c SECRET ~/c04-lab15/keys.log
```

```text
tcpdump: data link type LINUX_SLL2
tcpdump: listening on any, link-type LINUX_SLL2 (Linux cooked v2), snapshot length 262144 bytes
5
```

(`tcpdump` also prints a packet count when it stops. `-i any` captures on every interface, so you see both the loopback leg and the leg inside Docker's bridge; both carry the same TLS session. `-Z root` stops tcpdump dropping privileges before it writes into your home folder.)

On your **host**: copy `shop.pcap` and `keys.log` from `ubu1` (for example `scp ubu1:c04-lab15/shop.pcap ubu1:c04-lab15/keys.log .`), then in Wireshark:

1. Open `shop.pcap`. With display filter `tls` you see Client Hello, Server Hello, and then only "Application Data".
2. Expand the Client Hello: find the `server_name` (SNI) and `application_layer_protocol_negotiation` (ALPN) extensions. They are readable because the ClientHello is not encrypted.
3. Edit → Preferences → Protocols → TLS → **(Pre)-Master-Secret log filename**: choose `keys.log`. Click OK.
4. The "Application Data" records now decode as HTTP/2: filter `http2` and find the `:path /` request and the `200` response, plus the `strict-transport-security` header. If port 8443 is not decoded as TLS, use Analyze → Decode As → TCP port 8443 → TLS.

Delete `keys.log` from your host when you are done: it decrypts that session for anyone who has it.

## Validation

```bash
bash check.sh
```

`check.sh` connects to both names as a strict client and prints one `PASS`/`FAIL` line per check: HTTPS with only the lab root trusted returns 200; the server sends exactly two certificates; the served leaf is valid for at least seven more days; the SAN contains the host name; TLS 1.3 with ALPN `h2`; an HSTS header; then that `keys.log` contains TLS 1.3 secrets, that `shop.pcap` is not empty, and that `notes.txt` mentions the intermediate, the expiry and the name mismatch. It exits 0 only if everything passes. After `setup.sh` (or `break.sh`) it **fails**; after your fix and Part C it passes.

## Troubleshooting

| Symptom | Cause | Fix |
|---|---|---|
| `docker: permission denied while trying to connect to the Docker daemon socket` | Your user is not in the `docker` group | Use `sudo docker ...`, or add yourself to the group and log in again (C12 explains the risk) |
| `docker: ... port is already allocated` | Something already listens on 127.0.0.1:8443, or an old lab container exists | `docker rm -f c04-lab15-nginx`; `sudo ss -ltnp 'sport = :8443'` |
| `curl: (7) Failed to connect to shop.brewbase.test port 8443` | Container not running or NGINX failed to start | `docker ps -a`; `docker logs c04-lab15-nginx` (look for `cannot load certificate`) |
| `nginx: [emerg] cannot load certificate ... No such file` | File name in `brewbase.conf` does not match the file in `~/c04-lab15/tls` | Fix the name; remember paths are as seen *inside* the container (`/etc/nginx/tls/...`) |
| `key values mismatch` in `nginx -t` | The key file does not belong to the certificate (you made a new key but kept the old certificate, or the reverse) | Compare `openssl x509 -noout -pubkey -in leaf.crt` with `openssl pkey -pubout -in leaf.key`; they must be identical |
| Still the old error after fixing files | NGINX not reloaded | `docker exec c04-lab15-nginx nginx -s reload` |
| `curl: (60) ... self-signed certificate in certificate chain` | You put the root into the full chain and the client does not trust that root, or you used the wrong `--cacert` | Serve leaf + intermediate only; point `--cacert` at `~/c04-lab15/pki/root.crt` |
| Wireshark shows no HTTP/2 after loading the key log | Wrong key log, capture started after the handshake, or port not decoded as TLS | Re-capture with tcpdump started first; use Decode As for 8443 |

## Cleanup

```bash
bash cleanup.sh
bash check.sh --cleaned
```

This removes the container and `~/c04-lab15`, including all keys and the key log. The `nginx:stable-alpine` image stays; `docker rmi nginx:stable-alpine` removes it.

## Stretch goals

1. Add `www.shop.brewbase.test` as a second SAN on the shop certificate and prove both names work.
2. Write a one-line expiry probe for both names that prints days remaining (hint: `openssl x509 -enddate`, `date -d`), the start of the lesson's practical assignment.
3. Add your lab root to the VM's trust store (`sudo cp ~/c04-lab15/pki/root.crt /usr/local/share/ca-certificates/brewbase-lab.crt && sudo update-ca-certificates`), show that `curl` works without `--cacert`, then **remove it again** (delete the file and run `sudo update-ca-certificates --fresh`). Discuss why trusting a lab root on a real machine is risky.
4. Configure NGINX to require client certificates for the API (`ssl_verify_client on; ssl_client_certificate ...`), issue a client certificate with `extendedKeyUsage = clientAuth`, and call the API with `curl --cert --key`: mutual TLS in practice.
