---
id: C06-L21
course: C06
module: C06-M7
title: Testing scripts with bats
level: intermediate
type: hands-on
estimated_minutes: 135
prerequisites: [C06-L20, C06-L05]
environment: local-vm
cost: "Free"
tools: ["ubu1: Ubuntu Server 24.04 LTS with Bash 5.2", "bats-core 1.11.1 (pinned Git tag)", "bats-support 0.3.0, bats-assert 2.1.0, bats-file 0.4.0 (pinned Git tags)", "Git 2.43", "ShellCheck and shfmt from C06-L20"]
diagrams: []
labs: [C06-LAB21]
browser: {runtime: linux, mode: full}
deprecations: []
status: draft
last_reviewed: 2026-11-12
validated_on: null
---

# Testing scripts with bats

## 1. Lesson introduction

`bb-logs` and `check-orders` now pass ShellCheck. Does that mean they work? Change one character in `bb-logs` so that `--since 2026-11-10` silently drops every line **from** 2026-11-10, and ShellCheck is still happy. So is everyone who tries it on today's log, because today is after the 10th. The bug ships, and the finance report is short by a day.

Linting finds code that is probably wrong. **Tests** check that code does what it should. For shell scripts that means: given this input and these options, the script prints exactly this, writes exactly that to stderr, and exits with exactly this status. And because operations scripts talk to `curl`, `systemctl` and the clock, it also means replacing those with **stubs** so that you can test "the API timed out" or "the service is down" on a laptop, in a second, without breaking anything.

**bats** (Bash Automated Testing System) is the standard tool for this. Tests are Bash functions with a readable name; a test fails when any command in it fails. This lesson teaches you to write bats tests that check exit status, stdout and stderr; to test single functions by sourcing a script and whole scripts by running them; to isolate tests with setup, teardown and temporary directories; and to replace external commands with stubs to test failure paths. The lab has you write at least 20 tests for `bb-logs` and `check-orders`, then measures the suite with a **mutation test**: five planted bugs, of which your suite must catch at least four.

**The problem this lesson solves:** you need confidence that a change to a script did not break it, on input and failures that are hard to produce by hand, and you need that confidence automatically, before every merge.

## 2. Prerequisites

- Functions, `main "$@"`, and the `BASH_SOURCE` guard that lets a script be sourced ([C06-L05](L05_Functions_Arguments_And_Command_Line_Interfaces.md)).
- ShellCheck, shfmt and a house style ([C06-L20](L20_Linting_And_Formatting_With_ShellCheck_And_Shfmt.md)).
- `bb-logs` (C06-LAB05) and `check-orders` (C06-LAB03); the lab ships reference copies.

**Self-check:**
1. What does `[[ ${BASH_SOURCE[0]} == "$0" ]] && main "$@"` achieve?
2. How does Bash find the program to run for the word `curl`?
3. What is the difference between `$?`, stdout and stderr?

## 3. Learning objectives

After this lesson you will be able to:

1. **Write** bats-core tests that assert on exit status, stdout and stderr.
2. **Test** individual functions by sourcing a library and whole scripts by running them.
3. **Isolate** tests with setup, teardown and temporary directories.
4. **Replace** external commands (`curl`, `systemctl`, `date`) with stubs on `PATH` to test failure paths.

## 4. Conceptual explanation

### 4.1 Installing bats and its helper libraries

**bats-core** is the maintained version of bats (the original project stopped in 2016; if you find instructions for `sstephenson/bats`, they are for that old version). It has three common helper libraries:

| Library | Gives you |
|---|---|
| bats-support | output formatting used by the others (required by bats-assert) |
| bats-assert | `assert_success`, `assert_failure`, `assert_output`, `assert_line`, `refute_*` |
| bats-file | `assert_file_exists`, `assert_dir_exists`, `assert_file_contains` and more |

Ubuntu 24.04 packages bats (`apt install bats`), but for a project you want **every developer and CI runner on the same version**, so the usual approach is to pin them as Git tags inside the repository's `tests/` directory:

