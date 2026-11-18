#!/usr/bin/env bash
# C04-LAB15 helper functions, sourced by setup.sh, break.sh, solution.sh, check.sh and cleanup.sh.
# They wrap the same openssl and docker commands the README asks you to type, so the scripts and the
# learner do exactly the same thing. Nothing here talks to a real certificate authority: the CA is private.

WORK="${WORK:-$HOME/c04-lab15}"   # work folder for keys, certificates, NGINX config, capture and notes
PKI="$WORK/pki"                   # CA and leaf keys/certificates (never mounted into the container)
TLS="$WORK/tls"                   # only what NGINX needs: full chains and leaf keys (mounted read-only)
CONF="$WORK/nginx"                # NGINX server blocks (mounted read-only at /etc/nginx/conf.d)
CONTAINER="c04-lab15-nginx"
IMAGE="nginx:stable-alpine"
PORT=8443                         # published on 127.0.0.1 only; the container listens on 443
HOSTS=(shop.brewbase.test api.brewbase.test)

# dk: run docker directly if this user may, otherwise through sudo.
dk() {
  if docker info > /dev/null 2>&1; then docker "$@"; else sudo docker "$@"; fi
}

newkey() { openssl genpkey -algorithm EC -pkeyopt ec_paramgen_curve:P-256 -out "$1" 2> /dev/null; chmod 600 "$1"; }

# make_ca: a root CA (10 years) and an intermediate "issuing" CA (5 years) signed by it. Skips if present.
make_ca() {
  local files
  files="$(dirname "${BASH_SOURCE[0]}")"
  mkdir -p "$PKI"
  [[ -f $PKI/root.crt && -f $PKI/intermediate.crt ]] && return 0
  newkey "$PKI/root.key"
  openssl req -x509 -new -config "$files/root-ca.cnf" -key "$PKI/root.key" -sha256 -days 3650 -out "$PKI/root.crt"
  newkey "$PKI/intermediate.key"
  openssl req -new -key "$PKI/intermediate.key" -subj "/O=Brewbase Lab/CN=Brewbase Lab Issuing CA 1" \
    -out "$PKI/intermediate.csr"
  openssl x509 -req -in "$PKI/intermediate.csr" -CA "$PKI/root.crt" -CAkey "$PKI/root.key" -CAcreateserial \
    -days 1825 -sha256 -extfile "$files/intermediate.ext" -out "$PKI/intermediate.crt" 2> /dev/null
}

# leaf_ext FILE NAME: extensions for a TLS server certificate whose SAN is DNS:NAME.
leaf_ext() {
  printf 'basicConstraints = critical, CA:FALSE\nkeyUsage = critical, digitalSignature\nextendedKeyUsage = serverAuth\nsubjectKeyIdentifier = hash\nauthorityKeyIdentifier = keyid:always\nsubjectAltName = DNS:%s\n' "$2" > "$1"
}

# issue_leaf HOST [DAYS] [NAME]: key (kept if it exists), CSR and certificate signed by the intermediate.
# Files are named after HOST; the subject CN and SAN use NAME (default: HOST).
issue_leaf() {
  local host=$1 days=${2:-30} name=${3:-$1}
  [[ -f $PKI/$host.key ]] || newkey "$PKI/$host.key"
  openssl req -new -key "$PKI/$host.key" -subj "/CN=$name" -out "$PKI/$host.csr"
  leaf_ext "$PKI/$host.ext" "$name"
  openssl x509 -req -in "$PKI/$host.csr" -CA "$PKI/intermediate.crt" -CAkey "$PKI/intermediate.key" \
    -CAcreateserial -days "$days" -sha256 -extfile "$PKI/$host.ext" -out "$PKI/$host.crt" 2> /dev/null
}

# issue_expired HOST: a certificate for HOST whose validity ended yesterday (openssl ca can set past dates).
issue_expired() {
  local host=$1 files start end
  files="$(dirname "${BASH_SOURCE[0]}")"
  export LAB_CA_DIR="$PKI/ca-db"
  mkdir -p "$LAB_CA_DIR/newcerts"
  [[ -f $LAB_CA_DIR/index.txt ]] || : > "$LAB_CA_DIR/index.txt"
  [[ -f $LAB_CA_DIR/serial ]] || echo 1000 > "$LAB_CA_DIR/serial"
  start=$(date -u -d '60 days ago' +%Y%m%d%H%M%SZ)
  end=$(date -u -d '1 day ago' +%Y%m%d%H%M%SZ)
  [[ -f $PKI/$host.key ]] || newkey "$PKI/$host.key"
  openssl req -new -key "$PKI/$host.key" -subj "/CN=$host" -out "$PKI/$host.csr"
  leaf_ext "$PKI/$host.ext" "$host"
  openssl ca -batch -config "$files/expired-ca.cnf" -cert "$PKI/intermediate.crt" -keyfile "$PKI/intermediate.key" \
    -in "$PKI/$host.csr" -startdate "$start" -enddate "$end" -extfile "$PKI/$host.ext" -notext \
    -out "$PKI/$host.crt" > /dev/null 2>&1
}

# install_fullchain HOST: what NGINX should serve, leaf followed by the intermediate, plus the leaf key.
install_fullchain() {
  mkdir -p "$TLS"
  cat "$PKI/$1.crt" "$PKI/intermediate.crt" > "$TLS/$1.fullchain.crt"
  install -m 600 "$PKI/$1.key" "$TLS/$1.key"
}

# install_leaf_only HOST: the classic mistake, the leaf without its intermediate.
install_leaf_only() {
  mkdir -p "$TLS"
  cp "$PKI/$1.crt" "$TLS/$1.fullchain.crt"
  install -m 600 "$PKI/$1.key" "$TLS/$1.key"
}

# reload_nginx: test the configuration, then reload so NGINX re-reads the certificate files.
reload_nginx() {
  dk exec "$CONTAINER" nginx -t -q
  dk exec "$CONTAINER" nginx -s reload > /dev/null 2>&1
  sleep 2
}

# lab_curl HOST [curl options...]: request https://HOST:8443/ trusting only the lab root CA.
lab_curl() {
  local host=$1
  shift
  curl --max-time 10 --resolve "$host:$PORT:127.0.0.1" --cacert "$PKI/root.crt" "$@" "https://$host:$PORT/"
}
