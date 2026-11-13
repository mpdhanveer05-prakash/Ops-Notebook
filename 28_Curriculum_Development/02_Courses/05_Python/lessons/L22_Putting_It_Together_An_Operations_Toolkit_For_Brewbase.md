---
id: C05-L22
course: C05
module: C05-M6
title: Putting it together - an operations toolkit for Brewbase
level: intermediate
type: hands-on
estimated_minutes: 180
prerequisites: [C05-L21, C05-L18, C05-L14]
environment: local-containers
cost: "Free"
tools: ["Python 3.12 or newer (examples recorded with CPython 3.13.17)", "requests 2.34.2, pytest 9.2.0, responses 0.26.3", "ruff 0.17.4, mypy 2.4.1", "hatchling 1.33.0 (wheel build)", "GNU make (optional; the same commands run without it)", "single-file mock Brewbase (Docker Compose Brewbase optional)"]
diagrams: [C05-D08]
labs: [C05-LAB22]
browser: null
deprecations: []
status: draft
last_reviewed: 2026-11-13
validated_on: null
---

# Putting it together - an operations toolkit for Brewbase

## 1. Lesson introduction

Over this course you wrote a log summariser, a health wrapper, an API client with retries, a webhook sender, a command-line tool, a test suite, a packaged wheel and an unattended job. Each one worked. Now the on-call engineer for Brewbase says: "At 02:00, when the orders page is slow, I want one command that tells me whether the services are up, whether the 5xx rate is high and whether orders are stuck, and I want the team told once, not forty times."

That sentence is a **requirement**, and it is where most real automation starts. The skill in this lesson is not a new library. It is the engineering that turns a pile of working scripts into **one tool somebody else can trust**: reading a requirement and deciding what "done" means, drawing module boundaries so the decisions are testable, layering configuration so secrets stay out of files, deduplicating alerts so people keep reading them, running every quality gate with one command, documenting failure for a reader who did not write the code, and releasing a versioned wheel.