```bash
# Ubuntu 24.04 or Rocky 9, inside the project
mkdir -p tests/test_helper
git clone --depth 1 --branch v1.11.1 https://github.com/bats-core/bats-core.git   tests/test_helper/bats-core
git clone --depth 1 --branch v0.3.0  https://github.com/bats-core/bats-support.git tests/test_helper/bats-support
git clone --depth 1 --branch v2.1.0  https://github.com/bats-core/bats-assert.git  tests/test_helper/bats-assert
git clone --depth 1 --branch v0.4.0  https://github.com/bats-core/bats-file.git    tests/test_helper/bats-file
tests/test_helper/bats-core/bin/bats --version
```

```text
Bats 1.11.1
```

Teams then either commit these directories (vendoring: works offline, versions visible in review) or add them as Git submodules (`git submodule add`, pinned to a commit). Either way, record the versions. The examples in this lesson were run with exactly these tags.

### 4.2 The shape of a test file

A test file ends in `.bats`. It is Bash with one addition: `@test "name" { ... }` blocks.

```bash
#!/usr/bin/env bats
# tests/bb-logs.bats

setup() {
  load test_helper                 # tests/test_helper.bash: loads bats-support and bats-assert
  common_setup                     # our own: stub directory, sample log
}

@test "an unknown option is a usage error (exit 2)" {
  run "$TOOLKIT/bin/bb-logs" --bogus
  assert_failure 2
  assert_output --partial "unknown option '--bogus'"
}
```

Rules that explain almost every surprise:

- **Each `@test` runs in its own subshell**, after `setup` and before `teardown`. Variables set in one test do not leak into another.
- **A test fails if any command in it returns non-zero** (bats runs test bodies with `set -e` semantics). `[ "$x" -eq 2 ]` on its own line is therefore an assertion.
- **`run` captures instead of failing.** `run cmd args` runs the command, never fails itself, and sets `$status` (exit code), `$output` (stdout and stderr combined) and `${lines[@]}` (output split into lines). You then assert on those.
- `run --separate-stderr cmd` keeps stderr apart in `$stderr` (and `${stderr_lines[@]}`), so you can check that errors go to stderr and data to stdout.
- `run -2 cmd` asserts the exit status directly (here: 2) and `run !` asserts any non-zero status; bats-core 1.5 and later.
- **`load name`** sources `name.bash` relative to the test file. `$BATS_TEST_DIRNAME` is the directory of the test file; `$BATS_TEST_TMPDIR` is a fresh temporary directory for each test, deleted afterwards.

Run tests with `bats tests/` (all files) or `bats tests/bb-logs.bats`; `--filter 'csv'` runs tests whose names match; `--tap` prints TAP format for CI; `--jobs 4` runs files in parallel (needs GNU parallel).

### 4.3 Assertions

bats-assert turns `$status` and `$output` checks into one-liners with good failure messages:

| Assertion | Passes when |
|---|---|
| `assert_success` / `assert_failure` | `$status` is 0 / non-zero |
| `assert_failure 2` | `$status` is exactly 2 |
| `assert_output "text"` | the whole output equals `text` |
| `assert_output --partial "text"` | output contains `text` |
| `assert_output --regexp '^bb-logs [0-9.]+$'` | output matches an extended regex |
| `assert_line "text"` / `assert_line --index 0 "text"` | some line / line 0 equals `text` (`--partial` works here too) |
| `refute_output --partial "x"` / `refute_line ...` | the opposite |
| `assert_equal "$a" "$b"` | two values are equal |

When an assertion fails, it prints what it expected and what it got, for example:

```text
 ✗ csv_quote doubles embedded quotes (function test via source)
   (from function `assert_output' in file tests/test_helper/bats-assert/src/assert_output.bash, line 194,
    in test file tests/bb-logs.bats, line 128)
     `assert_output '"say ""hi"""'' failed

   -- output differs --
   expected : "say ""hi"""
   actual   : "say "hi""
   --
```

A plain command such as `[ "${#lines[@]}" -eq 4 ]` that fails shows only the command and its line number, which is why the assertion functions are worth loading. (Line numbers in the trace depend on the library version.)

