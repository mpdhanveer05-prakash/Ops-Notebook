---
id: C05-L16
course: C05
module: C05-M5
title: Testing automation with pytest
level: intermediate
type: hands-on
estimated_minutes: 180
prerequisites: [C05-L15]
environment: local
cost: "Free"
tools: ["Python 3.12 or newer (examples recorded with CPython 3.13.17)", "pytest 9.2.0, pytest-cov 7.1.0 (coverage 7.17.3), pytest-socket 0.8.1", "responses 0.26.3 with requests 2.34.2; respx 0.23.1 with httpx 0.28.1", "Typer 0.29.1 (only for the CliRunner example)"]
diagrams: []
labs: [C05-LAB16]
browser: {runtime: python, mode: full}
deprecations: []
status: draft
last_reviewed: 2026-11-12
validated_on: null
---

# Testing automation with pytest

## 1. Lesson introduction

In C05-L15 you built `brewctl`, a command-line tool that lists and cancels Brewbase orders, checks health and reports on logs. Now imagine the change request that arrives a month later: "make the error-rate warning start at 1 percent instead of 2". You edit one comparison, run the tool once against yesterday's log, see `WARN`, and ship it. Two weeks later somebody notices that `brewctl orders cancel` has been cancelling the wrong orders since the same release, because you also "tidied" a loop while you were in the file.

Automation code is unusual among software: it is often small, written in a hurry, run by one person, and **it has its hands on production**. A script that deletes old backups, cancels stuck orders or rotates credentials does real damage when it is wrong, and it is wrong in exactly the cases nobody runs by hand: the empty log, the API that returns 503, the threshold hit exactly, the second page of results.

**Automated tests** are small programs that run your code with known inputs and check the outputs. They are how you change a tool on Friday afternoon without fear. This lesson teaches **pytest**, the de facto standard test runner for Python, applied to operations code: plain `assert` statements, fixtures, parametrised tables of thresholds, and above all **isolation**: tests that never touch the real network, the real disk outside a temporary folder, the real clock or the real `systemctl`. It ends with coverage measurement and the judgement that matters: which untested lines can hurt you.

**The problem this lesson solves:** you cannot safely change automation that you can only test by running it against production; a fast, offline test suite lets you prove each behaviour, including failures, in seconds.

## 2. Prerequisites

- `brewctl` from [C05-L15](L15_Command_Line_Tools_With_Argparse_And_Typer.md): `argparse` subcommands, exit codes, `main(argv)`. The lab ships a reference copy (version 0.4.0), so you can start even if yours differs.
- Functions and modules (C05-L05), exceptions (C05-L08), `subprocess.run` (C05-L09), `requests` and pagination (C05-L12, C05-L13).
- A terminal and a virtual environment created with `python3 -m venv .venv` (C05-L01; environments are covered in depth in C05-L17).

**Self-check:**
1. What does `main(["orders", "list"])` return when `BREWCTL_TOKEN` is not set, and why is a return value easier to test than `sys.exit()`?
2. What exception does `requests` raise when nothing is listening on the target port?
3. Why is `subprocess.run([...], check=False)` followed by a look at `returncode` sometimes better than `check=True`?

## 3. Learning objectives

After this lesson you will be able to:

1. **Write** pytest tests with plain asserts, fixtures and parametrisation for automation code.
2. **Isolate** tests from the network, filesystem and clock with `tmp_path`, `monkeypatch` and HTTP mocking.
3. **Test** subprocess calls and CLIs without running the real commands.
4. **Measure** coverage and decide which untested paths matter for an operations tool.

## 4. Conceptual explanation

### 4.1 Why test automation code at all

Three properties make operations code worth testing more than its size suggests:

- **It acts.** A bug in a report produces a wrong number; a bug in `cleanup-snapshots` deletes the wrong snapshots. The cost of a mistake is set by what the tool can do, not by how many lines it has.
- **Its important paths are the rare ones.** The happy path runs every day and you would notice it breaking. The 503 from the API, the empty file, the order that is already shipped (HTTP 409), the value sitting exactly on a threshold: these occur once a month, usually at night, and are exactly where untested code hides.
- **It is changed by people who did not write it.** The on-call engineer adding a flag at 02:00 has no time to re-read your design. A test suite tells them in ten seconds whether they broke something.

