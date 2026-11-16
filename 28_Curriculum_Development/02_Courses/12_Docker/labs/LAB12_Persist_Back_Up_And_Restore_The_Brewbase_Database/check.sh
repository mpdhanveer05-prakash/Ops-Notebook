#!/usr/bin/env bash
# C12-LAB12 check: final state of the lab (database restored, backup exists, config readable and read-only for uid 10001).
set -uo pipefail
LAB_DIR="${LAB_DIR:-$HOME/c12-lab12}"
FAILS=0
pass() { echo "PASS $*"; }
fail() { echo "FAIL $*"; FAILS=$((FAILS + 1)); }

if docker volume inspect c12l12-pgdata >/dev/null 2>&1; then pass "volume c12l12-pgdata exists"; else fail "volume c12l12-pgdata is missing"; fi

IMG="$(docker inspect -f '{{.Config.Image}}' c12l12-db 2>/dev/null || true)"
if [ -n "$IMG" ] && [ "$IMG" != "postgres:17.2" ]; then pass "container c12l12-db runs $IMG (replaced, not the original image)"; else fail "container c12l12-db missing or still on postgres:17.2 (found: ${IMG:-none})"; fi

ROWS="$(docker exec c12l12-db psql -U brewbase -d brewbase -tAc 'SELECT count(*) FROM orders' 2>/dev/null || true)"
if [ "$ROWS" = "25" ]; then pass "orders table has 25 rows"; else fail "orders row count is '${ROWS:-unavailable}' (expected 25)"; fi

if [ -f "$LAB_DIR/backup/pgdata.tgz" ] && tar tzf "$LAB_DIR/backup/pgdata.tgz" 2>/dev/null | grep -q 'PG_VERSION'; then
  pass "backup archive contains the PostgreSQL data directory (PG_VERSION found)"
else
  fail "no valid backup at $LAB_DIR/backup/pgdata.tgz"
fi

if docker run --rm --user 10001:10001 -v "$LAB_DIR/config:/config:ro" alpine cat /config/app.conf >/dev/null 2>&1; then
  pass "uid 10001 can read the config through the bind mount"
else
  fail "uid 10001 cannot read /config/app.conf (permission problem on the host directory or file)"
fi
if docker run --rm --user 10001:10001 -v "$LAB_DIR/config:/config:ro" alpine sh -c 'touch /config/x' >/dev/null 2>&1; then
  fail "the config mount is writable (it must be read-only)"
else
  pass "the config mount is read-only"
fi
[ "$FAILS" -eq 0 ] && { echo "All checks passed."; exit 0; }
echo "$FAILS check(s) failed."; exit 1
