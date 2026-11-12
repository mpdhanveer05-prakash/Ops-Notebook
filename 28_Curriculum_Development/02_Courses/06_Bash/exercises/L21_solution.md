# C06-L21 Practical assignment: reference solution

`tests/bb-nightly-summary.bats` (uses the lab's `test_helper.bash`):

```bash
#!/usr/bin/env bats

setup() {
  load test_helper
  load test_helper/bats-file/load
  common_setup
  FIX=$BATS_TEST_TMPDIR/fixture.log
  cat >"$FIX" <<'EOF'
2026-11-09T23:59:59Z ERROR orders-api the day before
2026-11-10T00:00:00Z ERROR orders-api a
2026-11-10T01:00:00Z ERROR orders-api b
2026-11-10T02:00:00Z WARN orders-api c
2026-11-10T03:00:00Z INFO orders-api d
2026-11-10T04:00:00Z INFO orders-api e
2026-11-10T05:00:00Z INFO orders-api f
2026-11-10T06:00:00Z INFO menu-api g
2026-11-10T07:00:00Z DEBUG menu-api h
2026-11-11T00:00:00Z ERROR menu-api the day after
EOF
  export BB_SUMMARY_DATE=2026-11-10
}

@test "counts per service and level for the given day" {
  run --separate-stderr "$TOOLKIT/bin/bb-nightly-summary" "$FIX"
  assert_success
  assert_line "2026-11-10 orders-api ERROR=2 WARN=1 INFO=3 DEBUG=0"
  assert_line "2026-11-10 menu-api ERROR=0 WARN=0 INFO=1 DEBUG=1"
}

@test "services are sorted by name" {
  run --separate-stderr "$TOOLKIT/bin/bb-nightly-summary" "$FIX"
  assert_line --index 0 --partial "menu-api"
  assert_line --index 1 --partial "orders-api"
}

@test "lines from the day before and after are not counted" {
  run --separate-stderr "$TOOLKIT/bin/bb-nightly-summary" "$FIX"
  refute_output --partial "the day"
  [ "${#lines[@]}" -eq 2 ]
}

@test "a day without lines prints nothing and succeeds" {
  BB_SUMMARY_DATE=2026-12-01 run --separate-stderr "$TOOLKIT/bin/bb-nightly-summary" "$FIX"
  assert_success
  assert_output ""
}

@test "extra arguments reach bb-logs (--service)" {
  run --separate-stderr "$TOOLKIT/bin/bb-nightly-summary" --service menu-api "$FIX"
  assert_output "2026-11-10 menu-api ERROR=0 WARN=0 INFO=1 DEBUG=1"
}

@test "a bb-logs failure makes the summary fail" {
  # set -o pipefail at the top of bb-nightly-summary makes the pipeline return bb-logs' status
  run "$TOOLKIT/bin/bb-nightly-summary" "$BATS_TEST_TMPDIR/missing.log"
  assert_failure 1
  assert_output --partial "cannot read"
}

@test "without BB_SUMMARY_DATE it summarises yesterday (date stubbed)" {
  # the other tests inject the date so they never depend on the real clock
  unset BB_SUMMARY_DATE
  printf '#!/usr/bin/env bash\n[[ "$*" == "-d yesterday +%%F" ]] && { echo 2026-11-10; exit; }\nexec /usr/bin/date "$@"\n' >"$STUBS/date"
  chmod +x "$STUBS/date"
  run --separate-stderr "$TOOLKIT/bin/bb-nightly-summary" "$FIX"
  assert_line --partial "2026-11-10 orders-api"
}

@test "creates no files" {
  cd "$BATS_TEST_TMPDIR"
  run "$TOOLKIT/bin/bb-nightly-summary" "$FIX"
  assert_file_not_exists "$BATS_TEST_TMPDIR/summary.txt"
  assert_equal "$(find "$BATS_TEST_TMPDIR" -newer "$FIX" -type f -not -path '*/stubs/*' | wc -l)" 0
}
```

Makefile target:

```make
test:
	mkdir -p reports
	tests/test_helper/bats-core/bin/bats --report-formatter junit --output reports tests/
```

## Marking notes

- The `substr(..., 9)` mutation fails the first and third tests.
- The script already propagates `bb-logs` failures because of `pipefail`; full marks need the test and the explanation, not a change.
- Any test writing outside `$BATS_TEST_TMPDIR` (for example to `/tmp/x`): criterion 1 fails.