A **test** is a function that sets up a known situation, calls the code under test, and checks the result. A **unit test** checks one function or class in isolation; an **integration test** checks several pieces together, often with a real dependency such as a database. For automation tools most value comes from fast unit tests of the logic (parsing, thresholds, decisions), plus a few tests of the CLI as a whole with every external system replaced by a fake.

### 4.2 How pytest finds and runs tests

pytest is a third-party package (`pip install pytest`). When you run `pytest` (or, more reliably, `python -m pytest`, which guarantees the interpreter of your active environment), it:

1. **Discovers** tests: it walks the directories given (or `testpaths` from `pyproject.toml`), collects files named `test_*.py` or `*_test.py`, and inside them functions named `test_*` and methods of classes named `Test*`.
2. **Runs** each test function, injecting any **fixtures** it asks for by parameter name (section 4.3).
3. **Reports** each result: `.` passed, `F` failed (an assertion was false), `E` error (the setup itself crashed), `s` skipped, `x` expected failure.

You write checks with the plain `assert` statement. pytest **rewrites** asserts in test modules when it imports them, so a failure shows the values on both sides instead of a bare `AssertionError`:

```text
>       assert report["errors_5xx"] == 3
E       assert 2 == 3
```

There is no `assertEqual` family to learn, which is the main reason pytest replaced the standard library's `unittest` style in most projects (pytest still runs `unittest` tests).

Options you will use every day:

| Option | Effect |
|---|---|
| `-q` / `-v` | Quieter or more verbose output |
| `-x` | Stop at the first failure (fast feedback while fixing) |
| `-k "expr"` | Run only tests whose names match: `-k "cancel and not unreachable"` |
| `--lf` | Re-run only the tests that failed last time |
| `-ra` | At the end, list the reason for every non-passing test |
| `tests/test_cli.py::test_version` | Run one test by its **node ID** |

To check that something **raises**, use `pytest.raises` as a context manager; `match=` checks the message with a regular expression:

```python
with pytest.raises(ValueError, match="must not be greater"):
    classify(3.0, warn=10.0, crit=5.0)
```

### 4.3 Fixtures, scopes and conftest.py

A **fixture** is a function decorated with `@pytest.fixture` that prepares something a test needs. A test receives it simply by naming it as a parameter. If the fixture uses `yield` instead of `return`, the code after `yield` runs after the test, even if the test failed: that is your teardown.

```python
@pytest.fixture
def client():
    return OrdersClient("http://orders.test", "t0ken", timeout=1)

def test_cancel_ok(client):        # pytest calls client() and passes the result in
    ...
```

**Scope** controls how often a fixture is created: `function` (default, a fresh one per test), `class`, `module`, `package` or `session` (once per run). Use wider scopes only for expensive, read-only things such as a large sample log parsed once; anything a test can modify should be function-scoped, or tests start depending on each other's leftovers, and the suite passes or fails depending on test order.

Fixtures shared across files go in a file named **`conftest.py`** in the tests directory. pytest loads it automatically; you never import it.

pytest ships **built-in fixtures**; three matter most for operations code:

- **`tmp_path`**: a `pathlib.Path` to a fresh, empty, per-test directory. Write sample logs, configs and state files there instead of anywhere real.
- **`monkeypatch`**: temporarily replace an attribute, dictionary item or environment variable, automatically undone after the test (`setattr`, `setenv`, `delenv`, `chdir`).
- **`capsys`**: captures what the code printed; `capsys.readouterr()` returns an object with `.out` and `.err`.

A fixture can be a **factory**, returning a function, when tests need several variations. The lab's `make_log` fixture writes a log with whichever HTTP statuses a test asks for:

```python
@pytest.fixture
def make_log(tmp_path):
    def _make(statuses, junk=0):
        lines = [GOOD.format(status=s) for s in statuses] + ["not a log line"] * junk
        path = tmp_path / "access.log"
        path.write_text("\n".join(lines) + "\n", encoding="utf-8")
        return path
    return _make
```

### 4.4 Parametrize: one test, a table of cases

Thresholds are where off-by-one bugs live. Is 90 percent disk usage with `crit=90` critical or not? Your requirement says "at or above", so the test must include the exact boundary. `@pytest.mark.parametrize` turns a table into separate test cases, each reported individually:

