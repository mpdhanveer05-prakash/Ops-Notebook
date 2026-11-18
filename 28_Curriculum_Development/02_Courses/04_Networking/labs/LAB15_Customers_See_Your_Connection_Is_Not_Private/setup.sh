#!/usr/bin/env bash
# C04-LAB15 setup: Part A of the lab done for you (private CA, certificates for shop.brewbase.test and
# api.brewbase.test, NGINX container serving both on 127.0.0.1:8443), then break.sh injects the faults.
# Learners normally do Part A by hand (README.md) and then run break.sh themselves. Safe to re-run.
set -euo pipefail

LAB_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=files/pki.sh
source "$LAB_DIR/files/pki.sh"

# 1. Tools: openssl and curl are on Ubuntu Server by default; tcpdump usually is; Docker usually is not.
need=()
command -v openssl > /dev/null 2>&1 || need+=(openssl)
command -v curl > /dev/null 2>&1 || need+=(curl)
command -v tcpdump > /dev/null 2>&1 || need+=(tcpdump)
command -v docker > /dev/null 2>&1 || need+=(docker.io)   # Ubuntu's package; C12-L01 uses Docker's own repository
if [[ ${#need[@]} -gt 0 ]]; then
  echo "Installing: ${need[*]} (needs sudo)"
  sudo apt-get update -qq
  sudo DEBIAN_FRONTEND=noninteractive apt-get install -y -qq "${need[@]}"
fi
sudo systemctl start docker 2> /dev/null || true

# 2. Work folders, the NGINX configuration, the private CA and one good certificate per site.
mkdir -p "$PKI" "$TLS" "$CONF"
cp "$LAB_DIR/files/brewbase.conf" "$CONF/brewbase.conf"
make_ca
for h in "${HOSTS[@]}"; do
  issue_leaf "$h" 30
  install_fullchain "$h"
done

# 3. The NGINX container: config and certificates mounted read-only, port 443 published on 127.0.0.1:8443.
dk rm -f "$CONTAINER" > /dev/null 2>&1 || true
dk run -d --name "$CONTAINER" -p "127.0.0.1:$PORT:443" \
  -v "$CONF:/etc/nginx/conf.d:ro" -v "$TLS:/etc/nginx/tls:ro" "$IMAGE" > /dev/null

ok=0
for _ in $(seq 1 30); do
  if lab_curl shop.brewbase.test -fsS -o /dev/null 2> /dev/null; then ok=1; break; fi
  sleep 1
done
if [[ $ok -ne 1 ]]; then
  echo "NGINX did not answer on https://shop.brewbase.test:$PORT/ within 30 seconds" >&2
  dk logs "$CONTAINER" >&2 || true
  exit 1
fi
echo "Part A done: both sites answer over HTTPS with certificates from the Brewbase Lab CA."

# 4. Part B starts broken.
bash "$LAB_DIR/break.sh"
