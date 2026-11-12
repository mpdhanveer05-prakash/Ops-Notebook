# C06-L21 Practical assignment: hints

Open one hint at a time.

<details><summary>Hint 1: where bb-nightly-summary finds bb-logs</summary>

It runs `"$here/bb-logs"` from its own directory. Run the script from `$TOOLKIT/bin` and it uses the real `bb-logs` next to it. To simulate a `bb-logs` failure, copy both into `$BATS_TEST_TMPDIR/bin` and replace the copy of `bb-logs` with a stub that exits 1.
</details>

<details><summary>Hint 2: a fixture that tests counting</summary>

Use different counts per service and level so a swapped column shows up: for example orders-api ERROR=2 WARN=1 INFO=3, menu-api ERROR=0 WARN=0 INFO=1 DEBUG=1, plus lines on the day before and after that must not be counted.
</details>

<details><summary>Hint 3: does a bb-logs failure propagate?</summary>

Look at the first lines of the script: which `set` options are on, and what does `pipefail` do to `bb-logs ... | awk ... | sort`? Write the test first, then decide whether the script needs a change.
</details>

<details><summary>Hint 4: the date stub</summary>

The script calls `date -d yesterday +%F`. A stub that prints `2026-11-10` for exactly those arguments and runs `/usr/bin/date "$@"` otherwise is enough. Put it first on `PATH` in that one test.
</details>

<details><summary>Hint 5: bats-file and JUnit</summary>

`load test_helper/bats-file/load`, then for example `assert_dir_not_exists` / `assert_file_not_exists` on paths the script must not create. JUnit: `bats --report-formatter junit --output reports tests/` writes `reports/report.xml` (create `reports/` first).
</details>
