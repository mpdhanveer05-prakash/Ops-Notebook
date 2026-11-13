# C05-LAB19 Parallel health checker

> Lesson: [C05-L19 Concurrency for operations tasks](../../lessons/L19_Concurrency_For_Operations_Tasks.md) · Tier: `local` · Cost: free · About 150 minutes · Status: draft

## Objective

Check 200 endpoints on a provided mock fleet (some slow, some failing, some hanging) sequentially, with threads and with asyncio, and record the wall time of each. Success: both concurrent versions finish under the stated target (5 seconds), never exceed the concurrency cap (verified by the mock's own counter) and report every failure with the right reason.

## Environment and cost

Any machine with Python 3.12 or newer, Bash and `curl`: Ubuntu 24.04 (native, VM or WSL2) is the reference; macOS and Windows with Git Bash also work. Free. No accounts, no secrets: the "fleet" is a small standard-library server on 127.0.0.1. Internet access is needed once, for `pip install httpx` in `setup.sh`. The full check takes about 40 seconds (the sequential run alone is 15 to 20 seconds).

## Prerequisites

C05-L19 read; C05-L12 and C05-L13 (HTTP clients, timeouts); `python3 -m venv` available (`sudo apt install python3-venv` on Ubuntu if `ensurepip` is missing).

## Tools and versions

| Tool | Version | Notes |
|---|---|---|
| Python | 3.12+ | `asyncio.TaskGroup` needs 3.11+; recorded with 3.13.17 |
| httpx | 0.28.1 | sync `Client` and `AsyncClient` |
| curl | any | used by `check.sh` to read the mock's counters |

## What you will build (sketch)

```text
~/c05-lab19/
  mock_fleet.py        200 endpoints /svc/<n>/healthz, plus /_stats /_truth /_reset
  work/healthcheck.py  YOU: run_threads and run_async_main (sequential mode and helpers are given)
  .venv/               httpx
```

The mock behaves as follows (the rules are in its docstring and `/_truth` tells you the answer):

| Endpoints | Behaviour | Count |
|---|---|---|
| multiples of 29 (except 0): 29, 58, 87, 116, 145, 174 | hang for 3 s (clients with a 1 s timeout give up) | 6 |
| multiples of 17: 0, 17, ..., 187 | HTTP 503 after 20 ms | 12 |
| multiples of 10 (not 0 or 170) | HTTP 200 after 220 ms (slow) | 18 |
| all others | HTTP 200 after 20 ms | 164 |

So the correct report is 182 ok and 18 failed. The mock also counts how many requests it is serving at the same moment (`max_in_flight`): that number, not your code, proves that the cap held.

## Steps

### Step 1: set up and run the sequential baseline

```bash
cd ~/c05-labs/LAB19_Parallel_Health_Checker     # wherever you keep the lab folder
bash setup.sh
python3 ~/c05-lab19/mock_fleet.py 3190 &       # Git Bash on Windows: use ~/c05-lab19/.venv/Scripts/python.exe
echo $! > ~/c05-lab19/mock.pid
cd ~/c05-lab19/work
source ../.venv/bin/activate                    # Git Bash on Windows: ../.venv/Scripts/activate
python healthcheck.py sequential --out sequential.json >/dev/null 2>&1; echo "exit $?"
head -8 sequential.json
```

```text
exit 1
{
  "mode": "sequential",
  "concurrency": 1,
  "total": 200,
  "ok": 182,
  "failed": 18,
  "failures": [
    {
```

Look at the `seconds` field at the end of `sequential.json` (about 15 to 20 s). Open `~/c05-lab19/mock_fleet.py` and `curl -s localhost:3190/_truth`: do the 18 failures match? Reset the mock's counters and read them after a run: `curl -s -X POST localhost:3190/_reset`, `curl -s localhost:3190/_stats`.

### Step 2: understand the given code

Read `check_one` (never raises: every outcome is a result), `reason_for` (stable reasons: `timeout`, `http 503`, `error: <ClassName>`), `progress` (stderr) and `summarise`. These are the building blocks you reuse.

### Step 3: threads

Implement `run_threads(base, count, concurrency, timeout, jitter)`: one shared `httpx.Client` with `httpx.Limits(max_connections=concurrency)`, a `ThreadPoolExecutor(max_workers=concurrency)`, `submit` for every `n`, `as_completed` with a `try/except` around `fut.result()`, progress after each completion, results sorted by `n`.

```bash
curl -s -X POST localhost:3190/_reset
python healthcheck.py threads --out threads.json >/dev/null 2>&1; echo "exit $?"
curl -s localhost:3190/_stats
```

```text
exit 1
{"in_flight": 0, "max_in_flight": 20, "total": 200}
```

(`max_in_flight` is 19 or 20.) `seconds` in `threads.json` should be about 2.

### Step 4: asyncio

Implement `run_async_main`: an `asyncio.Semaphore(concurrency)`, an `httpx.AsyncClient` with `Limits` and `Timeout`, one task per endpoint through `acheck_one`, an `asyncio.TaskGroup` (or `gather`) to wait. Compare:

```bash
curl -s -X POST localhost:3190/_reset
python healthcheck.py async --out async.json >/dev/null 2>&1
curl -s localhost:3190/_stats
```

### Step 5: experiments

1. Run `threads` and `async` with `--concurrency 5`, `20` and `200`. Record wall time and the mock's `max_in_flight` for each in a small table in your notes. What does a cap of 200 buy you, and what does it cost the fleet?
2. Run with `--timeout 0.2`. Which endpoints now fail, and why? (Think of the 220 ms slow hosts.)
3. Run with `--jitter 0`. Does anything change in the totals or in the peak?

### Step 6: validate

```bash
bash ~/c05-labs/LAB19_Parallel_Health_Checker/check.sh
```

## Validation

`check.sh` starts its own mock on port 3190 (stop yours first, or set `C05_LAB19_PORT=3195`), then runs your `healthcheck.py` five times and verifies, for each: 200 endpoints in the summary; the set of failed endpoints equals the mock's truth (no missing and no extra); hung hosts have reason `timeout` and 503 hosts have reason `http 503`; the mock's `max_in_flight` is at most the cap you passed (20, and 5 for two further runs) and, for concurrent runs, at least a minimum that proves concurrency really happened; `threads` and `async` finish in under 5 seconds at cap 20 (set `TARGET_SECONDS` to change); finally, the slower of the two concurrent runs must be at least 3 times faster than the sequential run. It prints `PASS` or `FAIL` lines and exits non-zero on any failure.

## Troubleshooting

| Symptom | Cause | Fix |
|---|---|---|
| `NotImplementedError: write run_threads` | Step 3 not done yet | Implement it |
| Threads finish in 2 s but the check says the cap was exceeded | Pool larger than `--concurrency`, or a second client without limits | `max_workers=concurrency` and one client |
| `check.sh` reports missing failures | An exception escaped `check_one` and a future raised, or you dropped results | Catch exceptions per future; return one result per endpoint |
| `RuntimeError: asyncio.run() cannot be called from a running event loop` | `asyncio.run` inside a coroutine | `run_async` calls it once; `run_async_main` must only `await` |
| Async mode is as slow as sequential | A blocking call or a semaphore of 1 | Use `await client.get`; check the semaphore value |
| `httpx.PoolTimeout` appears in failures | More tasks than connections, pool wait longer than the timeout | Make the semaphore no larger than `max_connections` |
| `Address already in use` | An old mock is still running on 3190 | `kill $(cat ~/c05-lab19/mock.pid)` or set `C05_LAB19_PORT` |
| Timings far above 2 s on a slow machine | Machine load or antivirus on localhost | Rerun; raise `TARGET_SECONDS` only if the ratios still hold |

## Cleanup

```bash
bash cleanup.sh        # stops the mock started in step 1 (via mock.pid) and removes ~/c05-lab19
bash check.sh --cleaned
```

## Stretch goals

- Add `--max-rps N` (the lesson's assignment) and verify the minimum durations.
- Add `--retries 2` for timeouts only, with jittered backoff, and show that it changes the 6 timeouts but not the 12 genuine 503 answers.
- Count the reasons in the summary (`{"http 503": 12, "timeout": 6}`) and exit with code 3 if more than half of the fleet failed.
- Parse a 200,000-line synthetic access log with `ProcessPoolExecutor` (`../_shared/gen_brewbase_logs.py access 200000 big.log`) and compare 1, 2 and 4 workers.