You will build `brewops` (the lab's name for the finished toolkit; its ancestor is `brewctl` from C05-L15 to C05-L18), run it against a mock Brewbase whose failure switches you can flip, and prove each alert fires. The toolkit is also the Python half of project P02, the automation toolkit.

**The problem this lesson solves:** a collection of individually correct scripts is not yet a tool; without agreed requirements, clear boundaries, one-command checks, deduplicated alerts and documentation, it fails at the worst moment and nobody else can fix it.

## 2. Prerequisites

This lesson reuses almost everything. The earlier lessons are referenced by their titles:

- **Calling REST APIs from Python** and **Robust API clients: pagination, rate limits and retries** (C05-L12, C05-L13): the stuck-order detector reads a paginated API.
- **Webhooks: sending and receiving events** (C05-L14, required): the notifier posts to a chat-style incoming webhook with retries.
- **Command-line tools with argparse and Typer** (C05-L15) and **Testing automation with pytest** (C05-L16): the CLI shape, exit codes and offline tests.
- **Environments, dependencies and code quality** (C05-L17): `ruff`, `mypy`, pinned dependencies.
- **Packaging and distributing internal tools** (C05-L18, required): `pyproject.toml`, wheels, entry points, versions.
- **Concurrency for operations tasks** (C05-L19): choosing threads for waiting on the network.
- **Running automation unattended and safely** (C05-L21, required): exit codes, secrets, locks, runbooks.

**Self-check:**
1. Which exit code convention did `brewctl` use for "check failed" and for "bad input"?
2. Why does `requests.get(url)` without `timeout=` risk hanging a job forever?
3. What does `os.replace(tmp, target)` guarantee that `target.write_text(...)` does not?

## 3. Learning objectives

After this lesson you will be able to:

1. **Design** a small operations toolkit from a written requirement, choosing modules and interfaces.
2. **Integrate** health checks, log reporting, webhook alerting and API calls into one tested, packaged tool.
3. **Document** installation, configuration, exit codes and failure modes for the on-call reader.
4. **Justify** design choices (libraries, concurrency, error handling) in a short design note.

## 4. Conceptual explanation

### 4.1 From requirement to acceptance criteria

A requirement says what somebody wants; **acceptance criteria** say how you will know you delivered it. Writing them first is the cheapest quality tool there is, because it exposes gaps before you have written code. Start with the on-call engineer's sentence and ask, for each noun and verb, "what exactly, and how would I test it?":

| Requirement words | Question | Acceptance criterion (testable) |
|---|---|---|
| "whether the services are up" | which services, what is "up"? | `health` probes each configured URL; up means HTTP 2xx within 2 s; exits 1 and names the failing service otherwise |
| "whether the 5xx rate is high" | high is how high; what about junk lines? | `logs` computes 5xx / requests as a percent; exactly 1.0 percent is acceptable, above fails; malformed lines are counted, never fatal |
| "whether orders are stuck" | stuck is what? across pages? | `stuck` finds orders with status `PENDING` at least 30 minutes old, across all pages of the API; exits 1 listing their IDs |
| "told once, not forty times" | once per what? after recovery? | `run` sends one webhook per failing check; no repeat while it keeps failing (until `repeat_minutes`); it alerts again after recovery and recurrence |
| "one command" | what does it return? | `brewops run` exits 0 if everything passes, 1 if any check failed, 2 for configuration errors |
| (unstated) | what if the webhook is down? | a failed webhook never crashes the run and never marks the alert as sent |

The last row is the important habit: **ask about the failures the requirement did not mention.** A requirement describes the happy path; the acceptance criteria must cover the unhappy ones, because those are what the tool is for. Write the criteria as a list in the README or design note; the lab's acceptance suite is exactly this list turned into code.

Also write down **what is out of scope**: no auto-remediation (brewops reports, it does not cancel orders), no dashboards, no authentication beyond a bearer token. A short non-goals list stops the tool growing a second job.

### 4.2 Module boundaries: decisions apart from effects

Look at the table above: some rows are **decisions** (is 1.0 percent acceptable? is this order stuck at exactly 30:00?) and some are **effects** (call an API, read a file, post a webhook). The most useful design rule in operations code is to keep them apart:

- **Pure functions decide.** `find_stuck(orders, now, max_age_minutes)` takes data and a clock value and returns IDs. No HTTP, no `datetime.now()`. You test it with a table of ages, in microseconds, with no mocks.
- **Thin edges do I/O.** `fetch_pending(api_url, token)` talks HTTP and returns plain dictionaries. You test it with `responses`.
- **The CLI wires them together** and turns outcomes into exit codes. It contains almost no logic.

The brewops modules follow from that:

| Module | Responsibility | Touches the outside world? |
|---|---|---|
| `checks.py` | HTTP health probes, run concurrently, return `Result`s | HTTP |
| `logs.py` | parse an access log, summarise, apply the threshold | reads a file object it is given |
| `stuck.py` | orders API client (paginated) and the pure `find_stuck` decision | HTTP |
| `notifier.py` | webhook sender with retries; deduplication state | HTTP and one state file |
| `config.py` | defaults, TOML file, environment overrides | one file, the environment |
| `cli.py` | argument parsing, wiring, exit codes | stdout, stderr |

All checks return the same small value, a **`Result(name, ok, detail)`** (a frozen dataclass). That single shared shape is the interface between modules: the notifier does not know whether a failure came from a health probe or a log; the CLI prints and counts every result the same way; a new check (disk space, certificate expiry) is one function that returns a `Result`, with no change to the notifier. Choosing the shared interface is the real design act in this lesson; the rest follows.

### 4.3 Configuration: a file, then the environment

A tool deployed to a laptop, a VM and a timer needs settings that differ per place. Use **layers**, lowest priority first:

1. **Defaults in code** (so the tool works with an empty config).
2. **A config file** (`brewops.toml`) for non-secret settings you want in version control: service URLs, thresholds.
3. **Environment variables** (`BREWOPS_API_URL`, `BREWOPS_STATE`) that override the file for one deployment.
4. **Command-line options** for one-off changes (not needed here, but the next layer up in `brewctl`).

**Secrets never appear in the file.** The token and the webhook URL (a webhook URL is itself a credential, because anyone who has it can post to your channel) come only from `BREWOPS_TOKEN` and `BREWOPS_WEBHOOK_URL`, supplied by the deployment (C05-L21: an `EnvironmentFile=` with mode 0600). The config loader enforces this by simply not reading those keys from the file:

```python
return Config(
    api_url=env.get("BREWOPS_API_URL", cfg.api_url),          # env beats file beats default
    token=env.get("BREWOPS_TOKEN", ""),                        # secret: environment only
    webhook_url=env.get("BREWOPS_WEBHOOK_URL", ""),            # secret: environment only
    state_file=Path(env["BREWOPS_STATE"]) if "BREWOPS_STATE" in env else cfg.state_file,
    ...
)
```

TOML is the right file format: it is in the standard library since Python 3.11 (`tomllib`, read-only), it has real types (numbers, lists of tables) and it is what `pyproject.toml` already uses. A bad file is a **configuration error**: raise one specific exception (`ConfigError`), catch it once in `main()`, print a one-line message and exit `2`. Passing `env` as a parameter (`load_config(path, env)`) makes the precedence rules testable without touching `os.environ`:

```python
def test_config_precedence(tmp_path):
    f = tmp_path / "c.toml"; f.write_text('api_url = "http://file.test"\n')
    assert load_config(f, {}).api_url == "http://file.test"
    assert load_config(f, {"BREWOPS_API_URL": "http://env.test"}).api_url == "http://env.test"
```

### 4.4 Alerting through the webhook sender, with deduplication

If the orders API is down for an hour and brewops runs every minute, a naive tool sends sixty identical messages. People learn to mute the channel, and then the one alert that matters is missed. **Alert fatigue** is a design problem, and **deduplication** is its basic fix: tell people about a *problem*, not about every *observation* of it.

Think of each check as being in one of two states, and alert on the **transitions**, not on the states:

| Previous run | This run | What brewops does |
|---|---|---|
| passing (or never seen) | failing | send one alert, remember "announced at time T" |
| failing, announced | failing | stay quiet until `repeat_minutes` have passed, then send a reminder |
| failing, announced | passing | forget the announcement (so a recurrence alerts again) |
| passing | passing | nothing |

The memory lives in a small JSON state file mapping a check's name to the time it was announced. Four design decisions make it robust, and each one is visible in the lab's `notifier.py`:

1. **Key by check name**, because the check name is stable ("orders-api-ready"); the detail text changes from run to run and must not be part of the key.
2. **Mark an alert as sent only if the delivery worked.** If the webhook is down, the next run tries again; otherwise a network blip would silence a real outage.
3. **A corrupt or missing state file means "nothing announced yet"**, never a crash. The worst case is one repeated alert, which is far better than a monitoring tool that dies.
4. **Write the state file atomically** (temporary file, then `os.replace`), as in C05-L21, because a job killed mid-write must not corrupt the memory.

The sender itself applies C05-L14: post `{"text": ...}` JSON to the incoming-webhook URL, retry connection errors and HTTP 5xx with a growing pause (`pause * attempt`), do **not** retry a 4xx (the request is wrong and will stay wrong), and return `False` instead of raising when it gives up. Sending alerts is the *last* step of a run and its failure is a logged fact, not a reason to change the exit code: the exit code reports what Brewbase looks like, not whether the chat service is reachable.

### 4.5 Error handling: failures are data, misconfiguration is an exception

The toolkit exists to find problems, so most "errors" are results. The policy that keeps the code simple:

- **A check that cannot reach its target returns a failed `Result`.** `check_http` catches `requests.RequestException` and returns `Result(name, False, "unreachable: ConnectionError")`. The caller never needs a `try`. "The orders API is down" is exactly what `health` is supposed to say, so it must not crash.
- **Misconfiguration raises** one exception type (`ConfigError`), caught once in `main()`: no token, unreadable log file, invalid TOML. Exit code `2`.
- **Programming errors are allowed to crash** with a traceback. Catching `Exception` broadly and printing "something went wrong" is the silent-failure bug of C05-LAB08.
- **Two exit codes mean two different things:** `1` = "Brewbase has a problem" (what the alert is about), `2` = "brewops is broken" (what the maintainer must fix). An on-call engineer who sees `2` knows not to wake the orders team.

### 4.6 Concurrency: use it where waiting dominates, nowhere else

C05-L19 gave you threads, processes and `asyncio`. The design question is not "can I use them" but "where does waiting dominate?". In `brewops run`:

- The **health probes** are four independent HTTP requests, each waiting up to the 2-second timeout. Done one after another a bad night costs eight seconds; in a `ThreadPoolExecutor` it costs two. Threads are right here: the work is waiting on I/O (the interpreter releases the global lock while it waits on a socket), and `pool.map` preserves the configured order, so output is deterministic.
- The **stuck-order check** is one paginated sequence where each page depends on the previous answer (`next_page`), so it cannot be parallelised. The **log report** is one pass over a file. Both stay sequential, because there is nothing to overlap and sequential code is easiest to debug at 02:00.
- `asyncio` would be justified for hundreds of endpoints; for four it adds a second programming model (and an async HTTP client) for no gain. A good design note says that in one sentence.

Cap the pool (`max_workers=min(8, len(services))`) so a long service list cannot open a thousand connections at once, and keep a timeout on every call so one hung service cannot hold the whole run.

### 4.7 One command for every quality gate

A tool changes: someone will edit a threshold on a Friday. The protection is a single command that runs every gate and fails if any fails. In Python projects that is a `Makefile` target, a `tox` or `nox` session, or `uv run` tasks. The lab uses `make`:

```makefile
PY ?= python

.PHONY: check lint types test wheel
check: lint types test

lint:
	$(PY) -m ruff check src tests

types:
	$(PY) -m mypy

test:
	$(PY) -m pytest -q

wheel:
	$(PY) -m pip wheel --no-deps --no-build-isolation -w dist .
```

Three habits make this valuable. **The same command runs locally and in CI**, so "it passes on my machine" and "it passes in the pipeline" mean the same thing (C09 and C10 build that pipeline). **Order the gates from fastest to slowest**: lint, then types, then tests, so a typo fails in a second. **Pin the tool versions** (`requirements.txt` or the lock file) so a new ruff release does not turn a green build red overnight.

`ruff` in this project selects `E, F, I, B, UP` (style, pyflakes errors, import order, bugbear, modern syntax). `mypy --strict` demands full annotations: the cost is a morning of annotating, and the benefit is that a whole class of `None`-handling and wrong-type bugs cannot reach production. A `Makefile` needs tab characters before recipe lines and a `make` program (on Windows use the equivalent three `python -m` commands). Nothing in `make` is essential: the point is that **one documented command exists**.

### 4.8 README and runbook: the part read at 02:00

The on-call engineer will not read your code; they will read the README, quickly, with an incident open. Put these sections in it, in this order, and write each for that reader:

- **Install**: the exact commands, from a wheel or `pipx`, with the Python version needed.
- **Configuration**: a table of every setting, its file key, its environment variable and its default; which ones are secrets.
- **Usage**: each command in one line.
- **Exit codes**: a table (0, 1, 2) with "first thing to do" for each.
- **Failure modes**: the messages the tool prints, their likely cause and the action ("`FAIL orders-api-ready: HTTP 503`: the API is up but cannot serve; check its database pool").
- **Runbook**: how to see the last scheduled run (`journalctl -u ...`), how to run it exactly as the scheduler does (`systemd-run`, from C05-L21), and what is safe to try first.

Write it from the tool's real output: run each command and paste what it printed, so the README and the code cannot drift apart. A separate short **design note** (`DESIGN.md`) records *why*: the module boundaries, and the choices the next maintainer would otherwise re-argue (requests vs urllib, threads vs async, where state lives). It is for the engineer who wants to change the tool, as the README is for the one who wants to use it.

### 4.9 Release: version, wheel, changelog

A tool is released when a colleague can install a specific, named version without your source tree. The steps (C05-L18 covers the mechanics):

1. **Version** in one place, `pyproject.toml` (`version = "0.1.0"`), exposed at runtime with `importlib.metadata.version("brewops")` so `brewops --version` cannot disagree with the package. Use semantic versioning: new check = minor, a changed exit code or removed option = major.
2. **Changelog**: a `CHANGELOG.md` with a heading per version and bullets for added, changed and fixed items. Write for the user ("`brewops run` now alerts again after a recovery") not for yourself ("refactored notifier").
3. **Tag**: `git tag -a v0.1.0 -m "brewops 0.1.0"` after the gates pass, so the version names an exact commit.
4. **Build the wheel**: `python -m pip wheel --no-deps --no-build-isolation -w dist .` (or `python -m build` / `uv build`) produces `dist/brewops-0.1.0-py3-none-any.whl`. A **pure-Python wheel** (`none-any`) installs on any platform with a suitable Python.
5. **Prove it installs on a clean machine**: create a brand-new virtual environment, install *only the wheel* (plus its dependencies), and run `brewops --version` from a different directory. This catches the classic "it only worked because the source tree was on the path" mistake. The lab's `check.sh` does exactly this.

### 4.10 How this feeds project P02

Project P02 (the automation toolkit, owned by the Bash course C06) combines shell automation with a Python command-line tool, tests and alerting. `brewops` is that Python half: P02's acceptance criteria can call `brewops run` from a Bash script or a systemd timer, read its exit code, and ship its `.prom` or JSON output to whatever monitoring exists. Building it as a packaged, tested, documented tool with stable exit codes and a configuration contract is what lets the Bash half treat it as a black box.

## 5. Architecture and working principles

```mermaid
%% C05-D08 brewops toolkit architecture
%% Used in: C05-L22. Alt text: The brewops command line reads configuration from a TOML file and environment variables, then calls four modules: health checks that probe Brewbase services, a log report that reads an access log, a stuck-order detector that calls the orders API, and a notifier that deduplicates failures through a state file and posts to a chat webhook; every check returns the same Result, and the exit code is 0, 1 or 2.
flowchart TD
    OPS["On-call engineer or systemd timer<br/>brewops run"] --> CLI["cli.py<br/>arguments, wiring, exit codes 0 / 1 / 2"]
    CFG["brewops.toml<br/>services, thresholds"] --> CONF["config.py<br/>file, then BREWOPS_* environment"]
    ENV["Environment<br/>BREWOPS_TOKEN, BREWOPS_WEBHOOK_URL"] --> CONF
    CONF --> CLI
    CLI --> CHK["checks.py<br/>parallel HTTP probes"]
    CLI --> LOGS["logs.py<br/>5xx rate, malformed lines"]
    CLI --> STUCK["stuck.py<br/>PENDING orders older than N minutes"]
    CHK -->|"GET /healthz, /readyz"| SVC["Brewbase services<br/>orders-api, worker, storefront"]
    STUCK -->|"GET /orders?status=PENDING&page=N"| SVC
    LOGS -->|"reads"| LOGFILE["NGINX access log"]
    CHK --> RES["Result(name, ok, detail)"]
    LOGS --> RES
    STUCK --> RES
    RES --> NOTE["notifier.py<br/>deduplicate, retry, send"]
    NOTE <-->|"alerts already sent"| STATE["state file<br/>JSON"]
    NOTE -->|"POST text"| HOOK["Chat webhook"]
    RES --> CLI
```

*Figure C05-D08: brewops, from the command a human or a timer runs to the services and the chat channel it talks to.*

1. **A trigger runs `brewops run`:** an engineer at a terminal, or a systemd timer (C05-L21). `cli.py` parses the arguments and owns the exit code.
2. **Configuration is loaded once:** defaults, then `brewops.toml`, then `BREWOPS_*` environment variables. The token and webhook URL come only from the environment.
3. **The CLI calls the checks it needs.** `checks.py` probes each service URL in parallel; `stuck.py` pages through the orders API; `logs.py` reads an access log if one was given.
4. **Every check returns the same `Result(name, ok, detail)`.** That shared shape is the only thing the rest of the program needs to know about a check.
5. **The CLI prints the results,** then hands the list to `notifier.py`. The notifier consults the state file, sends one webhook message per newly failing check (with retries), forgets checks that recovered, and saves the state.
6. **The exit code is computed from the results:** 0 if all passed, 1 if any failed. A configuration problem found in step 2 exits 2 before any check runs.

**Alt text:** The brewops command line reads configuration from a TOML file and environment variables, then calls four modules: health checks that probe Brewbase services, a log report that reads an access log, a stuck-order detector that calls the orders API, and a notifier that deduplicates failures through a state file and posts to a chat webhook; every check returns the same Result, and the exit code is 0, 1 or 2.

The wiring in `cli.py` is short enough to read in full, which is the sign that the boundaries are right:

```python
def main(argv: list[str] | None = None, now: datetime | None = None) -> int:
    args = build_parser().parse_args(argv)
    now = now or datetime.now(UTC)                    # the one place the clock is read
    try:
        cfg = load_config(cfg_path)
        results: list[Result] = []
        if args.command in ("health", "run"):
            results += check_services(cfg.services, cfg.timeout_seconds)
        if args.command in ("stuck", "run"):
            results.append(stuck_check(cfg, now))
        ...
    except ConfigError as exc:
        print(f"brewops: {exc}", file=sys.stderr)
        return 2
    emit(results, args.output)
    if args.command == "run":
        for message in notify(results, cfg.webhook_url, Deduper(cfg.state_file, cfg.repeat_minutes), now):
            print(f"alert sent: {message}", file=sys.stderr)
    return 0 if all(r.ok for r in results) else 1
```

Notice that `now` is a parameter of `main`, and `find_stuck` receives it: tests can say "it is 02:00" and boundary cases are exact. Notice also that configuration errors are caught in one place, around the code that can raise them.

## 6. Real-world engineering examples

These are illustrative scenarios, not reports about any named organisation.

**The channel that went silent.** A team's health script posted to chat on every failed probe, every minute. During a two-hour database incident it posted 120 identical messages; the channel was muted by lunchtime, and a second, unrelated failure that afternoon went unseen. The fix was not "post less" but the transition rule in section 4.4: one alert at the start, a reminder every hour, one note at recovery.

**The tool only its author could run.** An SRE wrote a clever 400-line script. Her colleague could not install it (an undeclared dependency), could not configure it (settings in the source), and did not know what exit 3 meant. She spent her holiday on the phone. The remedy was the unglamorous list in this lesson: a wheel with declared dependencies, a config table, an exit-code table and a failure-modes table.

**The false green.** A checker that returned exit 0 when the orders API was unreachable ("no orders found, so nothing stuck") reported all clear during an outage. The rule "unreachable is a failed check, never an empty result" was added to the acceptance criteria, and `stuck` now has a test that proves it: an unreachable API gives exit 1.

**The Friday threshold.** A developer changed the error limit from `>` to `>=` to "tidy up" and a boundary test failed in the one-command gate before the change was merged. The cost of the test was three lines; the cost of the alert storm it prevented would have been a weekend.

## 7. Technical demonstration

Everything below was run on the authoring machine (CPython 3.13.17, requests 2.34.2) against the lab's mock Brewbase, using the reference solution in `labs/LAB22_brewops_Toolkit_Against_A_Running_Brewbase/files/solution`. The mock listens on ports 18080 to 18083: orders-api, kitchen worker, storefront and a webhook sink.

**A healthy Brewbase, and the stuck-order check:**

```bash
export BREWOPS_TOKEN=lab-token-123
brewops health; echo "exit $?"
brewops stuck;  echo "exit $?"
```

```text
OK   orders-api: HTTP 200
OK   orders-api-ready: HTTP 200
OK   kitchen-worker: HTTP 200
OK   storefront: HTTP 200
exit 0
FAIL stuck-orders: 2 PENDING over 30 min: [2003, 2005]
exit 1
```

The mock always has two orders older than 30 minutes (2003 at 45 minutes, 2005 at 180), and the paginated API returns them on different pages: the check found both, so pagination works. Order 2002 is only 5 minutes old and is not reported.

**Flip the failure switches and run the full job with alerting:**

```bash
export BREWOPS_WEBHOOK_URL=http://127.0.0.1:18083/hook
curl -s -X POST -d '{"DROP_READINESS": true, "WORKER_CRASH_RATE": 1.0}' http://127.0.0.1:18083/admin/switches
brewops run; echo "exit $?"
```

```text
OK   orders-api: HTTP 200
FAIL orders-api-ready: HTTP 503
FAIL kitchen-worker: HTTP 500
OK   storefront: HTTP 200
FAIL stuck-orders: 2 PENDING over 30 min: [2003, 2005]
alert sent: [brewops] orders-api-ready is failing: HTTP 503
alert sent: [brewops] kitchen-worker is failing: HTTP 500
alert sent: [brewops] stuck-orders is failing: 2 PENDING over 30 min: [2003, 2005]
exit 1
```

(When captured to a pipe, the `alert sent` lines on stderr can appear before the stdout lines because stdout is block-buffered; in a terminal they appear in this order.) Run it again and check the webhook sink:

```bash
brewops run >/dev/null 2>&1
curl -s http://127.0.0.1:18083/messages | python3 -c 'import json,sys; print(len(json.load(sys.stdin)), "messages")'
cat brewops-state.json
```

```text
3 messages
{
  "orders-api-ready": "2026-11-13T05:05:08.122363+00:00",
  "kitchen-worker": "2026-11-13T05:05:08.122363+00:00",
  "stuck-orders": "2026-11-13T05:05:08.122363+00:00"
}
```

Still three messages after the second run: deduplication held. (The timestamps are the run's clock; yours differ.)

**A configuration error is a different exit code:**

```bash
unset BREWOPS_TOKEN; brewops stuck; echo "exit $?"
```

```text
brewops: BREWOPS_TOKEN is not set
exit 2
```

**The deduplication logic is a pure, testable class.** The lab's test, run with the rest of the suite:

```python
def test_dedup_and_resolution(tmp_path):
    d = Deduper(tmp_path / "s.json", repeat_minutes=60)
    assert d.should_send("a", NOW)
    d.mark_sent("a", NOW)
    assert not d.should_send("a", NOW + timedelta(minutes=59))   # still quiet
    assert d.should_send("a", NOW + timedelta(minutes=60))       # reminder due
    assert d.resolve_except(set()) == ["a"]                      # the problem went away
    assert d.should_send("a", NOW)                               # a recurrence alerts again
```

**The gates and the wheel.** With the reference solution installed in a virtual environment:

```bash
python -m ruff check src tests
python -m mypy
python -m pytest -q
python -m pip wheel --no-deps --no-build-isolation -w dist .
```

```text
All checks passed!
Success: no issues found in 7 source files
.............                                                            [100%]
13 passed in 1.10s
Successfully built brewops
```

and `dist/brewops-0.1.0-py3-none-any.whl` exists. A fresh environment created with `python -m venv`, with only that wheel (and requests from a local wheelhouse) installed, printed `brewops 0.1.0` from the root directory. The acceptance suite (`files/acceptance.py`) passed all 15 criteria. **Not run on the authoring machine:** `make check` itself (no `make` was installed; the three commands above are exactly its recipe) and the optional Docker Compose Brewbase.

## 8. Hands-on lab

The full lab is in [`../labs/LAB22_brewops_Toolkit_Against_A_Running_Brewbase/README.md`](../labs/LAB22_brewops_Toolkit_Against_A_Running_Brewbase/README.md). Summary:

- **Starting state:** `setup.sh` copies the starter project to `~/c05-lab22/brewops`: `config.py` and `cli.py` are provided, and `checks.py`, `logs.py`, `stuck.py` and `notifier.py` contain docstring specifications and `NotImplementedError`. A single-file mock Brewbase (`files/mock_brewbase.py`, no Docker) provides four services, a paginated orders API with known stuck orders, a webhook sink and the `DROP_READINESS` and `WORKER_CRASH_RATE` switches.
- **Your task:** implement the four modules with tests (at least eight test functions), prove the alerts fire by flipping the switches, pass `ruff` and `mypy --strict`, write `README.md` (Install, Configuration, Exit codes, Failure modes, runbook) and `DESIGN.md`, and build the wheel.
- **Validation:** `check.sh` runs your tests, ruff and mypy, starts its own mock and runs the 15-criterion acceptance suite, builds the wheel, installs it into a clean environment and checks the documents.
- **Cleanup:** `bash cleanup.sh`.

## 9. Common mistakes and troubleshooting

| Symptom | Cause | Fix |
|---|---|---|
| One alert per minute during an outage | alerts keyed on the message text, or no state kept | key on the check name; deduplicate on transitions |
| No alert after the webhook was briefly down | marked as sent before delivery succeeded | mark only after a 2xx answer |
| The tool crashes when a service is down | the check raised instead of returning a failed `Result` | catch `requests.RequestException` at the edge |
| `stuck` reports nothing during an API outage | unreachable treated as "empty" | return a failed `Result("stuck-orders", False, ...)` |
| Only page 1 of orders is examined | pagination ignored | loop until `next_page` is null; test with two pages |
| Boundary bug: 30:00 exactly not reported | `>` instead of `>=` | parametrise below, at and above the limit |
| Token appears in a log or the config file | secret handled like a setting | environment only; never log it |
| Tests pass, wheel fails on a clean machine | something was importable only from the source tree | install the wheel into a fresh venv and run from another directory |
| `mypy`: `Returning Any from function` | `requests` JSON is untyped | annotate the return type or validate the shape |
| `make: *** missing separator` | spaces instead of a tab before a recipe line | use a real tab character |
| `Address already in use` in the lab | an old mock is still running | stop it, or set `BREWOPS_LAB_PORT` |
| README commands do not work | written from memory | paste real output from a real run |

**Debugging approach:** run a single check on its own (`brewops health`, `brewops stuck`) before `run`; use `--output json` to see exactly what each `Result` contains; add the state file to your inspection (`cat brewops-state.json`); and test the pure decision function in a Python shell with literal data before blaming the network. **Security notes:** the webhook URL is a credential; do not print it, commit it or send it in an issue. Use obvious fake tokens in tests (`lab-token-123`). Mocks bind to `127.0.0.1` only.

## 10. Best practices

- **Write acceptance criteria before code,** including the failures the requirement did not mention (unreachable, empty, malformed, boundary, duplicate).
- **Separate decisions from effects:** pure functions for thresholds, ages and deduplication; thin edges for HTTP and files; a CLI that only wires.
- **One shared result type** between modules, so new checks need no new plumbing.
- **Layer configuration** (defaults, file, environment), keep secrets in the environment only, and pass `env` as a parameter so precedence is testable.
- **Alert on transitions,** key alerts on stable names, mark sent only after delivery, and treat a corrupt state file as empty.
- **Failures are data, misconfiguration is an exception,** and two exit codes keep "Brewbase is broken" apart from "brewops is broken".
- **Use concurrency only where waiting dominates,** cap the workers, and put a timeout on every call.
- **One command runs every gate,** fastest first, with pinned tool versions, locally and in CI.
- **Document from real output:** install, configuration table, exit codes, failure modes, runbook; keep a short design note for the maintainer.
- **Release deliberately:** version in one place, changelog for users, a tag, a wheel proved on a clean environment.

## 11. Knowledge check

1. **(Multiple choice)** In `brewops`, a health probe cannot connect to the worker. Which is the correct behaviour? a) raise `ConnectionError` out of `check_http` b) return `Result("kitchen-worker", False, "unreachable: ConnectionError")` c) return `Result("kitchen-worker", True, "no data")` d) exit with code 2 immediately
2. **(Conceptual)** Explain why `find_stuck(orders, now, max_age_minutes)` takes `now` as a parameter, and what would be harder to test if it called `datetime.now()` itself.
3. **(Scenario)** The orders API has been down for three hours and brewops runs every five minutes with `repeat_minutes = 60`. How many messages does the channel get for the `stuck-orders` check, assuming each delivery succeeds, and when exactly does each one go out? What changes if the webhook was unreachable for the first two hours?
4. **(Output interpretation)** `brewops run` exits 2 and prints `brewops: no such log file: /var/log/nginx/access.log`. Is this a Brewbase problem? Who should look at it, and why is exit 2 more useful here than exit 1?
5. **(Decision)** A colleague proposes rewriting the four health probes with `asyncio` and `aiohttp`. Give a design-note answer in three sentences: when would you agree, and why not now?
6. **(Practical)** Write the precedence test for `BREWOPS_STATE`: the file says `state_file = "a.json"`, the environment says `/tmp/b.json`. Which value wins, and what does `load_config` return when neither is set?
7. **(Scenario)** `check.sh` passes the unit tests but fails at "wheel installs into a clean environment" with `ModuleNotFoundError: No module named 'brewops.stuck'`. Give two likely causes in `pyproject.toml` and the quick command that shows what is inside the wheel.
8. **(Decision)** Which of these belongs in `brewops.toml`, and which only in the environment: the stuck threshold (30 minutes), the orders API base URL for staging, the API token, the chat webhook URL, the list of services? Explain the rule you used.

