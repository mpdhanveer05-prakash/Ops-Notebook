# tests/test_helper.bash - shared setup for the brewbase-ops bats suite (C06-LAB21 reference).
# shellcheck shell=bash

bats_require_minimum_version 1.5.0   # run --separate-stderr and run with flags

TOOLKIT=$(cd -- "$BATS_TEST_DIRNAME/.." && pwd)
export TOOLKIT

load "$BATS_TEST_DIRNAME/test_helper/bats-support/load"
load "$BATS_TEST_DIRNAME/test_helper/bats-assert/load"

# make_stub NAME: create an executable NAME in $STUBS that records its arguments in $STUBS/NAME.calls,
# prints $STUB_<NAME>_OUT and exits with $STUB_<NAME>_RC (both default to empty / 0).
make_stub() {
  local name=$1 var
  var=$(printf '%s' "$name" | tr '[:lower:]-' '[:upper:]_')
  cat >"$STUBS/$name" <<EOF
#!/usr/bin/env bash
printf '%s\n' "\$*" >>"$STUBS/$name.calls"
out=\${STUB_${var}_OUT-}
[[ -n \$out ]] && printf '%s\n' "\$out"
exit "\${STUB_${var}_RC:-0}"
EOF
  chmod +x "$STUBS/$name"
}

# common_setup: a private stub directory first on PATH, and a sample log.
common_setup() {
  STUBS=$BATS_TEST_TMPDIR/stubs
  mkdir -p "$STUBS"
  export STUBS
  PATH=$STUBS:$PATH
  LOG=$BATS_TEST_TMPDIR/sample.log
  cat >"$LOG" <<'EOF'
2026-11-09T23:59:58Z INFO orders-api GET /orders 200 31ms
2026-11-10T06:15:02Z ERROR orders-api database connection refused
2026-11-10T06:15:09Z WARN orders-api retrying "db" in 5s
2026-11-10T07:00:00Z INFO menu-api GET /menu 200 12ms
this line is not a log line
2026-11-10T08:30:00Z ERROR menu-api template, "special" missing
EOF
}
