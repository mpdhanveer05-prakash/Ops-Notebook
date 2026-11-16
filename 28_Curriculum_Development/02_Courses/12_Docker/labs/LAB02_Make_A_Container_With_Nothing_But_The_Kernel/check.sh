#!/usr/bin/env bash
# C12-LAB02 check. Usage: check.sh   (after the container has run)    check.sh --cleaned   (after cleanup.sh)
set -uo pipefail
LAB_DIR="${LAB_DIR:-$HOME/c12-lab02}"
CG=/sys/fs/cgroup/c12lab02
FAILS=0
pass() { echo "PASS $*"; }
fail() { echo "FAIL $*"; FAILS=$((FAILS + 1)); }

if [ "${1:-}" = "--cleaned" ]; then
  [ ! -d "$CG" ] && pass "cgroup removed" || fail "cgroup $CG still exists"
  if ip netns list 2>/dev/null | grep -q '^c12lab02'; then fail "network namespace c12lab02 still exists"; else pass "network namespace removed"; fi
  if ip link show br-c12l2 >/dev/null 2>&1; then fail "bridge br-c12l2 still exists"; else pass "bridge removed"; fi
  if grep -q "$LAB_DIR/merged" /proc/mounts 2>/dev/null; then fail "overlay still mounted"; else pass "overlay unmounted"; fi
  [ ! -d "$LAB_DIR" ] && pass "working folder removed" || fail "$LAB_DIR still exists"
  [ "$FAILS" -eq 0 ]; exit $?
fi

R="$LAB_DIR/results.txt"
if [ ! -f "$R" ]; then fail "no $R (start the container and capture its output there)"; exit 1; fi
val() { grep "^$1=" "$R" | head -n 1 | cut -d= -f2-; }

[ "$(val pid1)" = "1" ] && pass "the container's shell is PID 1 (own PID namespace)" || fail "pid1 should be 1, got '$(val pid1)'"
h="$(val hostname)"
if [ "$h" = "brewbox" ] && [ "$h" != "$(hostname)" ]; then pass "container hostname is brewbox and differs from the host"; else fail "container hostname '$h' should be brewbox and differ from the host '$(hostname)'"; fi
[ "$(val ping_gateway)" = "ok" ] && pass "container reaches 192.168.77.1 over the veth and bridge" || fail "ping_gateway is '$(val ping_gateway)'"
pl="$(val ps_lines)"
if [ -n "$pl" ] && [ "$pl" -le 8 ] 2>/dev/null; then pass "ps inside shows only a handful of processes ($pl lines)"; else fail "ps_lines '$pl' should be 8 or fewer (is /proc mounted in the new namespace?)"; fi
[ "$(val hog_status)" = "137" ] && pass "memory hog was killed with status 137 (SIGKILL)" || fail "hog_status should be 137, got '$(val hog_status)'"

if [ -r "$CG/memory.events" ]; then
  k="$(awk '$1=="oom_kill" {print $2}' "$CG/memory.events")"
  if [ -n "$k" ] && [ "$k" -gt 0 ]; then pass "memory.events oom_kill = $k"; else fail "memory.events oom_kill is '$k', expected greater than 0"; fi
  mm="$(cat "$CG/memory.max")"
  [ "$mm" = "67108864" ] && pass "memory.max is 64 MiB" || fail "memory.max is '$mm', expected 67108864"
else
  fail "cgroup $CG not found"
fi

if [ "$(cat "$LAB_DIR/lower/etc/motd" 2>/dev/null)" = "lower layer" ]; then pass "lower layer untouched (copy-on-write)"; else fail "lower/etc/motd was modified"; fi
if [ "$(cat "$LAB_DIR/upper/etc/motd" 2>/dev/null)" = "changed by the container" ]; then pass "changed file was copied up into the upper layer"; else fail "upper/etc/motd missing or wrong"; fi
if [ -c "$LAB_DIR/upper/etc/deleteme" ]; then pass "deleted file left a whiteout (character device) in the upper layer"; else fail "no whiteout for etc/deleteme in the upper layer"; fi
[ -f "$LAB_DIR/lower/etc/deleteme" ] && pass "deleted file still exists in the lower layer" || fail "lower/etc/deleteme is gone"
[ "$FAILS" -eq 0 ]
