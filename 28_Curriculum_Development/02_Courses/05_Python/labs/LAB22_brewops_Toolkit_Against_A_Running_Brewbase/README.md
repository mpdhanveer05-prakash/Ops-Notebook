# C05-LAB22 brewops toolkit against a running Brewbase

> Lesson: [C05-L22 Putting it together - an operations toolkit for Brewbase](../../lessons/L22_Putting_It_Together_An_Operations_Toolkit_For_Brewbase.md) · Tier: `local-containers` (default path needs no containers) · Cost: free · About 3 hours · Status: draft

## Objective

Finish `brewops`, a small operations toolkit for Brewbase: health checks of all services, a log-error report, a stuck-order detector that calls the orders API, and webhook alerts with deduplication. Prove the alerts fire by flipping the failure switches `DROP_READINESS` and `WORKER_CRASH_RATE`. Success: the provided acceptance suite passes, `ruff`, `mypy` and your own tests pass, the package installs from its wheel into a clean environment, and you have written a README with a runbook and a short design note.

## Environment and cost

Any machine with Python 3.12 or newer. Ubuntu 24.04 (native, VM or WSL2) is the reference; macOS and Windows with Git Bash also work. Free. Internet access is needed once, for `pip install` in `setup.sh`. The mock Brewbase (`files/mock_brewbase.py`) is a single Python file that needs no Docker. **Optional:** if you run the real Brewbase with Docker Compose from the Brewbase repository, point `brewops.toml` at its ports instead; the acceptance suite always uses the mock because it needs the failure switches and known stuck orders.

## Prerequisites

C05-L22 read; the earlier lessons it builds on: API clients and pagination (C05-L12, C05-L13), webhooks (C05-L14), CLIs (C05-L15), tests (C05-L16), environments and quality tools (C05-L17), packaging (C05-L18), concurrency (C05-L19) and unattended runs (C05-L21).

## Tools and versions

| Tool | Version | Notes |
|---|---|---|
| Python | 3.12+ | recorded with 3.13.17 |
| requests | 2.34.2 | runtime dependency |
| pytest / responses | 9.2.0 / 0.26.3 | your tests, offline |
| ruff / mypy | 0.17.4 / 2.4.1 | lint and strict types |
| hatchling / editables | 1.33.0 / 0.6 | build backend and editable installs |

## What you will build (sketch)

```text
~/c05-lab22/brewops/
  pyproject.toml  Makefile  brewops.toml
  src/brewops/
    config.py      (given)  file + environment settings
    cli.py         (given)  argparse, wiring, exit codes
    checks.py      YOU      HTTP health probes, run concurrently
    logs.py        YOU      access-log summary and threshold
    stuck.py       YOU      orders API client and the stuck decision
    notifier.py    YOU      webhook sender, retries, deduplication
  tests/test_smoke.py   (given) + your tests
  README.md  DESIGN.md  (you write: install, configuration, exit codes, failure modes, runbook; design note)
```

Every check returns `Result(name, ok, detail)`. The docstrings in the four stub modules are the specification.

## Steps

### Step 1: set up and read the requirement

```bash
cd ~/c05-labs/LAB22_brewops_Toolkit_Against_A_Running_Brewbase   # wherever you keep the lab folder
bash setup.sh
cd ~/c05-lab22/brewops && source .venv/bin/activate              # Git Bash on Windows: source .venv/Scripts/activate
python -m pytest -q
```

```text
.                                                                        [100%]
1 passed in 0.05s
```

Write down the acceptance criteria in your own words before coding (lesson section 4.1), from the objective above and from `check.sh`'s list.

### Step 2: start the mock Brewbase and look at it

In a second terminal:

```bash
python3 ~/c05-labs/LAB22_brewops_Toolkit_Against_A_Running_Brewbase/files/mock_brewbase.py
```

```text
mock Brewbase ready: orders-api :18080, worker :18081, storefront :18082, webhook sink :18083
```

```bash
curl -s -i http://127.0.0.1:18080/readyz | head -n 1
curl -s -H 'Authorization: Bearer lab-token-123' 'http://127.0.0.1:18080/orders?status=PENDING&page=1'
curl -s http://127.0.0.1:18083/messages
```

```text
HTTP/1.0 200 OK
{"items": [{"id": 2002, ...}, {"id": 2003, ...}], "next_page": 2}
[]
```

Switches: `curl -s -X POST -d '{"DROP_READINESS": true}' http://127.0.0.1:18083/admin/switches` (and `WORKER_CRASH_RATE` between 0 and 1). Orders 2003 and 2005 are PENDING for more than 30 minutes; 2002 is not.

### Step 3: build the modules, one test at a time

Order that works well: `logs.py` (pure), `stuck.py` (`find_stuck` first, then `fetch_pending`), `checks.py`, `notifier.py`. For each module, write the test file first or alongside (`tests/test_logs.py`, ...), using `responses` for HTTP and `tmp_path` for the state file. At least eight test functions are required, including the boundary at exactly 30 minutes and the second page of orders.

