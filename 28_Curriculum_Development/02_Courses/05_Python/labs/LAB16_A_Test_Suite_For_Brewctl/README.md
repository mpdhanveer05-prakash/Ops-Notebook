# C05-LAB16 A test suite for brewctl

> Lesson: [C05-L16 Testing automation with pytest](../../lessons/L16_Testing_Automation_With_Pytest.md) · Tier: `local` · Cost: free · About 90 minutes · Status: draft

## Objective

Write a pytest suite for `brewctl` 0.4.0 that covers log parsing, threshold logic, API client error handling and CLI exit codes, runs with the network disabled, reaches at least 80 percent branch coverage of the package, and catches a deliberate off-by-one bug in the threshold logic.

## Environment and cost

Any machine with Python 3.12 or newer: Ubuntu 24.04 (native, VM or WSL2) is the reference; macOS and Windows with Git Bash also work. Free. Internet access is needed once, for `pip install` in `setup.sh`; the tests themselves run offline.

## Prerequisites

C05-L16 read; C05-L15 (`brewctl`, `main(argv)`, exit codes); `python3 -m venv` available (`sudo apt install python3-venv` on Ubuntu if `ensurepip` is missing).

## Tools and versions

| Tool | Version | Notes |
|---|---|---|
| Python | 3.12+ | recorded with 3.13.17 |
| pytest | 9.2.0 | |
| pytest-cov / coverage | 7.1.0 / 7.17.x | branch coverage |
| pytest-socket | 0.8.1 | `--disable-socket` |
| responses | 0.26.3 | mocks `requests` 2.34.2 |

## What you will build (sketch)

```text
~/c05-lab16/brewctl/
  pyproject.toml   src/brewctl/{logparse,thresholds,client,cli}.py   data/access.log
  tests/
    conftest.py          shared fixtures (make_log, api_env)
    test_logparse.py     parse_line, summarise, malformed and empty input
    test_thresholds.py   parametrised table with boundaries
    test_client.py       pagination, auth header, 4xx/5xx, connection errors (responses)
    test_cli.py          exit codes 0, 1, 2, 3; --output json
```

## Steps

### Step 1: set up and read the code

```bash
cd ~/c05-labs/LAB16_A_Test_Suite_For_Brewctl    # wherever you keep the lab folder
bash setup.sh
cd ~/c05-lab16/brewctl
source .venv/bin/activate                         # Windows Git Bash: source .venv/Scripts/activate
python -m pytest -q
```

```text
.                                                                        [100%]
1 passed in 0.02s
```

Read the four modules. For each function, write down: its inputs, its outputs, what it does on bad input, and which external thing (file, HTTP, clock) it touches. That list is your test plan. Then try the tool by hand:

```bash
python -m brewctl.cli --output json logs report data/access.log; echo "exit $?"
```

```text
{
  "requests": 200,
  "errors_5xx": 2,
  "error_rate_pct": 1.0,
  "malformed": 1,
  "top_paths": [ ... ],
  "status": "WARN"
}
exit 0
```

The sample log sits **exactly** on the 1 percent warn threshold. Remember that.

### Step 2: pure functions first

Create `tests/test_thresholds.py` with a parametrised table for `classify(value, warn=1.0, crit=5.0)`: values just below, at and above both thresholds, plus a test that `warn > crit` raises `ValueError`. Create `tests/test_logparse.py`: one valid line (check `path`, `status`, and `size` for `-`), a malformed line returning `None`, and `summarise()` on a small list mixing good, 5xx, junk and empty lines.

```bash
python -m pytest -q -x
```

Why: pure functions need no mocks, so these tests are short and give the biggest safety gain per line.

### Step 3: fixtures in conftest.py

Add `tests/conftest.py` with a `make_log(statuses, junk=0)` factory fixture built on `tmp_path`, and an `api_env` fixture that sets `BREWCTL_TOKEN` and `BREWCTL_API` with `monkeypatch.setenv`.

### Step 4: the API client with responses

In `tests/test_client.py`, use `@responses.activate` to test: two pages followed (use `responses.matchers.query_param_matcher({"page": "1"})`), the `Authorization` header sent, the `status` filter in the query string, a 503 becoming `ApiError` with `.status == 503`, `requests.ConnectionError` and `requests.Timeout` becoming `ApiError("cannot reach ...")`, and `cancel()` for 200, 409 and 500.

### Step 5: the CLI

In `tests/test_cli.py`, call `main([...])` directly: `--version` and bad input (`pytest.raises(SystemExit)`, codes 0 and 2); `logs report` on a missing file (2), and on `make_log` logs at 0, exactly 1 and exactly 5 percent errors (codes 0, 0, 1); `orders list` without a token (2), with a mocked 200 (0) and 502 (3); `orders cancel 1 2` with (200, 200), (200, 409), (500, 409) giving 0, 1, 3.

### Step 6: run it like CI

```bash
python -m pytest -q --disable-socket --cov=brewctl --cov-branch --cov-report=term-missing --cov-fail-under=80
```

Read the `Missing` column and decide, for each line, whether it matters (lesson section 4.7).

## Validation

```bash
bash ~/c05-labs/LAB16_A_Test_Suite_For_Brewctl/check.sh
```

```text
PASS tests/test_logparse.py exists
PASS tests/test_thresholds.py exists
PASS tests/test_client.py exists
PASS tests/test_cli.py exists
PASS tests pass offline with branch coverage >= 80% (Total coverage: 96.53%)
PASS the off-by-one mutation in classify() is caught
```

`check.sh` runs your suite with `--disable-socket --cov-branch --cov-fail-under=80` (output in `~/c05-lab16/pytest.out`), then copies `src/` and `tests/` to a temporary directory, changes `if value >= warn:` to `if value > warn:` and requires the suite to **fail** there. Your coverage figure will differ from the reference one.

## Troubleshooting

| Symptom | Cause | Fix |
|---|---|---|
| `No module named brewctl` | venv not active or package not installed | `source .venv/bin/activate`; `python -m pip install -e .` |
| `SocketBlockedError` | a test reaches the real network | mock it with `responses` |
| `Connection refused by Responses` | URL or query string not registered | compare with `responses.calls[0].request.url` |
| Mutation not caught | no test at exactly `warn` | add `(1.0, "WARN")` to the table |
| Coverage below 80 % | error paths untested | look at `Missing` in `client.py` and `cli.py` |

## Cleanup

```bash
bash ~/c05-labs/LAB16_A_Test_Suite_For_Brewctl/cleanup.sh
bash ~/c05-labs/LAB16_A_Test_Suite_For_Brewctl/check.sh --cleaned
```

## Stretch goals

- Install `mutmut` and run it on `thresholds.py` and `logparse.py`; explain each surviving mutant.
- Add a `freeze`-style test for a time-dependent function by passing `now`, as in the assignment.
- Add a `session`-scoped fixture that parses the 200-line `data/access.log` once and several tests that read its summary.