Assert on the **exact** contract that matters: the exit code, a specific line, the absence of something. `assert_output --partial "OK"` passes for "NOT OK" too.

### 4.4 Whole scripts versus single functions

There are two ways to test shell code, and a good suite uses both.

**Run the script** as a user would, through `run "$TOOLKIT/bin/bb-logs" ...`. This tests option parsing, exit codes, stdout and stderr: the contract other people and cron rely on. It is the most valuable kind of test for operations scripts.

**Source the script and call one function.** Internal helpers such as `csv_quote` or `is_date` have many edge cases that are tedious to reach through the command line. If the script ends with the guard from C06-L05:

```bash
if [[ ${BASH_SOURCE[0]} == "$0" ]]; then
  main "$@"
fi
```

then `source bin/bb-logs` defines the functions **without running `main`**, and the test calls one directly:

```bash
@test "csv_quote doubles embedded quotes" {
  source "$TOOLKIT/bin/bb-logs"
  run csv_quote 'say "hi"'
  assert_output '"say ""hi"""'
}
```

Libraries (`lib/common.sh`) are sourced the same way. Without the guard, sourcing the script would run it, which is why the guard belongs in the house style. Two cautions: sourcing a script also runs its top-level code (here `set -euo pipefail` and the `source` of `common.sh`), so keep top-level code to declarations; and a function that calls `exit` ends the test's subshell, so test such functions through `run`, which runs them in a subshell of their own.

### 4.5 Isolation: setup, teardown and temporary directories

Tests must not depend on each other, on the order they run in, or on the machine's state. bats gives you hooks:

| Hook | Runs | Typical use |
|---|---|---|
| `setup_file` | once, before the first test in the file | expensive shared fixtures (build a large sample log once) |
| `setup` | before **each** test | load helpers, create stubs, put sample files in `$BATS_TEST_TMPDIR` |
| `teardown` | after each test, **even if it failed** | stop a background process, remove anything outside the temp dirs |
| `teardown_file` | once, after the last test | undo `setup_file` |

Temporary directories, all created and removed by bats:

- `$BATS_TEST_TMPDIR`: unique per test. Put everything a test writes here.
- `$BATS_FILE_TMPDIR`: shared by the tests of one file (for `setup_file` fixtures).
- `$BATS_RUN_TMPDIR`: for the whole run.

Never write to the real `/var/log/brewbase` or `/etc` in a test. Make the script's paths configurable (`BB_LOG_DIR`, `ORDERS_URL`, `BB_LIB_DIR`) so tests can point them at a temporary directory. That small design change, **dependency injection** through environment variables or options, is what makes scripts testable.

Variables set in `setup` are visible in the test; `export` them if the script under test (a child process) must see them. In a test, `VAR=value run cmd` passes `VAR` to that one command.

### 4.6 Stubs: replacing curl, systemctl and date

`check-orders` calls `systemctl is-active` and `curl`. In a test you do not want the real ones: the result would depend on the machine, and you could not produce "timed out" on demand. Because Bash finds commands by searching `PATH` from left to right, a directory of **stubs** placed **first** on `PATH` wins:

```bash
# in setup(): a private stub directory first on PATH
STUBS=$BATS_TEST_TMPDIR/stubs
mkdir -p "$STUBS"
PATH=$STUBS:$PATH

# a curl that pretends the request timed out
cat >"$STUBS/curl" <<'EOF'
#!/usr/bin/env bash
printf '%s\n' "$*" >>"$STUBS/curl.calls"   # record how we were called
exit 28                                     # curl's "operation timed out"
EOF
chmod +x "$STUBS/curl"
```

The reference `test_helper.bash` in the lab generalises this into `make_stub NAME`, whose behaviour each test sets through variables: `STUB_CURL_RC=28`, `STUB_CURL_OUT='{"status": "ok"}'`, `STUB_SYSTEMCTL_RC=3`. Then the failure paths become one-line tests:

```bash
@test "degraded: curl times out (exit 28) -> exit 1" {
  export STUB_CURL_RC=28 STUB_CURL_OUT=''
  run "$TOOLKIT/bin/check-orders"
  assert_failure 1
  assert_output --partial "did not answer within 2s"
}
```