```bash
export BREWOPS_TOKEN=lab-token-123
brewops health
brewops stuck
```

```text
OK   orders-api: HTTP 200
OK   orders-api-ready: HTTP 200
OK   kitchen-worker: HTTP 200
OK   storefront: HTTP 200
FAIL stuck-orders: 2 PENDING over 30 min: [2003, 2005]
```

(`health` prints the first four lines, `stuck` the last; `brewops run` prints all five.)

### Step 4: prove the alerts fire

```bash
export BREWOPS_WEBHOOK_URL=http://127.0.0.1:18083/hook BREWOPS_STATE=/tmp/brewops-state.json
curl -s -X POST -d '{"DROP_READINESS": true, "WORKER_CRASH_RATE": 1.0}' http://127.0.0.1:18083/admin/switches
brewops run; echo "exit $?"
curl -s http://127.0.0.1:18083/messages
brewops run >/dev/null; curl -s http://127.0.0.1:18083/messages | python3 -c 'import json,sys; print(len(json.load(sys.stdin)), "messages")'
```

```text
exit 1
[{"text": "[brewops] orders-api-ready is failing: HTTP 503"}, {"text": "[brewops] kitchen-worker is failing: HTTP 500"}, {"text": "[brewops] stuck-orders is failing: 2 PENDING over 30 min: [2003, 2005]"}]
3 messages
```

The second run sends nothing new: that is deduplication. Turn the switches off, run again, then turn `DROP_READINESS` on once more and watch exactly one new message appear.

### Step 5: quality gates, documents and release

```bash
make check || (python -m ruff check src tests && python -m mypy && python -m pytest -q)
```

Write `README.md` with the sections **Install**, **Configuration**, **Exit codes** and **Failure modes** (include a short runbook) and `DESIGN.md` (at least 120 words: the requirement, the module boundaries and three decisions with reasons, including how you check services concurrently). Then build the wheel: `python -m pip wheel --no-deps --no-build-isolation -w dist .` and install it into a throw-away environment.

## Validation

```bash
bash ~/c05-labs/LAB22_brewops_Toolkit_Against_A_Running_Brewbase/check.sh
```

```text
PASS pytest passes (14 passed in 2.33s)
PASS at least 8 test functions (12)
PASS ruff finds no problems
PASS mypy strict finds no problems
PASS acceptance suite passes (15 criteria)
PASS wheel built: brewops-0.1.0-py3-none-any.whl
PASS installed from the wheel in a clean environment: brewops 0.1.0
PASS README.md exists
PASS DESIGN.md exists
PASS README has a 'Install' section
PASS README has a 'Configuration' section
PASS README has a 'Exit codes' section
PASS README has a 'Failure modes' section
PASS DESIGN.md has 384 words
```

`check.sh` starts its own mock on ports 18080-18083 (stop your manual one first, or set `BREWOPS_LAB_PORT`), runs `files/acceptance.py` against it, builds the wheel and installs it into a fresh virtual environment from a local wheelhouse (no network), then checks the documents. Straight after `setup.sh` it fails, because the stub modules raise `NotImplementedError`.

## Troubleshooting

| Symptom | Cause | Fix |
|---|---|---|
| `NotImplementedError` | the stub is not replaced yet | implement the function named in the traceback |
| `Address already in use` | an old mock still runs | stop it, or `export BREWOPS_LAB_PORT=19080` for check.sh |
| `stuck` exits 2 `BREWOPS_TOKEN is not set` | token not exported | `export BREWOPS_TOKEN=lab-token-123` |
| `run` sends no alert although a check fails | `BREWOPS_WEBHOOK_URL` unset, or the alert was already sent (see the state file) | set the URL; delete the state file to force a resend |
| mypy: `Returning Any from function` | `r.json()` is untyped | annotate or `cast` the result |
| `ModuleNotFoundError: brewops` in `check.sh` | editable install missing | `python -m pip install --no-deps --no-build-isolation -e .` |
| Clean-environment install fails | the wheelhouse was not built | rerun `setup.sh` (needs network once) |

## Cleanup

```bash
bash ~/c05-labs/LAB22_brewops_Toolkit_Against_A_Running_Brewbase/cleanup.sh
bash ~/c05-labs/LAB22_brewops_Toolkit_Against_A_Running_Brewbase/check.sh --cleaned
```

Stop the mock with Ctrl+C in its terminal.

## Stretch goals

- Run the real Brewbase from its Compose file and point `brewops.toml` at its ports; note what differs from the mock.
- Add the optional capstone capability (Prometheus textfile metrics, a Slack-style digest or parallel multi-environment checks) and cover it with tests.
- Add a `brewops run` systemd service and timer using what you built in C05-LAB21.
