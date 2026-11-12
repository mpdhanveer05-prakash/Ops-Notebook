# C06-LAB21 A test suite for bb-logs and check-orders

> Lesson: [C06-L21 Testing scripts with bats](../../lessons/L21_Testing_Scripts_With_Bats.md) · Tier: `local-vm` · Cost: free · About 75 minutes · Status: draft

## Objective

Write at least 20 bats tests for `bb-logs` and `check-orders` covering option parsing, empty input, malformed lines, and `curl` and `systemctl` failures simulated with stubs. Success: the suite passes, and a provided mutation script that introduces five bugs finds that your suite catches at least four.

## Environment and cost

ubu1 (Ubuntu 24.04), or any Linux with Bash 5, Git and network access to github.com for the pinned test libraries. Free. No `sudo`. About 75 minutes. The scripts also run in Git Bash on Windows, but bats is much slower there (about 3 minutes for 29 tests, against a few seconds on Linux).

## Prerequisites

C06-L21 read (sections 4.2 to 4.6 especially); C06-L05 (the `BASH_SOURCE` guard).

## Tools and versions

| Tool | Version | Source |
|---|---|---|
| bats-core | 1.11.1 | Git tag, cloned by `setup.sh` into `tests/test_helper/bats-core` |
| bats-support / bats-assert / bats-file | 0.3.0 / 2.1.0 / 0.4.0 | Git tags, same place |
| bb-logs, check-orders, lib/common.sh | reference copies 1.3.0 / 1.2.0 | `files/toolkit` |

## What you will build (sketch)

```text
~/c06-lab21/
  bin/bb-logs  bin/check-orders  lib/common.sh       the code under test (do not change it)
  tests/test_helper/{bats-core,bats-support,bats-assert,bats-file}   pinned, from setup.sh
  tests/test_helper.bash      your shared setup: load helpers, stub directory first on PATH, sample log
  tests/bb-logs.bats          options, filters, csv, empty input, malformed lines, stdin, BB_LOG_DIR
  tests/check-orders.bats     healthy / degraded / down with stubbed systemctl and curl, spy on calls
```

## Steps

### Step 1: set up and read the code under test

```bash
cd ~/c06-labs/LAB21_A_Test_Suite_For_Bb_Logs_And_Check_Orders
bash setup.sh
cd ~/c06-lab21
bin/bb-logs -h; bin/check-orders -h
```

List the behaviours worth testing: every option and error message, each exit code (0, 1, 2 for `bb-logs`; 0, 1, 2, 3 for `check-orders`), and each branch in `check-orders` (inactive service, curl exit 28, other curl failures, a body without `"status": "ok"`).

### Step 2: the helper file

Create `tests/test_helper.bash` that calls `bats_require_minimum_version 1.5.0`, sets `TOOLKIT` to the directory above `tests/`, loads bats-support and bats-assert, and defines a `common_setup` function that creates `$BATS_TEST_TMPDIR/stubs`, puts it first on `PATH`, and writes a small sample log with at least one malformed line.

### Step 3: bb-logs tests

Start with `-h`, `-V` and one usage error. Run them:

```bash
tests/test_helper/bats-core/bin/bats tests/
```

Then filters (`--since` on the boundary date, `--level` in lower case, `--service`), `--format csv` with a message containing a comma and quotes, empty input, a last line without a newline, `-` for stdin, and the malformed-line warning on stderr (`run --separate-stderr`). Add one test that sources `bin/bb-logs` and calls `csv_quote` directly.

### Step 4: check-orders tests with stubs

Write stubs for `systemctl` and `curl` that record their arguments and take their exit status and output from variables. Test healthy, inactive (and that `curl` is never called), timeout (28), refused (7), HTTP error (22), wrong body, an unknown option, and that `ORDERS_TIMEOUT` and `ORDERS_URL` reach `curl`.

### Step 5: count and measure

```bash
tests/test_helper/bats-core/bin/bats --count tests/
BATS=tests/test_helper/bats-core/bin/bats bash ~/c06-labs/LAB21_A_Test_Suite_For_Bb_Logs_And_Check_Orders/files/mutate.sh .
```

Each `SURVIVED` line names a behaviour your tests do not pin down exactly. Add the missing assertion and run it again. (`mutate.sh` works on copies; your files are not changed.)

## Validation

```bash
bash check.sh
```

```text
PASS 29 tests (at least 20)
PASS tests exercise bin/bb-logs
PASS tests exercise bin/check-orders
PASS tests use stubs
PASS all tests pass
INFO mutation test (runs your suite five times)...
PASS mutation score: 5 of 5 caught
INFO   CAUGHT   M1: a curl timeout is reported as down, a refused connection as degraded (...)
```

The five mutants are listed so that you can see which behaviours were covered.

## Troubleshooting

| Symptom | Cause | Fix |
|---|---|---|
| `git clone` fails in setup | No network to github.com | Download the four tagged releases elsewhere and copy them into `tests/test_helper/` |
| `load: ... bats-assert/load.bash does not exist` | Wrong path in `load` | Paths are relative to the test file: `test_helper/bats-assert/load` |
| Real `systemctl` answers in a test | Stub directory not first on `PATH`, or stub not executable | `PATH=$STUBS:$PATH` in `setup`; `chmod +x` |
| A mutant `ERROR ... did not apply` | `bin/` was edited | Restore the scripts: `cp ~/c06-labs/LAB21_*/files/toolkit/bin/* bin/` |
| Line counts off by one | Warnings on stderr counted | `run --separate-stderr` |

## Cleanup

```bash
bash cleanup.sh
bash check.sh --cleaned
```

## Stretch goals

- Add `tests/common.bats` that sources `lib/common.sh` and tests `is_date` and `is_level` with boundary values.
- Run the suite with `--formatter tap` and `--report-formatter junit --output reports` and open the XML.
- Write a sixth mutant for `mutate.sh` that your suite does **not** catch, then add the test that catches it.
