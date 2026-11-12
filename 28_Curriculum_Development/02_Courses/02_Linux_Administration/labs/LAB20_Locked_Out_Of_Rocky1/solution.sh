#!/usr/bin/env bash
# C02-LAB20 Part A reference solution: what a learner would type, in the order the evidence leads.
# Each fix is followed by the test from the client's side. Uses sudo. Run setup.sh first.
set -euo pipefail
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=files/lab20_common.sh
source "$here/files/lab20_common.sh"
try() { ssh -F "$CLIENT_DIR/ssh_config" -o BatchMode=yes "$LAB_NAME" true 2>&1 | tail -n 1 || true; }

echo "== Symptom";                       try
echo "== Name: what does rocky1-lab resolve to?"; getent hosts "$LAB_NAME" || true
echo "   the server listens on $LAB_ADDR:$LAB_PORT (ss on the server):"
as_root ss -ltnp | grep ":$LAB_PORT " || echo "   (nothing listening: note it, the service is a later layer)"
as_root sed -i "s/^$LAB_WRONG_ADDR\([[:space:]]\+$LAB_NAME\)/$LAB_ADDR\1/" /etc/hosts
echo "   fixed /etc/hosts:"; getent hosts "$LAB_NAME"; try

echo "== Firewall: a timeout means packets are dropped"
as_root nft list ruleset | grep -n "dport $LAB_PORT" || true
if as_root nft list table "$LAB_FAMILY" "$LAB_TABLE" >/dev/null 2>&1; then as_root nft delete table "$LAB_FAMILY" "$LAB_TABLE"; fi
try

echo "== Service: refused means nothing listens"
as_root systemctl --no-pager status "$LAB_UNIT" | head -n 5 || true
as_root journalctl -u "$LAB_UNIT" -n 5 --no-pager || true
as_root sed -i 's/^PasswordAuthentcation no/PasswordAuthentication no/' "$DROPIN"
as_root sshd -t -f "$LAB_ETC/sshd_config" && echo "   sshd -t: configuration OK"
as_root systemctl restart "$LAB_UNIT"
for _ in $(seq 25); do port_open "$LAB_ADDR" && break; sleep 0.2; done
try

echo "== Authentication: the server journal says why the key was refused"
as_root journalctl -u "$LAB_UNIT" -n 20 --no-pager | grep -i 'refused\|bad ownership' || true
as_root chmod 750 "/home/$LAB_USER"

echo "== Verify as the user"
ssh -F "$CLIENT_DIR/ssh_config" -o BatchMode=yes "$LAB_NAME" 'echo "logged in to rocky1-lab as $(id -un)"'