**Recording calls** turns a stub into a **spy**: the test can assert how the script called the command, for example that it passed `--max-time 5` when `ORDERS_TIMEOUT=5`, or that it never called `curl` once `systemctl` said the service was down. That second check catches a real class of bug: doing work after the decision was already made.

Stubs only work for commands found through `PATH`. A script that calls `/usr/bin/curl` with an absolute path cannot be stubbed this way; either call commands by name (and set `PATH` explicitly at the top for cron, C06-L17), or make the path configurable (`CURL=${CURL:-curl}`). Builtins such as `echo`, `printf`, `read` and `[[` are not looked up in `PATH` at all.

### 4.7 Testing time-dependent code

"Yesterday" changes every day; a test that checks yesterday's summary passes today and fails tomorrow, or fails around midnight. Two fixes:

1. **Inject the clock.** Let the script take its notion of "now" from a variable: `bb-nightly-summary` uses `day=${BB_SUMMARY_DATE:-$(date -d yesterday +%F)}`. Tests set `BB_SUMMARY_DATE=2026-11-10` and use fixed sample data. This is the simplest and most robust approach.
2. **Stub `date`.** A `date` stub on `PATH` that prints a fixed value when called with the script's exact format, and calls the real `/usr/bin/date` otherwise:

```bash
cat >"$STUBS/date" <<'EOF'
#!/usr/bin/env bash
if [[ "$*" == "-d yesterday +%F" ]]; then echo 2026-11-10; else exec /usr/bin/date "$@"; fi
EOF
chmod +x "$STUBS/date"
```

Prefer injection: a `date` stub breaks as soon as someone changes the format string.

### 4.8 TAP output and CI

`bats --tap tests/` prints **TAP** (Test Anything Protocol), a simple text format that CI systems understand:

```text
1..30
ok 1 -h prints usage and exits 0
ok 2 -V prints the version
not ok 3 an unknown option is a usage error (exit 2) with a message on stderr
# (in test file tests/bb-logs.bats, line 22)
```

`bats --formatter junit` writes JUnit XML for CI test reports. Exit status is 0 only if every test passed. C11-L05 runs `make lint test` (ShellCheck, shfmt, bats) on every pull request; the pinned bats in `tests/test_helper` means CI needs nothing but Git and Bash.

### Key terms

- **bats-core:** the maintained Bash Automated Testing System; `@test` blocks run in subshells.
- **`run`:** runs a command and captures `$status`, `$output`, `${lines[@]}` (and `$stderr` with `--separate-stderr`).
- **assertion:** a check that fails the test with a clear message (`assert_success`, `assert_output`...).
- **fixture:** prepared input for tests (a sample log), created in `setup` or `setup_file`.
- **stub / spy:** a fake command placed first on `PATH`; a spy also records how it was called.
- **dependency injection:** making paths, URLs and the clock configurable so tests can replace them.
- **mutation testing:** planting small bugs on purpose and checking that the suite fails; it measures the suite, not the code.

## 5. Architecture and working principles

What happens when you type `bats tests/`:

1. **Discover.** bats finds every `*.bats` file and **preprocesses** it: each `@test "name" { ... }` becomes an ordinary Bash function with a generated name. That is why test files are Bash with one extra keyword, and why ShellCheck can lint them (`shellcheck --shell=bats` in 0.9 and later, or with a `# shellcheck shell=bats` directive).
2. **Per file:** source the file once to count tests, run `setup_file` if present, then for each test:
3. **Per test, in a fresh subshell:** create `$BATS_TEST_TMPDIR`, run `setup`, run the test function with errexit, then run `teardown` whatever happened. Any failing command in setup or the test marks the test `not ok` and records the line and output.
4. **Report** each result as it finishes (pretty format on a terminal, TAP or JUnit on request), then `teardown_file`, and exit 0 only if every test passed.

