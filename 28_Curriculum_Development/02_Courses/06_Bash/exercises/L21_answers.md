# C06-L21 Knowledge check: answers

1. `run false` **passes**: `run` never fails; it only records `$status=1`. Nothing asserted on it, so the test succeeds, which is a classic empty test. A test containing only `false` **fails**: test bodies run with errexit semantics, so a failing command fails the test.

2. **b) `$stderr`.** With `--separate-stderr`, `$output` and `${lines[@]}` hold stdout only, and `$stderr` / `${stderr_lines[@]}` hold standard error.

3. Using the reference helper's stubs:

   ```bash
   @test "degraded: timeout honours ORDERS_TIMEOUT" {
     export STUB_CURL_RC=28 STUB_CURL_OUT=''
     ORDERS_TIMEOUT=5 run "$TOOLKIT/bin/check-orders"
     assert_failure 1
     assert_output --partial "did not answer within 5s"
   }
   ```

   (`systemctl` must be stubbed to succeed, which the helper's default does.)

4. Bash finds external commands such as `curl` by searching `PATH`, so an executable named `curl` in a directory earlier in `PATH` is found first. `printf` is a **builtin**: Bash runs its own implementation without looking at `PATH`. (A function named `printf` could override it, but only inside the same shell.) The design choice: call external tools **by name** (or through a configurable variable such as `CURL=${CURL:-curl}`), not by absolute path.

5. The script has no `BASH_SOURCE` guard, so sourcing it runs `main` with the test's (empty) arguments; `bb-logs` with no file reads `$BB_LOG_DIR` or, in a variant, standard input, and waits. Fix the script: wrap the call as `if [[ ${BASH_SOURCE[0]} == "$0" ]]; then main "$@"; fi`. In the meantime, `run` the script with explicit input instead of sourcing it.

6. `setup` runs before **each** test (in that test's subshell); `setup_file` runs **once** per file before the first test. Use `setup` for anything that must be fresh per test (stubs, small fixtures in `$BATS_TEST_TMPDIR`); use `setup_file` for expensive, read-only shared fixtures (generating a large log once into `$BATS_FILE_TMPDIR`), exporting what tests need.

7. Inject the date: make the script use `${REPORT_DATE:-$(date -d yesterday +%F)}` and set `REPORT_DATE=2026-11-10` in the tests with matching fixtures. Keep one test that stubs `date` (or compares with `date -d yesterday +%F` computed in the test) to cover the default.

8. The tests exercise the code but do not check its results precisely enough: three realistic bugs would ship with a green suite. Read each surviving mutant and add the missing exact assertion (an exit code number, a boundary date, a quoted CSV field, a case-insensitive option), then re-run the mutation test.

9. `bats --filter csv --tap tests/` (with the pinned path: `tests/test_helper/bats-core/bin/bats --filter csv --tap tests/`).
