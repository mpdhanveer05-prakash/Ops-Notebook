#!/usr/bin/env bash
# C11-LAB17 check: compares what the three VMs report. Usage:
#   DEV_URL=http://192.168.56.21:8082 STAGING_URL=http://192.168.56.22:8082 PROD_URL=http://192.168.56.23:8082 bash check.sh
# Optionally EXPECT_VERSION=<version> to assert production runs a specific version (for example after a rollback).
set -uo pipefail
DEV_URL="${DEV_URL:-http://192.168.56.21:8082}"
STAGING_URL="${STAGING_URL:-http://192.168.56.22:8082}"
PROD_URL="${PROD_URL:-http://192.168.56.23:8082}"
FAILS=0
ok()  { echo "PASS $1"; }
bad() { echo "FAIL $1"; FAILS=$((FAILS+1)); }
ver() { curl -fsS -m 5 "$1/version" 2>/dev/null | sed -n 's/.*"version":"\([^"]*\)".*/\1/p'; }
d=$(ver "$DEV_URL"); s=$(ver "$STAGING_URL"); p=$(ver "$PROD_URL")
[ -n "$d" ] && ok "dev reports version $d" || bad "dev /version unreachable"
[ -n "$s" ] && ok "staging reports version $s" || bad "staging /version unreachable"
[ -n "$p" ] && ok "production reports version $p" || bad "production /version unreachable"
if [ -n "$s" ] && [ "$s" = "$p" ]; then ok "production runs the same artifact version as staging"; else bad "staging ($s) and production ($p) differ"; fi
if [ -n "${EXPECT_VERSION:-}" ]; then
  if [ "$p" = "$EXPECT_VERSION" ]; then ok "production runs the expected version $EXPECT_VERSION"; else bad "production runs $p, expected $EXPECT_VERSION"; fi
fi
if [ "$FAILS" -eq 0 ]; then echo "ALL CHECKS PASSED"; exit 0; else echo "$FAILS check(s) failed"; exit 1; fi