```python
@pytest.mark.parametrize(("value", "expected"), [
    (0.99, "OK"),
    (1.0, "WARN"),   # boundary: warn is inclusive
    (4.99, "WARN"),
    (5.0, "CRIT"),   # boundary: crit is inclusive
])
def test_classify_table(value, expected):
    assert classify(value, warn=1.0, crit=5.0) == expected
```

Write boundary tables as **just below, exactly at, just above** each threshold. The lab checks your suite by deliberately changing `>=` into `>` in `classify()`; only a test at exactly the threshold catches that.

### 4.5 Isolation: no network, no real disk, no clock, no real commands

A test that depends on the outside world is **flaky**: it fails for reasons that have nothing to do with your code (the API was slow, the CI runner has no internet, it ran at midnight). Flaky tests teach people to ignore red builds, which is worse than no tests. Isolate every boundary:

**Environment variables and functions: `monkeypatch`.**

```python
def test_orders_needs_token(monkeypatch, capsys):
    monkeypatch.delenv("BREWCTL_TOKEN", raising=False)
    assert main(["orders", "list"]) == 2
```

`monkeypatch.setattr(module.thing, "name", replacement)` swaps a function for the duration of one test. Patch the name **where it is looked up**: if `disk.py` does `import shutil` and calls `shutil.disk_usage`, patch `disk.shutil.disk_usage` (or `shutil.disk_usage`, same object). If it did `from shutil import disk_usage`, you must patch `disk.disk_usage`, because `disk` holds its own reference.

**Mocks: `unittest.mock`.** The standard library's `MagicMock` is an object that accepts any call and records it. You can set `return_value` or `side_effect` (an exception to raise, or a function to call) and later assert how it was called: `fake.assert_called_once_with(...)`. `unittest.mock.patch("module.name")` does the same replacing as `monkeypatch.setattr`, as a decorator or context manager. In pytest code `monkeypatch` is usually simpler; `MagicMock` is the tool when you need to inspect calls.

**The filesystem: `tmp_path`.** Never point tests at `/var/log`; create the file you need in `tmp_path`.

**The clock.** Code that asks "is this order older than 30 minutes?" must not call `datetime.now()` deep inside. Pass `now` as a parameter with a default, or isolate it in one small function you can patch. Then a test can say "it is 02:00 on 12 November" and get the same answer every time. (Libraries such as `time-machine` freeze time globally, but an explicit parameter is simpler and makes the dependency visible.)

**HTTP: `responses` for `requests`, `respx` for `httpx`.** These libraries intercept the HTTP library itself, so your real client code runs unchanged but no packet leaves the machine. You register what each URL should answer, including errors:

```python
@responses.activate
def test_server_error_becomes_api_error(client):
    responses.get("http://orders.test/orders", status=503)
    with pytest.raises(ApiError) as info:
        client.list_orders()
    assert info.value.status == 503
```

Passing an exception as the `body` (`body=requests.ConnectionError("refused")`) simulates an API that is down. `responses.calls` records every request, so you can assert on headers (was the token sent?) and query strings (was `page=2` requested?). With `httpx`, `respx.mock` and `respx.get(url).mock(return_value=httpx.Response(200))` play the same role.

**Guard rail: forbid the network.** The `pytest-socket` plugin makes any socket use raise `SocketBlockedError` when you pass `--disable-socket`. Then a test that you forgot to mock fails loudly on your laptop instead of silently calling a real API.

### 4.6 Testing subprocess calls and CLIs

Automation often wraps commands such as `systemctl`, `df` or `git`. You do not want tests to restart services. Isolate the call in one function and replace `subprocess.run` in tests with a fake that returns a `subprocess.CompletedProcess`:

```python
fake = MagicMock(return_value=subprocess.CompletedProcess(["systemctl"], 0, stdout="active\n", stderr=""))
monkeypatch.setattr(disk.subprocess, "run", fake)
assert disk.service_active("nginx") is True
fake.assert_called_once_with(["systemctl", "is-active", "nginx"], capture_output=True, text=True, timeout=10)
```

The last line is important: it proves you built the right argument list (no shell string, a timeout present), which is the part most likely to be wrong.

For the CLI itself there are two styles:

