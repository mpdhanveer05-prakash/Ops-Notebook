#!/usr/bin/env bash
# C12-LAB16 check: prints PASS/FAIL lines and exits non-zero if any check fails.
#   bash check.sh            validate the fixed deploy host
#   bash check.sh --cleaned  verify that cleanup.sh removed everything
set -uo pipefail

ENGINE="${ENGINE:-docker}"
WORK="${LAB_DIR:-$HOME/c12-lab16}"
FAILS=0
pass() { echo "PASS $*"; }
fail() { echo "FAIL $*"; FAILS=$((FAILS + 1)); }

if [ "${1:-}" = "--cleaned" ]; then
  [ ! -d "$WORK" ] && pass "working folder removed" || fail "working folder $WORK still exists"
  "$ENGINE" ps -a --format '{{.Names}}' 2>/dev/null | grep -q '^c12lab16-' && fail "lab containers still exist" || pass "lab containers removed"
  "$ENGINE" network ls --format '{{.Name}}' 2>/dev/null | grep -qx 'c12lab16' && fail "lab network still exists" || pass "lab network removed"
  exit $((FAILS > 0))
fi

[ -f "$WORK/deploy.env" ] || { echo "FAIL $WORK/deploy.env missing: run setup.sh first"; exit 1; }
# shellcheck disable=SC1091
. "$WORK/deploy.env"
EXPECTED="$(tr -d '[:space:]' < "$WORK/expected.digest" 2>/dev/null || true)"

# 1. the deploy host runs to completion
if OUT="$(bash "$WORK/deploy.sh" 2>&1)"; then pass "deploy.sh exits 0"; else fail "deploy.sh exits 0 (last line: $(echo "$OUT" | tail -n 1))"; fi

# 2. what was pulled is exactly the image that was pushed
if [ -f "$WORK/pulled/manifest.json" ]; then
  GOT="sha256:$(sha256sum "$WORK/pulled/manifest.json" | cut -d' ' -f1)"
  [ -n "$EXPECTED" ] && [ "$GOT" = "$EXPECTED" ] && pass "pulled digest equals the pushed digest" || fail "pulled digest equals the pushed digest (got $GOT, expected $EXPECTED)"
else
  fail "pulled digest equals the pushed digest (nothing pulled)"
fi

# 3. the reference is a digest reference and the route is the cache
[ "$DEPLOY_REF" = "@$EXPECTED" ] && pass "deployment references the digest" || fail "deployment references the digest (DEPLOY_REF=$DEPLOY_REF)"
[ "$DEPLOY_REGISTRY" = "cache:5000" ] && pass "route goes through cache:5000" || fail "route goes through cache:5000 (DEPLOY_REGISTRY=$DEPLOY_REGISTRY)"

# 4. the trust fix is real: a CA file, not the private key, and no insecure switches
[ -s "$WORK/${DEPLOY_CERT_DIR:-trust-missing}/ca.crt" ] && pass "CA certificate installed for the deploy host" || fail "CA certificate installed for the deploy host"
[ ! -e "$WORK/${DEPLOY_CERT_DIR:-trust-missing}/ca.key" ] && pass "CA private key not shared with the deploy host" || fail "CA private key must not be shared with the deploy host"
grep -qi 'tls-verify\|insecure' "$WORK/deploy.sh" "$WORK/deploy.env" && fail "no insecure/tls-verify=false setting used" || pass "no insecure/tls-verify=false setting used"

# 5. the cache really holds the repository on its own disk
if "$ENGINE" exec c12lab16-cache test -d /var/lib/registry/docker/registry/v2/repositories/brewbase/orders-api 2>/dev/null; then
  pass "cache stores brewbase/orders-api"
else
  fail "cache stores brewbase/orders-api"
fi

# 6. the runbook exists and covers the four faults
if [ -f "$WORK/runbook.md" ] && [ "$(wc -w < "$WORK/runbook.md")" -ge 120 ]; then pass "runbook.md written (120 words or more)"; else fail "runbook.md written (120 words or more)"; fi

echo "----"
[ "$FAILS" -eq 0 ] && echo "ALL CHECKS PASSED" || echo "$FAILS check(s) failed"
exit $((FAILS > 0))
