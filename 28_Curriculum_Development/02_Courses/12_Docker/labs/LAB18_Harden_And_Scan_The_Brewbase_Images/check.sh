#!/usr/bin/env bash
# C12-LAB18 check: static checks (no engine needed), then runtime checks against the running container.
#   bash check.sh            static + runtime checks (runs docker compose up --build --wait)
#   bash check.sh --static   static checks only
#   bash check.sh --cleaned  verify cleanup
set -uo pipefail

ENGINE="${ENGINE:-docker}"
WORK="${LAB_DIR:-$HOME/c12-lab18}"
HERE="$(cd "$(dirname "$0")" && pwd)"
PORT=18082
FAILS=0
pass() { echo "PASS $*"; }
fail() { echo "FAIL $*"; FAILS=$((FAILS + 1)); }
finish() { echo "----"; [ "$FAILS" -eq 0 ] && echo "ALL CHECKS PASSED" || echo "$FAILS check(s) failed"; exit $((FAILS > 0)); }

if [ "${1:-}" = "--cleaned" ]; then
  [ ! -d "$WORK" ] && pass "working folder removed" || fail "working folder $WORK still exists"
  [ -z "$("$ENGINE" ps -aq --filter 'label=com.docker.compose.project=c12lab18' 2>/dev/null)" ] && pass "lab containers removed" || fail "lab containers still exist"
  finish
fi

[ -f "$WORK/compose.yaml" ] || { echo "FAIL $WORK/compose.yaml missing: run setup.sh first"; exit 1; }

# ---- static checks -----------------------------------------------------------------------------------------
if python3 "$HERE/files/static_check.py" "$WORK" > "$WORK/scans/static.txt" 2>&1; then
  cat "$WORK/scans/static.txt"
else
  cat "$WORK/scans/static.txt"; FAILS=$((FAILS + 1))
fi
[ "${1:-}" = "--static" ] && finish

# ---- runtime checks ----------------------------------------------------------------------------------------
command -v "$ENGINE" >/dev/null || { fail "$ENGINE is required for the runtime checks (use --static without it)"; finish; }
cd "$WORK" || exit 1
if "$ENGINE" compose up -d --build --wait >/dev/null 2>"$WORK/scans/up.err"; then pass "stack builds and becomes ready"; else fail "stack builds and becomes ready ($(tail -n 1 "$WORK/scans/up.err"))"; finish; fi

cid="$("$ENGINE" compose ps -q orders-api)"
insp() { "$ENGINE" inspect -f "$1" "$cid"; }

user="$(insp '{{.Config.User}}')"
case "$user" in ""|0|0:*|root|root:*) fail "container runs as non-root (Config.User=$user)";; *) pass "container runs as non-root (Config.User=$user)";; esac
[ "$(insp '{{.HostConfig.ReadonlyRootfs}}')" = "true" ] && pass "root filesystem is read-only" || fail "root filesystem is read-only"
insp '{{.HostConfig.CapDrop}}' | grep -qi 'ALL' && pass "all capabilities dropped" || fail "all capabilities dropped"
insp '{{.HostConfig.SecurityOpt}}' | grep -q 'no-new-privileges' && pass "no-new-privileges is set" || fail "no-new-privileges is set"
[ "$(insp '{{.HostConfig.Memory}}')" -gt 0 ] 2>/dev/null && pass "memory limit set" || fail "memory limit set"
[ "$(insp '{{.HostConfig.NanoCpus}}')" -gt 0 ] 2>/dev/null && pass "CPU limit set" || fail "CPU limit set"
[ "$(insp '{{.HostConfig.PidsLimit}}')" -gt 0 ] 2>/dev/null && pass "PID limit set" || fail "PID limit set"
[ "$(insp '{{.HostConfig.Privileged}}')" = "false" ] && pass "not privileged" || fail "not privileged"

# the image metadata must not contain the old secret
if "$ENGINE" history --no-trunc c12lab18/orders-api:local 2>/dev/null | grep -qi 'DB_PASSWORD'; then fail "no secret in image history"; else pass "no secret in image history"; fi

# behaviour: the service still works
health="$(curl -fsS "http://127.0.0.1:$PORT/healthz" 2>/dev/null || true)"
echo "$health" | grep -q '"status":"ok"' && pass "healthz answers ok" || fail "healthz answers ok ($health)"
echo "$health" | grep -q '"secret_loaded":true' && pass "runtime secret file is readable by the service" || fail "runtime secret file is readable by the service"
code="$(curl -s -o /dev/null -w '%{http_code}' -X POST -d 'flat white x2' "http://127.0.0.1:$PORT/orders" || true)"
[ "$code" = "201" ] && pass "an order can be stored (tmpfs /tmp is writable)" || fail "an order can be stored (HTTP $code)"
curl -fsS "http://127.0.0.1:$PORT/orders" 2>/dev/null | grep -q 'flat white' && pass "the stored order can be read back" || fail "the stored order can be read back"

# behaviour: the restrictions are real
if "$ENGINE" compose exec -T orders-api sh -c 'touch /app/should-fail' >/dev/null 2>&1; then fail "writing to the image filesystem is blocked"; else pass "writing to the image filesystem is blocked"; fi

# ---- evidence files ----------------------------------------------------------------------------------------
for f in scans/before.txt scans/after.txt; do
  [ -s "$WORK/$f" ] && pass "$f present" || fail "$f present (save your scan output there)"
done
if [ -f "$WORK/EVIDENCE.md" ] && [ "$(wc -w < "$WORK/EVIDENCE.md")" -ge 60 ] && [ "$(wc -w < "$WORK/EVIDENCE.md")" -le 400 ]; then
  pass "EVIDENCE.md written (60 to 400 words)"
else
  fail "EVIDENCE.md written (60 to 400 words)"
fi

# ---- scan (optional tool) ----------------------------------------------------------------------------------
if command -v trivy >/dev/null 2>&1; then
  if trivy image --quiet --severity CRITICAL --ignore-unfixed --exit-code 1 c12lab18/orders-api:local > "$WORK/scans/trivy-critical.txt" 2>&1; then
    pass "no fixable critical vulnerabilities (trivy)"
  else
    fail "no fixable critical vulnerabilities (trivy; see $WORK/scans/trivy-critical.txt)"
  fi
else
  echo "SKIP trivy is not installed: the scan check was not run (install Trivy to complete the lab)"
fi

finish
