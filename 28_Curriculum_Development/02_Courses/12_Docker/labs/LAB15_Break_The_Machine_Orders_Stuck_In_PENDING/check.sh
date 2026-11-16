#!/usr/bin/env bash
# C12-LAB15 check: every service healthy, 20 orders placed four at a time all return 201 and reach CONFIRMED,
# and an incident note with the five sections and some substance exists.
set -uo pipefail
LAB_DIR="${LAB_DIR:-$HOME/c12-lab15}"
BASE="${BASE_URL:-http://127.0.0.1:8080}"
FAILS=0
pass() { echo "PASS $*"; }
fail() { echo "FAIL $*"; FAILS=$((FAILS + 1)); }
PY=python3; command -v python3 >/dev/null 2>&1 || PY=python
cd "$LAB_DIR" 2>/dev/null || { echo "FAIL no $LAB_DIR (run setup.sh)"; exit 1; }

BAD="$(docker compose ps --format '{{.Service}} {{.Health}}' 2>/dev/null | awk '$2 != "healthy" {print $1}' | tr '\n' ' ')"
COUNT="$(docker compose ps --format '{{.Service}}' 2>/dev/null | wc -l | tr -d ' ')"
if [ "$COUNT" -ge 7 ] && [ -z "$BAD" ]; then pass "$COUNT services running and healthy"; else fail "not healthy or not running: ${BAD:-fewer than 7 services running}"; fi

TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT
seq 1 20 | xargs -P4 -I{} sh -c '
  out="$(curl -s -m 8 -o /dev/null -w "%{http_code} " -X POST -H "Content-Type: application/json" -d "{\"item\":\"latte\",\"qty\":1}" "'"$BASE"'/api/orders" 2>/dev/null)"
  echo "$out" >> "'"$TMP"'/codes"
'
CREATED="$(grep -c '^201' "$TMP/codes" 2>/dev/null || true)"
if [ "${CREATED:-0}" -eq 20 ]; then pass "20 of 20 orders were accepted (HTTP 201)"; else fail "only ${CREATED:-0} of 20 orders were accepted; codes seen: $(tr -d '\n' < "$TMP/codes" 2>/dev/null)"; fi

# the newest 20 orders must be CONFIRMED within 30 s
CONFIRMED=0
for _ in $(seq 1 30); do
  CONFIRMED="$(docker compose exec -T postgres psql -U brewbase -d brewbase -tAc "SELECT count(*) FROM (SELECT status FROM orders ORDER BY id DESC LIMIT 20) t WHERE status = 'CONFIRMED'" 2>/dev/null | tr -d '[:space:]' || true)"
  [ "${CONFIRMED:-0}" = "20" ] && break
  sleep 1
done
if [ "${CONFIRMED:-0}" = "20" ]; then pass "the 20 newest orders are all CONFIRMED"; else fail "only ${CONFIRMED:-0} of the 20 newest orders are CONFIRMED after 30 s"; fi

if [ -f incident.md ]; then
  MISSING=""
  for h in "## Symptom" "## Timeline" "## Causes" "## Fix" "## Prevention"; do grep -q "^$h" incident.md || MISSING="$MISSING $h"; done
  WORDS="$(wc -w < incident.md | tr -d ' ')"
  if [ -z "$MISSING" ] && [ "$WORDS" -ge 150 ] && ! grep -q '^(' incident.md; then
    pass "incident.md has the five sections, $WORDS words and no template placeholders left"
  else
    fail "incident.md: missing sections:${MISSING:- none}; words: $WORDS (need 150+); remove the template lines that start with ("
  fi
else
  fail "incident.md not found"
fi
[ "$FAILS" -eq 0 ] && { echo "All checks passed."; exit 0; }
echo "$FAILS check(s) failed."; exit 1