- **Call `main(argv)` directly.** Because `brewctl.cli.main` takes an argument list and *returns* an exit code, a test is one line: `assert main(["logs", "report", str(path)]) == 1`. `argparse` still calls `sys.exit(2)` for bad arguments and `sys.exit(0)` for `--version`; catch those with `pytest.raises(SystemExit)` and check `.value.code`.
- **`CliRunner`** for Click and Typer applications: `CliRunner().invoke(app, ["--base-url", "http://api.test"])` returns a result with `.exit_code` and `.output`, catching `SystemExit` for you.

A few end-to-end tests that run the installed command with `subprocess.run(["brewctl", ...])` are worth having too, mainly to prove the entry point is installed (C05-L18), but keep them few: they are slower and harder to isolate.

### 4.7 Coverage: measuring what the tests ran

**Coverage** records which lines (and branches) of your code executed during the tests. `coverage.py` does the measuring; the `pytest-cov` plugin wires it into pytest:

```bash
python -m pytest --cov=brewctl --cov-branch --cov-report=term-missing
```

- **Line (statement) coverage** asks "did this line run?".
- **Branch coverage** (`--cov-branch`) also asks "did each `if` go both ways?". A line such as `if failed == len(ids): return 3` can be "covered" by a test where the condition was false, while the `return 3` path was never tried. Branch coverage reports that as a partial branch.
- `--cov-fail-under=80` makes the run fail when the total drops below 80 percent, which is how a CI pipeline enforces a floor.

Coverage tells you what was **not** tested; it does not prove that what ran was checked (a test with no assert still "covers" code). Use the `Missing` column as a to-do list and ask of each uncovered line: **what happens to production if this is wrong?** For an operations tool, prioritise:

1. Anything that **deletes, cancels, changes or restarts**.
2. **Error handling**: API down, 4xx/5xx, timeouts, malformed input. These are the paths you cannot easily try by hand.
3. **Decisions**: thresholds, filters, "is this order stuck?".
4. **Exit codes**, because schedulers and alerting depend on them (C05-L21).

Lines you can reasonably leave: `if __name__ == "__main__":`, a text-formatting branch already exercised in JSON mode, defensive code for "cannot happen" states. 80 percent branch coverage of the core modules is a sensible floor for a team tool; 100 percent is rarely worth chasing.

### Key terms

- **Test discovery:** pytest's rules for finding `test_*.py` files and `test_*` functions.
- **Assertion rewriting:** pytest's import hook that makes failed `assert`s show both values.
- **Fixture:** a function that provides a test's resources, injected by parameter name; `yield` gives teardown.
- **Fixture scope:** how often a fixture is created (`function` to `session`).
- **conftest.py:** a file of shared fixtures that pytest loads automatically.
- **Parametrize:** running one test over a table of inputs and expected outputs.
- **Monkeypatch:** temporary, auto-reverted replacement of attributes and environment variables.
- **Mock:** a stand-in object that records calls (`MagicMock`).
- **Flaky test:** a test whose result changes without any code change.
- **Branch coverage:** the share of decision outcomes that the tests exercised.
- **Mutation:** a deliberate small bug inserted to check whether the tests notice it.

## 5. Architecture and working principles

What happens when you type `python -m pytest --disable-socket --cov=brewctl --cov-branch` in the `brewctl` project:

1. **Configuration.** pytest finds the project root and reads `[tool.pytest.ini_options]` from `pyproject.toml` (`testpaths = ["tests"]`, `addopts = "-ra"`). Installed plugins such as `pytest-cov` and `pytest-socket` register themselves automatically through package entry points. That is why you should **not** also pass `-p pytest_socket`: the plugin would be registered twice and pytest stops with "Plugin already registered under a different name".
2. **Coverage starts** before your package is imported, so module-level lines count.
3. **Collection.** pytest imports `tests/conftest.py`, then each `test_*.py`, rewriting `assert` statements as it imports them. Parametrised tests expand into one item per row, with IDs such as `test_classify_table[1.0-WARN]`.
4. **Per test,** pytest resolves the fixtures named in the signature (and the fixtures those fixtures need, such as `make_log` needing `tmp_path`), creates them, runs the test, then runs teardowns in reverse order. `monkeypatch` undoes every change; `tmp_path` directories of the last three runs are kept under the system temporary directory for debugging, older ones are deleted.
5. **Isolation layer.** `--disable-socket` replaces the socket functions so any real connection raises `SocketBlockedError`. `responses` and `respx` intercept *inside* `requests`' transport adapter and `httpx`'s transport, so mocked HTTP never needs a socket, while a forgotten real call fails immediately.
6. **Reporting.** Failures with rewritten assertion details, the `-ra` summary, coverage's table with `Missing` lines, and finally the exit status: 0 all passed, 1 some failed, 2 interrupted, 3 internal error, 4 usage error, 5 no tests collected. CI (C11) acts on that exit status, just as a scheduler acts on `brewctl`'s.

