#!/usr/bin/env bats
# bb-logs: option parsing, filters, formats, empty and malformed input (C06-LAB21 reference).

setup() {
  load test_helper
  common_setup
}

@test "-h prints usage and exits 0" {
  run "$TOOLKIT/bin/bb-logs" -h
  assert_success
  assert_line --index 0 --partial "Usage: bb-logs"
}

@test "-V prints the version" {
  run "$TOOLKIT/bin/bb-logs" -V
  assert_success
  assert_output --regexp '^bb-logs [0-9]+\.[0-9]+\.[0-9]+$'
}

@test "an unknown option is a usage error (exit 2) with a message on stderr" {
  run --separate-stderr "$TOOLKIT/bin/bb-logs" --bogus "$LOG"
  assert_failure 2
  assert_output ""
  [[ $stderr == *"unknown option '--bogus'"* ]]
}

@test "--since without a value is a usage error" {
  run "$TOOLKIT/bin/bb-logs" --since
  assert_failure 2
  assert_output --partial "--since needs a value"
}

@test "--since rejects a date that is not YYYY-MM-DD" {
  run "$TOOLKIT/bin/bb-logs" --since 10/11/2026 "$LOG"
  assert_failure 2
}

@test "--level rejects an unknown level" {
  run "$TOOLKIT/bin/bb-logs" --level TRACE "$LOG"
  assert_failure 2
  assert_output --partial "unknown level"
}

@test "--format rejects an unknown format" {
  run "$TOOLKIT/bin/bb-logs" --format xml "$LOG"
  assert_failure 2
}

@test "an unreadable file is a runtime error (exit 1)" {
  run "$TOOLKIT/bin/bb-logs" "$BATS_TEST_TMPDIR/missing.log"
  assert_failure 1
  assert_output --partial "cannot read"
}

@test "no filters prints every well-formed line" {
  run --separate-stderr "$TOOLKIT/bin/bb-logs" "$LOG"
  assert_success
  [ "${#lines[@]}" -eq 5 ]
}

@test "malformed lines are skipped and counted on stderr" {
  run --separate-stderr "$TOOLKIT/bin/bb-logs" "$LOG"
  assert_success
  refute_output --partial "not a log line"
  [[ $stderr == *"skipped 1 malformed line(s)"* ]]
}

@test "--since keeps lines on the date itself (inclusive)" {
  run --separate-stderr "$TOOLKIT/bin/bb-logs" --since 2026-11-10 "$LOG"
  assert_success
  [ "${#lines[@]}" -eq 4 ]
  refute_output --partial "2026-11-09"
}

@test "--level is case-insensitive and filters" {
  run --separate-stderr "$TOOLKIT/bin/bb-logs" --level error "$LOG"
  assert_success
  [ "${#lines[@]}" -eq 2 ]
  refute_output --partial " WARN "
}

@test "--service filters by service name" {
  run --separate-stderr "$TOOLKIT/bin/bb-logs" --service menu-api "$LOG"
  assert_success
  [ "${#lines[@]}" -eq 2 ]
  assert_line --index 0 --partial "GET /menu"
}

@test "--format csv prints a header and quotes the message" {
  run --separate-stderr "$TOOLKIT/bin/bb-logs" --format csv --service menu-api "$LOG"
  assert_success
  assert_line --index 0 "timestamp,level,service,message"
  assert_line --index 2 '2026-11-10T08:30:00Z,ERROR,menu-api,"template, ""special"" missing"'
}

@test "empty input prints nothing and succeeds" {
  : >"$BATS_TEST_TMPDIR/empty.log"
  run "$TOOLKIT/bin/bb-logs" "$BATS_TEST_TMPDIR/empty.log"
  assert_success
  assert_output ""
}

@test "a last line without a newline is still read" {
  printf '2026-11-10T09:00:00Z INFO orders-api no newline' >"$BATS_TEST_TMPDIR/nonl.log"
  run "$TOOLKIT/bin/bb-logs" "$BATS_TEST_TMPDIR/nonl.log"
  assert_success
  assert_output --partial "no newline"
}

@test "'-' reads standard input" {
  run bash -c "printf '2026-11-10T09:00:00Z WARN menu-api from stdin\n' | '$TOOLKIT/bin/bb-logs' -"
  assert_success
  assert_output --partial "from stdin"
}

@test "BB_LOG_DIR is used when no file is given" {
  mkdir -p "$BATS_TEST_TMPDIR/logs"
  cp "$LOG" "$BATS_TEST_TMPDIR/logs/a.log"
  BB_LOG_DIR=$BATS_TEST_TMPDIR/logs run --separate-stderr "$TOOLKIT/bin/bb-logs" --level WARN
  assert_success
  assert_output --partial "retrying"
}

@test "csv_quote doubles embedded quotes (function test via source)" {
  source "$TOOLKIT/bin/bb-logs"
  run csv_quote 'say "hi"'
  assert_output '"say ""hi"""'
}