For the code under test, the important boundary is the **process**. A script run with `run "$TOOLKIT/bin/bb-logs"` is a child process: it sees exported variables and `PATH`, including the stub directory, and nothing else from the test. A sourced script runs **inside** the test's shell: it sees everything and can change everything, including `set -e` and traps. Whole-script tests are therefore closer to reality; function tests are faster and more precise. A suite with both, plus stubs at the process boundary (`curl`, `systemctl`), gives fast, deterministic tests of exactly the decisions the script makes.

**Mutation testing** checks the suite itself. A tool (in the lab, `files/mutate.sh`) copies the code, changes one small thing (a `<` into `<=`, an exit code 2 into 0), and runs the suite. If the suite still passes, that mutant **survived**: no test checks that behaviour. A suite with high line coverage can still let mutants survive if its assertions are vague (`assert_failure` instead of `assert_failure 2`).

## 6. Real-world engineering examples

Illustrative scenarios.

- **The flag that flipped.** A refactor of a deployment script swapped two `case` branches so that `--dry-run` performed the real deployment. There were tests, but they only checked `assert_success`. A test asserting that `--dry-run` never calls the (stubbed) `kubectl apply` would have failed immediately.
- **Testing the outage path.** A health-check script had never been run while the service was actually down. When it finally was, it crashed on an empty `curl` response and reported "OK" because of a pipeline. Stubbed `curl` failures (exit 7, 22, 28) in tests now cover every path in seconds.
- **The midnight test.** A test of a daily report passed in CI all day and failed for the 20 minutes after midnight UTC, because the fixture's "today" was computed at setup. Injecting the date through an environment variable made it deterministic.
- **The suite that measured nothing.** A team reported "100% of functions tested". A mutation run showed that 6 of 10 planted bugs survived: the tests ran every function but asserted only that they exited 0.

## 7. Technical demonstration

On **ubu1 (Ubuntu 24.04)**. The outputs were produced with bats-core 1.11.1, bats-support 0.3.0 and bats-assert 2.1.0, running the lab's reference suite in Git Bash on Windows (much slower than Linux, otherwise identical).

### 7.1 A first suite and its output

```bash
cd ~/c06-lab21                       # the lab's work directory
tests/test_helper/bats-core/bin/bats tests/
```

```text
bb-logs.bats
 ✓ -h prints usage and exits 0
 ✓ -V prints the version
 ✓ an unknown option is a usage error (exit 2) with a message on stderr
 ...
check-orders.bats
 ✓ healthy: service active and /healthz ok -> exit 0, OK line
 ✓ asks systemctl about the configured service
 ...
 ✓ prints exactly one line

29 tests, 0 failures
```

### 7.2 Separate stdout and stderr

```bash
@test "malformed lines are skipped and counted on stderr" {
  run --separate-stderr "$TOOLKIT/bin/bb-logs" "$LOG"
  assert_success
  refute_output --partial "not a log line"
  [[ $stderr == *"skipped 1 malformed line(s)"* ]]
}
```

With plain `run`, the warning would be part of `$output` and `${lines[@]}` would count it. `--separate-stderr` (bats-core 1.5 and later; call `bats_require_minimum_version 1.5.0` once, as the reference `test_helper.bash` does, or bats warns) keeps the data contract (stdout) and the diagnostics (stderr) apart, as the house style demands.

### 7.3 A spy proving what was not called

```bash
@test "down: service inactive -> exit 2 and curl never called" {
  export STUB_SYSTEMCTL_RC=3            # systemctl is-active: 3 means inactive
  run "$TOOLKIT/bin/check-orders"
  assert_failure 2
  assert_output --partial "DOWN: brewbase-orders is not active"
  [ ! -e "$STUBS/curl.calls" ]
}
```

### 7.4 See a test catch a bug

```bash
sed -i 's/< "\$since"/<= "$since"/' bin/bb-logs        # plant the bug from the introduction
tests/test_helper/bats-core/bin/bats tests/bb-logs.bats --filter since
git checkout bin/bb-logs                                # or undo the edit by hand
```

```text
 ✓ --since without a value is a usage error
 ✓ --since rejects a date that is not YYYY-MM-DD
 ✗ --since keeps lines on the date itself (inclusive)
   (in test file tests/bb-logs.bats, line 72)
     `[ "${#lines[@]}" -eq 4 ]' failed