Design consequence: code is easy to test when **decisions are separated from side effects**. `classify()` and `summarise()` are pure functions (same input, same output, no I/O), so they need no mocks at all. The client wraps every HTTP call in one class; the CLI turns results into exit codes. Each boundary is a place where a test can cut.

## 6. Real-world engineering examples

Illustrative scenarios.

- **The cleanup job that deleted the newest backups.** A retention script kept "the last 7" backups and sorted names as strings. When names went from `backup-9.tar` to `backup-10.tar`, string order put 10 before 9 and the newest files were deleted. A parametrised test with names across the 9/10 boundary would have failed before release; the team added it, plus a dry-run default.
- **The health checker that was always green.** A wrapper treated any exception from the HTTP library as "skip this host" and exited 0. During an outage the checker reported every host healthy. A test that mocked `ConnectionError` and asserted a non-zero exit code exposed it in seconds.
- **The flaky pipeline.** A tool's tests called a staging API. Whenever staging was redeployed, the build failed and engineers learned to press "retry". After moving to `responses` and adding `--disable-socket` in CI, the suite went from 40 seconds to 2 and red builds meant something again.
- **Coverage as a review aid.** A reviewer read the `Missing` column of a pull request and saw that the new `--force` branch of a cancel command never ran in any test. Writing that test revealed that `--force` also skipped the dry-run check.

## 7. Technical demonstration

