#!/usr/bin/env bash
# C04-LAB19 setup. Ubuntu Server 24.04 (the course VM ubu1) with Docker Engine and Compose v2 (installed in C04-L14).
# Run as a user who can use docker (member of the docker group), or with sudo.
#   1. copies the lab files to ~/c04-lab19 (or $LAB_DIR)
#   2. creates a lab certificate authority and a certificate for shop.brewbase.test (kept if they already exist)
#   3. starts the STARTING state: three orders-api replicas and NGINX on plain HTTP,
#      with every API request hard-wired to orders-1
# Safe to run again: it resets nginx/conf.d/brewbase.conf to the starting version.
set -euo pipefail

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
work="${LAB_DIR:-$HOME/c04-lab19}"

need() { command -v "$1" >/dev/null 2>&1 || { echo "ERROR: '$1' is not installed. $2" >&2; exit 1; }; }
need docker "Install Docker Engine as in C04-L14."
need curl "sudo apt-get install -y curl"
need openssl "sudo apt-get install -y openssl"
need python3 "python3 is part of Ubuntu 24.04."
docker compose version >/dev/null 2>&1 || { echo "ERROR: the Compose v2 plugin is missing (docker compose version fails)." >&2; exit 1; }
docker info >/dev/null 2>&1 || { echo "ERROR: cannot talk to the Docker daemon. Add yourself to the docker group (then log in again) or use sudo." >&2; exit 1; }

mkdir -p "$work/nginx/conf.d" "$work/certs"
cp -r "$here/files/compose.yaml" "$here/files/orders-api" "$here/files/web" "$here/files/load.sh" "$work/"
cp "$here/files/nginx/conf.d/brewbase.conf" "$work/nginx/conf.d/brewbase.conf"

# A private lab CA and a server certificate signed by it (C04-L15 explains every option).
cd "$work/certs"
if [[ ! -s ca.crt || ! -s shop.brewbase.test.crt ]]; then
  cat >ca.cnf <<'CNF'
[req]
distinguished_name = dn
x509_extensions    = v3_ca
prompt             = no
[dn]
CN = Brewbase Lab CA C04
[v3_ca]
basicConstraints     = critical,CA:TRUE
keyUsage             = critical,keyCertSign,cRLSign
subjectKeyIdentifier = hash
CNF
  cat >leaf.ext <<'EXT'
subjectAltName   = DNS:shop.brewbase.test
basicConstraints = critical,CA:FALSE
keyUsage         = critical,digitalSignature,keyEncipherment
extendedKeyUsage = serverAuth
EXT
  openssl req -x509 -config ca.cnf -newkey rsa:2048 -nodes -keyout ca.key -out ca.crt -days 30 2>/dev/null
  openssl req -newkey rsa:2048 -nodes -keyout shop.brewbase.test.key -out shop.brewbase.test.csr \
    -subj "/CN=shop.brewbase.test" 2>/dev/null
  openssl x509 -req -in shop.brewbase.test.csr -CA ca.crt -CAkey ca.key -CAcreateserial \
    -out shop.brewbase.test.crt -days 30 -extfile leaf.ext 2>/dev/null
fi
openssl verify -CAfile ca.crt shop.brewbase.test.crt >/dev/null

cd "$work"
docker compose up -d --quiet-pull
docker compose restart nginx >/dev/null        # pick up the reset starting configuration

for _ in $(seq 60); do
  if curl -fsS -o /dev/null -H 'Host: shop.brewbase.test' http://127.0.0.1:8080/api/healthz 2>/dev/null; then
    break
  fi
  sleep 1
done
curl -fsS -o /dev/null -H 'Host: shop.brewbase.test' http://127.0.0.1:8080/api/healthz \
  || { echo "ERROR: NGINX did not answer on port 8080; see: docker compose -f $work/compose.yaml logs" >&2; exit 1; }

cat <<MSG
Starting state is up in $work:
  http://127.0.0.1:8080 (Host shop.brewbase.test) -> NGINX -> orders-1 only
Work through the README steps, then run: bash check.sh
MSG