```

### 7.5 TAP for CI

```bash
tests/test_helper/bats-core/bin/bats --tap tests/ | head -n 3
```

```text
1..29
ok 1 -h prints usage and exits 0
ok 2 -V prints the version
```

## 8. Hands-on lab

The full lab is in [`../labs/LAB21_A_Test_Suite_For_Bb_Logs_And_Check_Orders/README.md`](../labs/LAB21_A_Test_Suite_For_Bb_Logs_And_Check_Orders/README.md). Summary:

- **Objective:** write at least 20 bats tests for `bb-logs` and `check-orders` covering option parsing, empty input, malformed lines, and `curl` and `systemctl` failures simulated with stubs.
- **Environment and cost:** ubu1 (any Linux with Bash 5 and Git); free; about 75 minutes. `setup.sh` creates `~/c06-lab21` with the two scripts and installs pinned bats-core, bats-support, bats-assert and bats-file in `tests/test_helper/`.
- **Validation:** `bash check.sh` requires at least 20 tests that all pass, then runs `files/mutate.sh`, which plants five bugs one at a time; your suite must catch at least four.
- **Cleanup:** `bash cleanup.sh`.

**Browser practice:** this lesson's page runs bats in the browser VM against the same two scripts; try the stub examples from section 4.6 there first.

## 9. Common mistakes and troubleshooting

| Symptom | Likely cause | Fix |
|---|---|---|
| `assert_success: command not found` | Helper libraries not loaded | `load test_helper/bats-support/load` and `.../bats-assert/load` (in `setup` or a helper file) |
| Test passes although the command failed | Command run with `run` but nothing asserted on `$status` | Add `assert_success` / `assert_failure N` |
| Test fails at the command itself, no assertion reached | Command run **without** `run` and it exited non-zero | Use `run` when you expect a failure |
| `BW02: Using flags on 'run' requires ...` | `run --separate-stderr` or `run -N` without declaring the version | `bats_require_minimum_version 1.5.0` |
| Stub ignored, real `curl` runs | Script calls `/usr/bin/curl`, or stub not executable, or `PATH` set after the script started | Call by name; `chmod +x`; set `PATH` in `setup` |
| Tests pass alone, fail together | Shared state: a fixed path such as `/tmp/out` | `$BATS_TEST_TMPDIR` for everything |
| Sourcing the script runs it | No `BASH_SOURCE` guard around `main "$@"` | Add the guard |
| A sourced function's `exit` ends the test | `exit` inside the function, called without `run` | Call it with `run` |
| Tests depend on today's date | Real clock | Inject the date (`BB_SUMMARY_DATE`) or stub `date` |
| `${lines[@]}` count is off by one | Warnings on stderr mixed into output | `run --separate-stderr` |

## 10. Best practices

- **Test the contract first:** exit codes, stdout lines, stderr messages for each option and each failure path; then internal functions with tricky edge cases.
- **Be exact:** `assert_failure 2`, `assert_line --index 0 "..."`, `refute_output`; vague assertions let bugs survive.
- **One behaviour per test, named as a sentence** that says what should happen; the name is the documentation when it fails.
- **Isolate:** everything in `$BATS_TEST_TMPDIR`, stubs on a private `PATH`, configuration through variables.
- **Stub at the process boundary** (`curl`, `systemctl`, `ssh`, `date`) and record calls when "what was called" matters.
- **Pin the test tools** in the repository (tags or submodules) and run `make test` locally and in CI the same way.
- **Measure the suite occasionally with mutations**; every surviving mutant is a missing assertion.
- **Write the failing test first when fixing a bug**, so it can never come back unnoticed.

## 11. Knowledge check

1. **(Output prediction)** A test contains `run false` and nothing else. Does it pass? What about a test that contains only `false`?
2. **(Multiple choice)** Which variable holds only standard error after `run --separate-stderr cmd`? a) `$output` b) `$stderr` c) `${lines[1]}` d) `$BATS_STDERR`
3. **(Practical)** Write a test that checks `check-orders` exits 1 and says "did not answer within 5s" when `curl` times out and `ORDERS_TIMEOUT=5`.
4. **(Conceptual)** Why can a stub on `PATH` replace `curl` but not `printf`? What design choice in a script makes `curl` stubbable?
5. **(Scenario)** A test sources `bin/bb-logs` to test `csv_quote`, and the whole test run hangs waiting for input. Explain and fix.
6. **(Conceptual)** What is the difference between `setup` and `setup_file`, and when would you use each?
7. **(Scenario)** A report script prints yesterday's date in its header. How do you make its test pass on every day of the year?
8. **(Conceptual)** Your suite has 25 passing tests, but a mutation run shows 3 of 5 mutants survived. What does that tell you, and what do you change?
9. **(Practical)** Give the command that runs only tests whose names contain "csv" and prints TAP.

Answers with explanations: [`../exercises/L21_answers.md`](../exercises/L21_answers.md)

## 12. Practical assignment

**Test `bb-nightly-summary`.** The C06-LAB17 script `bb-nightly-summary` calls `bb-logs` and summarises one day per service and level.

1. Write `tests/bb-nightly-summary.bats` with at least 8 tests: a fixture log covering two services and four levels on two days; the correct counts for `BB_SUMMARY_DATE`; services sorted by name; a day with no lines (no output, exit 0); extra arguments passed through to `bb-logs`; behaviour when `bb-logs` fails (decide what should happen, test it, and fix the script if it does not).
2. Without `BB_SUMMARY_DATE`, the script uses `date -d yesterday`. Write one test that stubs `date` to prove this default works, and explain in a comment why the other tests inject the date instead.
3. Use `bats-file` for at least one assertion about files (for example that the script creates no files).
4. Make the suite run with `make test` and produce JUnit XML in `reports/`.

**Acceptance criteria:**

- At least 8 tests, all passing, with no test touching anything outside `$BATS_TEST_TMPDIR`.
- Changing `substr($1, 1, 10) == day` to `substr($1, 1, 9) == day` in the script makes at least one test fail.
- A failure of `bb-logs` is reflected in the exit status of `bb-nightly-summary`, and a comment in the test names the line of the script that makes this so.
- `make test` writes `reports/report.xml`.

Hints (open only after a real attempt): [`../exercises/L21_hints.md`](../exercises/L21_hints.md) · Reference solution (open last): [`../exercises/L21_solution.md`](../exercises/L21_solution.md)

## 13. Lesson summary

- **bats-core** runs `@test` blocks in subshells; any failing command fails the test. Pin bats-core, bats-support, bats-assert and bats-file as tags in `tests/test_helper/`.
- **`run`** captures `$status`, `$output`, `${lines[@]}`; `--separate-stderr` adds `$stderr`. **bats-assert** gives exact, readable checks: `assert_success`, `assert_failure N`, `assert_output --partial/--regexp`, `assert_line --index`.
- **Run scripts** to test their contract; **source them** (with the `BASH_SOURCE` guard) to test single functions.
- **Isolate** with `setup`/`teardown`, `setup_file`/`teardown_file` and `$BATS_TEST_TMPDIR`; make paths and URLs configurable.
- **Stub** external commands with executables first on `PATH`; record calls to make them spies; **inject the clock** for time-dependent code.
- `--tap` and `--formatter junit` feed CI (C11). **Mutation testing** measures whether your assertions would notice real bugs.

## 14. Further learning

Optional. This lesson is complete without these.

- [GNU Bash Reference Manual](https://www.gnu.org/software/bash/manual/) (GNU Project): "Command Search and Execution" explains exactly why a stub first on `PATH` wins and why builtins cannot be stubbed this way.
- [The Missing Semester of Your CS Education](https://missing.csail.mit.edu/) (MIT CSAIL): the "Metaprogramming" lecture covers build systems and test automation around small tools like these.
- [Exercism (Python, Go, Bash and 70+ language tracks)](https://exercism.org/) (Exercism, non-profit): the Bash track's exercises are checked by bats test suites, a good way to read many real bats tests.