Run in any terminal (Linux, macOS or Windows) inside a virtual environment with the pinned packages installed (`python -m pip install pytest==9.2.0 pytest-cov==7.1.0 pytest-socket==0.8.1 responses==0.26.3 requests==2.34.2 respx==0.23.1 httpx==0.28.1 typer==0.29.1`). Outputs were recorded with CPython 3.13.17; paths are shown with `/` (Windows prints `\`).

### 7.1 A failing assert, rewritten

`disk.py` holds two small functions; `test_disk.py` tests them, plus one test that is wrong on purpose:

```python
# disk.py
import shutil
import subprocess


def disk_used_pct(path="/"):
    u = shutil.disk_usage(path)
    return round(100 * u.used / u.total, 1)


def service_active(name: str) -> bool:
    r = subprocess.run(["systemctl", "is-active", name], capture_output=True, text=True, timeout=10)
    return r.returncode == 0 and r.stdout.strip() == "active"
```

```python
# test_disk.py
import subprocess
from collections import namedtuple
from unittest.mock import MagicMock

import disk

Usage = namedtuple("Usage", "total used free")


def test_disk_used_pct(monkeypatch):
    monkeypatch.setattr(disk.shutil, "disk_usage", lambda path: Usage(1000, 905, 95))
    assert disk.disk_used_pct() == 90.5


def test_service_active_true(monkeypatch):
    fake = MagicMock(return_value=subprocess.CompletedProcess(["systemctl"], 0, stdout="active\n", stderr=""))
    monkeypatch.setattr(disk.subprocess, "run", fake)
    assert disk.service_active("nginx") is True
    fake.assert_called_once_with(["systemctl", "is-active", "nginx"], capture_output=True, text=True, timeout=10)


def test_service_inactive(monkeypatch):
    monkeypatch.setattr(disk.subprocess, "run",
                        lambda *a, **k: subprocess.CompletedProcess(a, 3, stdout="inactive\n", stderr=""))
    assert disk.service_active("nginx") is False


def test_wrong_on_purpose():
    report = {"requests": 200, "errors_5xx": 2}
    assert report["errors_5xx"] == 3
```

```bash
python -m pytest -q test_disk.py
```

```text
...F                                                                     [100%]
================================== FAILURES ===================================
____________________________ test_wrong_on_purpose ____________________________

    def test_wrong_on_purpose():
        report = {"requests": 200, "errors_5xx": 2}
>       assert report["errors_5xx"] == 3
E       assert 2 == 3

test_disk.py:30: AssertionError
=========================== short test summary info ===========================
FAILED test_disk.py::test_wrong_on_purpose - assert 2 == 3
1 failed, 3 passed in 0.14s
```

Note what did **not** happen: no `systemctl` ran (it does not even exist on the Windows machine where this was recorded), and the disk percentage came from fake numbers, so the tests give the same answer everywhere. Selecting tests by name:

```bash
python -m pytest -q -k "service and not inactive" test_disk.py
```

```text
.                                                                        [100%]
1 passed, 3 deselected in 0.01s
```

### 7.2 httpx with respx, and a Typer CLI with CliRunner

```python
# health.py
import httpx
import typer

app = typer.Typer()


def readyz(base_url: str) -> bool:
    try:
        r = httpx.get(f"{base_url}/readyz", timeout=2.0)
    except httpx.TransportError:
        return False
    return r.status_code == 200


@app.command()
def check(base_url: str = "http://127.0.0.1:3000"):
    ok = readyz(base_url)
    typer.echo("ready" if ok else "NOT ready")
    raise typer.Exit(0 if ok else 1)
```

```python
# test_health.py
import httpx
import respx
from typer.testing import CliRunner

from health import app, readyz


@respx.mock
def test_ready():
    respx.get("http://api.test/readyz").mock(return_value=httpx.Response(200))
    assert readyz("http://api.test") is True


@respx.mock
def test_connect_error_is_not_ready():
    respx.get("http://api.test/readyz").mock(side_effect=httpx.ConnectError("refused"))
    assert readyz("http://api.test") is False


@respx.mock
def test_cli_exit_code():
    respx.get("http://api.test/readyz").mock(return_value=httpx.Response(503))
    result = CliRunner().invoke(app, ["--base-url", "http://api.test"])
    assert result.exit_code == 1
    assert "NOT ready" in result.output
```

```bash
python -m pytest -q --disable-socket test_health.py
```

```text
...                                                                      [100%]
3 passed in 1.12s
```

With a single command, Typer makes the app *be* that command, so the arguments start directly with `--base-url`.

### 7.3 What `--disable-socket` does to a forgotten real call

```python
# test_net.py
import requests


def test_real_network():
    requests.get("http://example.com", timeout=2)
```

```bash
python -m pytest -q --disable-socket test_net.py
```

```text
>       raise SocketBlockedError("A test tried to use socket.getaddrinfo.")
E       pytest_socket.SocketBlockedError: A test tried to use socket.getaddrinfo.
```

The test fails at the DNS lookup, before any packet is sent. Without the flag it would pass on a laptop with internet and fail on an offline CI runner: a future flaky test, caught today.

### 7.4 The brewctl suite with branch coverage

With the lab's reference tests (33 tests across `test_thresholds.py`, `test_logparse.py`, `test_client.py` and `test_cli.py`):

```bash
python -m pytest -q --disable-socket --cov=brewctl --cov-branch --cov-report=term-missing --cov-fail-under=80
```

```text
.................................                                        [100%]
=============================== tests coverage ================================
Name                        Stmts   Miss Branch BrPart  Cover   Missing
-----------------------------------------------------------------------
src/brewctl/__init__.py         1      0      0      0   100%
src/brewctl/cli.py             77      3     22      2    93%   48-49, 95
src/brewctl/client.py          40      0     10      0   100%
src/brewctl/logparse.py        28      0     10      0   100%
src/brewctl/thresholds.py       8      0      6      0   100%
-----------------------------------------------------------------------
TOTAL                         154      3     48      2    97%
Required test coverage of 80% reached. Total coverage: 96.53%
33 passed in 1.27s
```

Reading `Missing`: lines 48-49 of `cli.py` print a *list* as text (the cancel tests only use JSON output); line 95 is `sys.exit(main())` under `if __name__ == "__main__":`. Neither changes what the tool *does*, so both are reasonable to leave. Had `Missing` shown the `return 3` for "every cancel failed", that would deserve a test today.

### 7.5 Proving the suite catches a real bug

Change `if value >= warn:` to `if value > warn:` in `thresholds.py` and re-run only the threshold tests:

```bash
python -m pytest -q tests/test_thresholds.py -p no:cov
```

```text
..F....                                                                  [100%]
...
E       AssertionError: assert 'OK' == 'WARN'
...
FAILED tests/test_thresholds.py::test_classify_table[1.0-WARN] - AssertionErr...
1 failed, 6 passed in 0.15s
```

This is **mutation testing** done by hand: insert a plausible bug and check that some test fails. Tools such as `mutmut` automate it; the lab's `check.sh` performs this one mutation for you. Undo the change afterwards.

## 8. Hands-on lab

The full lab is in [`../labs/LAB16_A_Test_Suite_For_Brewctl/README.md`](../labs/LAB16_A_Test_Suite_For_Brewctl/README.md). Summary:

- **Starting state:** `setup.sh` copies `brewctl` 0.4.0 (modules `logparse`, `thresholds`, `client`, `cli`) to `~/c05-lab16/brewctl`, creates `.venv` and installs the pinned test tools. There is one smoke test.
- **Your task:** write `tests/test_logparse.py`, `test_thresholds.py`, `test_client.py` and `test_cli.py` plus a `conftest.py`: log parsing including malformed lines, the threshold table with boundaries, the API client's pagination and error handling with `responses`, and CLI exit codes 0, 1, 2 and 3.
- **Validation:** `bash check.sh` runs your suite with `--disable-socket` and `--cov-branch --cov-fail-under=80`, then applies an off-by-one mutation to `classify()` in a copy and requires your suite to fail on it.
- **Cleanup:** `bash cleanup.sh`.

## 9. Common mistakes and troubleshooting

| Symptom | Cause | Fix |
|---|---|---|
| `collected 0 items` (exit 5) | Files or functions not named `test_*`; wrong directory | Rename; run from the project root; check `testpaths` |
| `ModuleNotFoundError: No module named 'brewctl'` | Package not installed in this venv, or `pytest` from another interpreter | `python -m pip install -e .`; always run `python -m pytest` |
| `fixture 'client' not found` | Fixture defined in another test file | Move it to `tests/conftest.py` |
| Patch has no effect; real function still runs | Patched where defined, but code did `from x import f` | Patch the name in the module that **uses** it |
| Test passes alone, fails in the full run | Shared state: module-level variable, wider fixture scope, an env var set without `monkeypatch` | Function-scoped fixtures; `monkeypatch.setenv`; no global state |
| `responses.ConnectionError: Connection refused by Responses - the call doesn't match any registered mock` | URL, method or query string differs from the registration | Print `responses.calls`; check the base URL and `match=` |
| `SocketBlockedError` | A real network call slipped through | Mock it; that is the plugin doing its job |
| `Plugin already registered` | `-p pytest_socket` given although the plugin auto-loads | Drop the `-p` option |
| `SystemExit: 2` escapes a test | `argparse` exits on bad input | Wrap in `pytest.raises(SystemExit)` and check `.code` |
| Coverage `No data was collected` | `--cov=` names a path, not the imported package, or the package is imported from another copy | `--cov=brewctl`; install with `-e .` |
| Tests pass but production fails at the boundary | No test exactly at the threshold | Parametrise below, at, above |

**Debugging tests:** `-x --lf` to iterate on the failure, `-vv` for full diffs of long dicts, `--pdb` to drop into the debugger at the failure, `print()` inside a test (pytest shows captured output for failing tests), and `pytest --fixtures` to list available fixtures.

**Security notes:** tests must never contain real tokens: use obvious fakes (`"test-token"`) and `monkeypatch.setenv`. Do not record real API responses that contain customer data as fixtures without scrubbing them.

## 10. Best practices

- **Test decisions directly** as pure functions; keep I/O at thin edges you can fake.
- **Boundaries in every threshold table:** below, at, above.
- **Test the failure paths first:** API down, 4xx/5xx, timeouts, empty and malformed input, partial failure.
- **Offline by default:** `--disable-socket` in CI; `responses`/`respx` for HTTP; `tmp_path` for files; an explicit `now` for time; a fake `subprocess.run` for commands.
- **Assert the argument list** passed to `subprocess.run` and the URL and headers sent to APIs.
- **`main(argv)` returns exit codes**, so the CLI is testable without subprocesses.
- **Use coverage as a to-do list,** with `--cov-branch` and a floor in CI, not as a score.
- **Keep the suite fast** (seconds) so people run it before every commit.

## 11. Knowledge check

1. **(Multiple choice)** Which file name will pytest collect by default? a) `tests_cli.py` b) `cli_tests.py` c) `test_cli.py` d) `testcli.py`
2. **(Conceptual)** Explain the difference between line coverage and branch coverage using `if failed == len(ids): return 3` as the example.
3. **(Output interpretation)** A run prints `E       assert 'OK' == 'WARN'` for `test_classify_table[1.0-WARN]`. What does each side mean, and what is the most likely bug in the code?
4. **(Practical)** Write a test that proves `brewctl orders list` exits 3 when the API answers 502, without any network access.
5. **(Scenario)** `inventory.py` contains `from subprocess import run` and calls `run([...])`. A colleague's test does `monkeypatch.setattr(subprocess, "run", fake)` and the real command still runs. Explain and fix.
6. **(Practical)** Write a fixture that creates a `config.yaml` in a temporary directory and sets `BREWCTL_CONFIG` to its path for one test only.
7. **(Scenario)** The suite passes on your laptop and fails in CI with `SocketBlockedError` in `test_report_upload`. What happened, and is the plugin wrong?
8. **(Decision)** Coverage shows three untested places: the text formatting of a table, the branch that retries a cancel after HTTP 503, and `if __name__ == "__main__"`. Which do you test first, and why?

