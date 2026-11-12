#!/usr/bin/env bats
# brewbase-ops toolkit tests. Run with: make test
# BB_TEST_BIN=/some/prefix/bin runs the same tests against an installed copy.

setup() {
  load test_helper/bats-support/load
  load test_helper/bats-assert/load
  bats_require_minimum_version 1.5.0
  BIN=${BB_TEST_BIN:-$BATS_TEST_DIRNAME/../bin}
  LOG=$BATS_TEST_TMPDIR/sample.log
  cat >"$LOG" <<'EOF'
2026-11-10T06:15:02Z ERROR orders-api database connection refused
2026-11-10T06:15:09Z WARN orders-api retrying in 5s
2026-11-10T07:00:00Z INFO menu-api GET /menu 200 12ms
2026-11-11T00:00:00Z INFO menu-api next day
EOF
  export BB_SUMMARY_DATE=2026-11-10
}

@test "bb-logs reports its version" {
  run "$BIN/bb-logs" -V
  assert_success
  assert_output --regexp '^bb-logs [0-9.]+$'
}

@test "bb-nightly-summary counts one day per service, sorted" {
  run --separate-stderr "$BIN/bb-nightly-summary" "$LOG"
  assert_success
  assert_line --index 0 "2026-11-10 menu-api ERROR=0 WARN=0 INFO=1 DEBUG=0"
  assert_line --index 1 "2026-11-10 orders-api ERROR=1 WARN=1 INFO=0 DEBUG=0"
}

@test "bb-report-json prints valid JSON with the counts" {
  run --separate-stderr "$BIN/bb-report-json" "$LOG"
  assert_success
  assert_output '[{"date":"2026-11-10","service":"menu-api","ERROR":0,"WARN":0,"INFO":1,"DEBUG":0},{"date":"2026-11-10","service":"orders-api","ERROR":1,"WARN":1,"INFO":0,"DEBUG":0}]'
}

@test "bb-config reads the toolkit's own configuration" {
  run "$BIN/bb-config"
  assert_success
  assert_line --partial "orders_url:  http://127.0.0.1:3000/healthz"
}

@test "switch-release moves the current link and records the version" {
  d=$BATS_TEST_TMPDIR/releases
  mkdir -p "$d/1.4.0" "$d/1.5.0"
  BB_RELEASE_DIR=$d run "$BIN/switch-release" 1.5.0
  assert_success
  [ "$(readlink "$d/current")" = 1.5.0 ]
  grep -qx 'current=1.5.0' "$d/state"
}

@test "switch-release refuses an unknown version" {
  BB_RELEASE_DIR=$BATS_TEST_TMPDIR run "$BIN/switch-release" 9.9.9
  assert_failure 1
}

@test "check-orders reports down when the service is inactive (stubbed systemctl)" {
  mkdir -p "$BATS_TEST_TMPDIR/stubs"
  printf '#!/bin/sh\nexit 3\n' >"$BATS_TEST_TMPDIR/stubs/systemctl"
  chmod +x "$BATS_TEST_TMPDIR/stubs/systemctl"
  PATH=$BATS_TEST_TMPDIR/stubs:$PATH run "$BIN/check-orders"
  assert_failure 2
}
