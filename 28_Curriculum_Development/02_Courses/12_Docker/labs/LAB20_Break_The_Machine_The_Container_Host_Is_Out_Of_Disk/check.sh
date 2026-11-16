#!/usr/bin/env bash
# C12-LAB20 check (run as root): prints PASS/FAIL lines, exits non-zero on any failure.
#   sudo bash check.sh            validate the recovered host
#   sudo bash check.sh --cleaned  verify that cleanup.sh removed everything
set -uo pipefail

HERE="$(cd "$(dirname "$0")" && pwd)"
# shellcheck disable=SC1091
. "$HERE/files/common.sh"
FAILS=0
pass() { echo "PASS $*"; }
fail() { echo "FAIL $*"; FAILS=$((FAILS + 1)); }
finish() { echo "----"; [ "$FAILS" -eq 0 ] && echo "ALL CHECKS PASSED" || echo "$FAILS check(s) failed"; exit $((FAILS > 0)); }

[ "$(id -u)" -eq 0 ] || { echo "FAIL run as root (sudo bash check.sh)"; exit 2; }

if [ "${1:-}" = "--cleaned" ]; then
  mountpoint -q "$MNT" && fail "loop filesystem unmounted" || pass "loop filesystem unmounted"
  [ ! -e "$IMG" ] && pass "disk image removed" || fail "disk image $IMG still exists"
  [ ! -S "$RUNDIR/docker.sock" ] && pass "lab daemon socket gone" || fail "lab daemon socket still present"
  [ ! -d "$BASE" ] && pass "lab folder removed" || fail "lab folder $BASE still exists"
  finish
fi

export DOCKER_HOST="$SOCK"
mountpoint -q "$MNT" || { echo "FAIL $MNT is not mounted: run setup.sh first"; exit 1; }

# free space above 30 percent
used="$(used_pct)"
[ "$used" -le 70 ] && pass "free space above 30 percent (used ${used}%)" || fail "free space above 30 percent (used ${used}%)"

# the lab daemon is up and the config is valid and complete
if docker info >/dev/null 2>&1; then pass "lab daemon is running"; else fail "lab daemon is running"; finish; fi
if python3 - "$CFG" <<'PY'
import json, sys
cfg = json.load(open(sys.argv[1]))
opts = cfg.get("log-opts", {})
sys.exit(0 if opts.get("max-size") and opts.get("max-file") else 1)
PY
then pass "daemon.json sets log-opts max-size and max-file"; else fail "daemon.json sets log-opts max-size and max-file"; fi
[ "$(docker info --format '{{.LiveRestoreEnabled}}')" = "true" ] && pass "live-restore is enabled in the running daemon" || fail "live-restore is enabled in the running daemon"

# the worker was recreated with rotation, and is still running
if [ "$(docker inspect --format '{{.State.Running}}' worker 2>/dev/null)" = "true" ]; then pass "worker is running"; else fail "worker is running"; fi
ms="$(docker inspect --format '{{index .HostConfig.LogConfig.Config "max-size"}}' worker 2>/dev/null || true)"
[ -n "$ms" ] && pass "worker uses the rotation options (max-size=$ms)" || fail "worker uses the rotation options (recreate it after the daemon restart)"

# the data survived
marker="$(docker run --rm --network none -v pgdata:/data "$BUSYBOX" cat /data/brewbase.db-marker 2>/dev/null || true)"
[ "$marker" = "order 1042 CONFIRMED" ] && pass "data volume marker intact" || fail "data volume marker intact (got '${marker}')"

# a new deployment works again
if docker run --rm --network none "$BUSYBOX" true >/dev/null 2>&1; then pass "a new container can run"; else fail "a new container can run"; fi

# the prevention note
PN="$BASE/PREVENTION.md"
if [ -f "$PN" ]; then
  w="$(wc -w < "$PN")"
  if [ "$w" -ge 100 ] && [ "$w" -le 400 ]; then pass "PREVENTION.md written (100 to 400 words, $w found)"; else fail "PREVENTION.md word count 100 to 400 ($w found)"; fi
else
  fail "PREVENTION.md written (put it in $BASE)"
fi

finish