Answers with explanations: [`../exercises/L16_answers.md`](../exercises/L16_answers.md)

## 12. Practical assignment

**Test the stuck-order detector.** Write `stuck.py` with `find_stuck(orders, now, max_age_minutes=30)` that returns the orders whose `status` is `PENDING` and whose `created_at` (ISO 8601 with time zone) is at least `max_age_minutes` old at `now`, and a CLI `main(argv)` that fetches orders through `OrdersClient`, prints the stuck IDs as JSON and exits 0 (none stuck), 1 (some stuck) or 3 (API error). Then write its test suite.

**Acceptance criteria:**

- At least one parametrised test with ages 29:59, 30:00 and 30:01 minutes, and statuses other than `PENDING` ignored.
- `now` is passed in; no test depends on the real clock.
- CLI tests for exit codes 0, 1 and 3 using `responses`, running with `--disable-socket`.
- Branch coverage of `stuck.py` of at least 90 percent, and the `Missing` column explained in two sentences in a `TESTING.md`.
- The suite finishes in under 5 seconds.

Hints (open only after a real attempt): [`../exercises/L16_hints.md`](../exercises/L16_hints.md) · Reference solution (open last): [`../exercises/L16_solution.md`](../exercises/L16_solution.md)

## 13. Lesson summary

