#!/usr/bin/env bash
# C04-LAB15 check: prints PASS/FAIL lines and exits non-zero if anything fails.
# Usage: bash check.sh            check both sites as a strict client would, plus the Part C files
#        bash check.sh --cleaned  confirm cleanup.sh removed the container and ~/c04-lab15
set -euo pipefail

LAB_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=files/pki.sh
source "$LAB_DIR/files/pki.sh"

fails=0
pass() { echo "PASS $*"; }
fail() { echo "FAIL $*"; fails=$((fails + 1)); }
finish() {
  echo
  if [[ $fails -eq 0 ]]; then echo "All checks passed."; else echo "$fails check(s) failed."; fi
  [[ $fails -eq 0 ]]
  exit
}

container_running() {
  command -v docker > /dev/null 2>&1 && [[ $(dk inspect -f '{{.State.Running}}' "$CONTAINER" 2> /dev/null || true) == true ]]
}

if [[ ${1:-} == --cleaned ]]; then
  if container_running; then fail "container $CONTAINER is still running"; else pass "container $CONTAINER is gone"; fi
  if [[ -e $HOME/c04-lab15 ]]; then fail "$HOME/c04-lab15 still exists"; else pass "$HOME/c04-lab15 has been removed"; fi
  finish
fi

# s_client HOST [extra options]: the handshake as seen by a client that sends SNI HOST.
s_client() {
  local host=$1
  shift
  timeout 15 openssl s_client -connect "127.0.0.1:$PORT" -servername "$host" "$@" < /dev/null 2>&1 || true
}

[[ -f $PKI/root.crt ]] || { fail "$PKI/root.crt is missing (run Part A or setup.sh)"; finish; }
if container_running; then pass "container $CONTAINER is running"; else fail "container $CONTAINER is not running"; finish; fi

for h in "${HOSTS[@]}"; do
  # 1. What a customer's strict client sees: HTTPS works, trusting only the lab root CA, without -k.
  if out=$(lab_curl "$h" -sS -o /dev/null -w '%{http_code}' 2>&1) && [[ $out == 200 ]]; then
    pass "$h: curl verifies the certificate against the lab root CA and gets HTTP 200"
  else
    fail "$h: curl failed: $(grep -m1 'curl:' <<< "$out" || echo "HTTP status $out")"
  fi

  # 2. The server sends a full chain: leaf + intermediate (2 certificates).
  n=$(s_client "$h" -showcerts | grep -c 'BEGIN CERTIFICATE' || true)
  if [[ $n == 2 ]]; then pass "$h: server sends 2 certificates (leaf + intermediate)"
  else fail "$h: server sends $n certificate(s); expected 2 (leaf + intermediate)"; fi

  # 3. The served leaf is valid for at least another 7 days, and its SAN contains the host name.
  leaf=$(s_client "$h" | sed -n '/BEGIN CERTIFICATE/,/END CERTIFICATE/p')
  if [[ -n $leaf ]] && echo "$leaf" | openssl x509 -noout -checkend 604800 > /dev/null 2>&1; then
    pass "$h: served leaf is valid for at least 7 more days"
  else
    fail "$h: served leaf is expired or expires within 7 days ($(echo "$leaf" | openssl x509 -noout -enddate 2> /dev/null || echo 'no certificate'))"
  fi
  san=$(echo "$leaf" | openssl x509 -noout -ext subjectAltName 2> /dev/null | tail -n +2 | tr -d ' ' || true)
  if [[ ",$san," == *",DNS:$h,"* ]]; then pass "$h: SAN contains DNS:$h"
  else fail "$h: SAN is '${san:-none}', it does not contain DNS:$h"; fi

  # 4. Modern protocol settings: TLS 1.3 negotiated, ALPN agrees on h2, HSTS header sent.
  hs=$(s_client "$h" -alpn h2,http/1.1)
  if grep -q 'TLSv1.3' <<< "$hs" && grep -q 'ALPN protocol: h2' <<< "$hs"; then
    pass "$h: TLS 1.3 negotiated and ALPN selected h2"
  else
    fail "$h: expected TLS 1.3 with ALPN h2"
  fi
  if lab_curl "$h" -sS -D - -o /dev/null 2> /dev/null | grep -qi '^strict-transport-security:'; then
    pass "$h: Strict-Transport-Security header present"
  else
    fail "$h: no Strict-Transport-Security header (or the request failed)"
  fi
done

# Part C: the key log and the capture exist (decrypting them happens in Wireshark on your host).
if [[ -f $WORK/keys.log ]] && grep -q '^CLIENT_TRAFFIC_SECRET_0 ' "$WORK/keys.log"; then
  pass "keys.log contains TLS 1.3 traffic secrets"
else
  fail "$WORK/keys.log missing or has no CLIENT_TRAFFIC_SECRET_0 line (set SSLKEYLOGFILE for curl)"
fi
if [[ -f $WORK/shop.pcap ]] && [[ $(stat -c %s "$WORK/shop.pcap") -gt 100 ]]; then
  pass "shop.pcap exists and contains packets"
else
  fail "$WORK/shop.pcap missing or empty (capture with tcpdump while running curl)"
fi

# The incident note names all three faults.
if [[ ! -f $WORK/notes.txt ]]; then
  fail "$WORK/notes.txt is missing (write your incident note there)"
else
  grep -qi 'issuer\|intermediate' "$WORK/notes.txt" && pass "notes.txt mentions the missing intermediate" \
    || fail "notes.txt does not mention the missing intermediate / unknown issuer"
  grep -qi 'expire' "$WORK/notes.txt" && pass "notes.txt mentions the expired certificate" \
    || fail "notes.txt does not mention the expired certificate"
  grep -qi 'match\|SAN' "$WORK/notes.txt" && pass "notes.txt mentions the name mismatch" \
    || fail "notes.txt does not mention the name mismatch"
fi

finish
