#!/usr/bin/env bash
# C16-LAB12 helper: tests the deployed site from your own machine. Usage: bash check_site.sh NAME   (for example brewbase.example.com)
# Prints PASS/FAIL lines; exits non-zero on any failure. Needs curl and openssl.
set -uo pipefail
NAME="${1:?usage: check_site.sh NAME}"
rc=0
ok()  { echo "PASS $1"; }
bad() { echo "FAIL $1"; rc=1; }

# 1. plain HTTP must redirect to HTTPS
out="$(curl -sS -o /dev/null --max-time 10 -w '%{http_code} %{redirect_url}' "http://$NAME/" 2>&1)" || true
code="${out%% *}"; loc="${out#* }"
case "$code" in 301|302|307|308) case "$loc" in https://*) ok "HTTP redirects to HTTPS ($code)";; *) bad "HTTP redirect goes to '$loc', not https";; esac;; *) bad "HTTP did not redirect (got: $out)";; esac

# 2. HTTPS returns the Brewbase page with a certificate curl accepts
if curl -fsS --max-time 10 "https://$NAME/" 2>/dev/null | grep -q Brewbase; then ok "HTTPS returns the Brewbase page with a trusted certificate"; else bad "HTTPS request failed or page lacks 'Brewbase'"; fi

# 3. certificate details
cert="$(echo | openssl s_client -connect "$NAME:443" -servername "$NAME" 2>/dev/null | openssl x509 -noout -issuer -subject -enddate 2>/dev/null)"
if [ -n "$cert" ]; then
  echo "$cert" | sed 's/^/INFO /'
  if echo | openssl s_client -connect "$NAME:443" -servername "$NAME" 2>/dev/null | openssl x509 -noout -checkend $((7*86400)) >/dev/null 2>&1; then ok "certificate is valid for at least 7 more days"; else bad "certificate expires within 7 days (or is already expired)"; fi
else
  bad "could not read a certificate from $NAME:443"
fi

# 4. SSH exposure: informational only, because the right answer depends on where you run this from
if command -v nc >/dev/null 2>&1; then
  if nc -z -w 3 "$NAME" 22 >/dev/null 2>&1; then echo "INFO port 22 answers from this machine: expected only if this machine is the address you allowed. Test again from another network (for example a phone hotspot): it must NOT answer there."; else echo "INFO port 22 does not answer from this machine"; fi
else
  echo "INFO nc not installed: skipped the port 22 probe"
fi
exit $rc