Answers with explanations: [`../exercises/L22_answers.md`](../exercises/L22_answers.md)

## 12. Practical assignment

**Add Prometheus textfile metrics to brewops** (one of the optional capstone capabilities). Prometheus's node exporter can read metrics from `*.prom` files in a directory (the "textfile collector"); a timer-driven `brewops run` can therefore feed dashboards and alerts without running a server.

Add a `--metrics-file PATH` option to `brewops run` that, after the checks, writes the file in the Prometheus text exposition format:

```text
# HELP brewops_check_ok 1 when the check passed on the last run, 0 when it failed.
# TYPE brewops_check_ok gauge
brewops_check_ok{check="orders-api"} 1
brewops_check_ok{check="kitchen-worker"} 0
# HELP brewops_last_run_timestamp_seconds Unix time of the last brewops run.
# TYPE brewops_last_run_timestamp_seconds gauge
brewops_last_run_timestamp_seconds 1763000000
```

**Acceptance criteria:**

- A new module `metrics.py` with a pure `render(results, now)` that returns the text, and `write_textfile(path, results, now)` that writes it **atomically** (a temporary file in the same directory, then `os.replace`); no temporary file remains.
- One `brewops_check_ok` sample per check, `1` for passing and `0` for failing, with the check name as a label; label values escape `\`, `"` and newlines.
- `brewops run --metrics-file PATH` writes the file **even when checks fail**, and the exit code is unchanged (0 or 1).
- An unwritable path is reported as a configuration error (exit 2) before any check is run, not as a traceback.
- At least three new tests (render, atomic write, CLI wiring), all offline; `ruff`, `mypy --strict` and the existing acceptance suite still pass.
- `README.md` documents the option and the Prometheus names; `CHANGELOG.md` has a `0.2.0` entry; the package version is `0.2.0`.

