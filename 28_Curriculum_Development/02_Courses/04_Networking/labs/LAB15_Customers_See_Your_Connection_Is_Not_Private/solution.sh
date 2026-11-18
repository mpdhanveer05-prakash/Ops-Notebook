#!/usr/bin/env bash
# C04-LAB15 reference solution for Part B and Part C, as a learner would type it after diagnosing:
#   shop: issue a fresh leaf and deploy the FULL chain (leaf + intermediate)
#   api:  re-issue the certificate with the right name in the SAN
#   reload NGINX, then capture one HTTPS request with a key log for Wireshark, and write the incident note.
set -euo pipefail

LAB_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=files/pki.sh
source "$LAB_DIR/files/pki.sh"

# Part B fixes
issue_leaf shop.brewbase.test 30
install_fullchain shop.brewbase.test
issue_leaf api.brewbase.test 30 api.brewbase.test
install_fullchain api.brewbase.test
reload_nginx
for h in "${HOSTS[@]}"; do
  lab_curl "$h" -fsS -o /dev/null && echo "fixed: https://$h:$PORT/ verifies against the lab root CA"
done

# Part C: capture one request on the VM and record the session secrets with SSLKEYLOGFILE.
rm -f "$WORK/keys.log"
sudo rm -f "$WORK/shop.pcap"
sudo tcpdump -i any -U -Z root -w "$WORK/shop.pcap" 'tcp port 8443 or tcp port 443' > /dev/null 2>&1 &
tpid=$!
sleep 2
SSLKEYLOGFILE="$WORK/keys.log" lab_curl shop.brewbase.test -sS -o /dev/null --http2
sleep 2
sudo kill -INT "$tpid" 2> /dev/null || true
wait "$tpid" 2> /dev/null || true
sudo chown "$(id -u):$(id -g)" "$WORK/shop.pcap"
echo "capture: $WORK/shop.pcap, key log: $WORK/keys.log (copy both to the host for Wireshark)"

# Incident note
cat > "$WORK/notes.txt" <<'NOTE'
Incident: customers saw "Your connection is not private" on shop and API clients failed.
Evidence (curl and openssl s_client against 127.0.0.1:8443 with SNI):
- shop.brewbase.test: "unable to get local issuer certificate" - server sent only the leaf (chain depth 0, intermediate missing).
  After adding the intermediate: "certificate has expired" - notAfter was yesterday.
- api.brewbase.test: "no alternative certificate subject name matches target host name" - SAN was DNS:www.brewbase.test.
Fix: issued a new 30-day leaf for shop and deployed leaf + intermediate; re-issued api with SAN DNS:api.brewbase.test; nginx -t; nginx -s reload.
Prevention: deploy full chains only; automate renewal and reload; probe every endpoint daily and alert at 21 and 7 days before expiry; check SAN in the deployment pipeline.
NOTE
echo "incident note: $WORK/notes.txt"
