#!/usr/bin/env bash
# C11-LAB13 check: the same image digest runs on staging and production, and the approval/lock evidence exists.
# Usage: STAGING_URL=http://192.168.56.11:8081 PROD_URL=http://192.168.56.12:8081 bash check.sh
set -uo pipefail
STAGING_URL="${STAGING_URL:-http://192.168.56.11:8081}"
PROD_URL="${PROD_URL:-http://192.168.56.12:8081}"
WEBHOOK_URL="${WEBHOOK_URL:-http://localhost:9000}"
FAILS=0
ok()  { echo "PASS $1"; }
bad() { echo "FAIL $1"; FAILS=$((FAILS+1)); }
field() { sed -n 's/.*"image":"\([^"]*\)".*/\1/p' | tr -d ' '; }
s=$(curl -fsS "$STAGING_URL/version" 2>/dev/null | field)
p=$(curl -fsS "$PROD_URL/version" 2>/dev/null | field)
if [ -n "$s" ]; then ok "staging reports image $s"; else bad "staging /version unreachable"; fi
if [ -n "$p" ]; then ok "production reports image $p"; else bad "production /version unreachable"; fi
case "$s" in *@sha256:*) ok "staging runs a digest reference";; *) bad "staging is not digest-pinned";; esac
if [ -n "$s" ] && [ "$s" = "$p" ]; then ok "production runs exactly the digest tested in staging"; else bad "staging and production differ"; fi
ev=$(curl -fsS "$WEBHOOK_URL/events" 2>/dev/null || true)
echo "$ev" | grep -q '"environment": "staging"' && ok "webhook received the staging deployment record" || bad "no staging record at the webhook"
echo "$ev" | grep -q '"environment": "production"' && ok "webhook received the production deployment record" || bad "no production record at the webhook"
if [ "$FAILS" -eq 0 ]; then echo "ALL CHECKS PASSED"; exit 0; else echo "$FAILS check(s) failed"; exit 1; fi