Hints (open only after a real attempt): [`../exercises/L22_hints.md`](../exercises/L22_hints.md) · Reference solution (open last): [`../exercises/L22_solution.md`](../exercises/L22_solution.md)

## 13. Lesson summary

- A tool starts from a **requirement**; turn it into testable **acceptance criteria**, including failure cases it did not mention, and a short **non-goals** list.
- Keep **decisions pure and effects at thin edges;** share one **`Result`** type between modules; keep the CLI as wiring that maps results to **exit codes** (0 pass, 1 findings, 2 configuration).
- **Configuration** is layered (defaults, file, environment); **secrets live only in the environment** (the webhook URL is a secret too).
- **Alert on transitions** with deduplication keyed on the check name, mark sent only after delivery, and survive a corrupt state file.
- **Failures are data:** an unreachable service is a failed check; misconfiguration is an exception handled once.
- Use **threads** for independent network waits and keep sequential work sequential; cap workers and use timeouts.
- **One command** (`make check`) runs lint, types and tests; pin tool versions.
- Ship a **README with a runbook** and a **design note**, and release with a **version, changelog, tag and a wheel proved on a clean environment.**
- `brewops` is the Python half of project **P02**.

## 14. Further learning

Optional. This lesson is complete without these.

- [Microsoft REST API Guidelines](https://github.com/microsoft/api-guidelines) (Microsoft): status codes, pagination and error shapes that the stuck-order client has to cope with.
- [GitHub Docs: Webhooks](https://docs.github.com/en/webhooks) (GitHub): delivery, retries and signatures from the sender's and receiver's side, to compare with the chat-style webhook used here.
- [The Missing Semester of Your CS Education](https://missing.csail.mit.edu/) (MIT CSAIL): the "Version Control (Git)" and "Debugging and Profiling" lectures support the tag, changelog and debugging practice in this lesson.