- Automation code **acts on production**, and its important paths (errors, boundaries, empty input) are the rare ones: test them.
- **pytest** discovers `test_*` functions, rewrites plain `assert`s to show values, and supports `-x`, `-k`, `--lf` and node IDs.
- **Fixtures** provide resources by parameter name, with `yield` for teardown and `conftest.py` for sharing; `tmp_path`, `monkeypatch` and `capsys` are built in.
- **Parametrize** threshold tables with below, at and above each boundary.
- **Isolate** everything external: `monkeypatch`/`MagicMock` for functions and env vars, `responses`/`respx` for HTTP, a fake `subprocess.run` for commands, an explicit `now` for time, and `--disable-socket` as a guard rail.
- Test CLIs through **`main(argv)`** or **`CliRunner`**, checking exit codes.
- **Branch coverage** with `pytest-cov` shows what never ran; prioritise destructive actions, error handling, decisions and exit codes.

## 14. Further learning

Optional. This lesson is complete without these.

- [The Python Tutorial (official)](https://docs.python.org/3/tutorial/) (Python Software Foundation): the "Errors and Exceptions" and "Modules" chapters underpin how tests import code and check exceptions.
- [Exercism (Python track)](https://exercism.org/) (Exercism, non-profit): every exercise ships with a pytest suite; reading those tests is a good way to see parametrisation and edge cases in practice.
- [The Missing Semester of Your CS Education](https://missing.csail.mit.edu/) (MIT CSAIL): the "Debugging and Profiling" lecture complements the debugging techniques in section 9.
