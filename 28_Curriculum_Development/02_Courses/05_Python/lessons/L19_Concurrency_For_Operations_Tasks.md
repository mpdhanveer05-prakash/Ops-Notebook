---
id: C05-L19
course: C05
module: C05-M6
title: Concurrency for operations tasks
level: intermediate
type: hands-on
estimated_minutes: 150
prerequisites: [C05-L16]
environment: local
cost: "Free"
tools: ["Python 3.12 or newer (examples recorded with CPython 3.13.17, GIL enabled)", "concurrent.futures and asyncio (standard library)", "httpx 0.28.1", "Bash and curl for the lab check"]
diagrams: []
labs: [C05-LAB19]
browser: {runtime: python, mode: practice}
deprecations: []
status: draft
last_reviewed: 2026-11-13
validated_on: null
---

# Concurrency for operations tasks

## 1. Lesson introduction

Your health-check script loops over the hosts and calls each `/healthz` endpoint, one after another. With 5 hosts it finishes before you can blink. With 200 it takes minutes: a few hosts are slow, a few never answer and you wait for the timeout on each of them, and by the time the report appears it describes a fleet that no longer exists. In the lab for this lesson the sequential version needs about 19 seconds for 200 endpoints, and almost all of that time is spent **waiting**: the program sends a request and then sits idle until the answer comes back.

**Concurrency** means making progress on several tasks during the same period instead of strictly one after another. For operations work (checking hosts, calling cloud APIs, fetching many log files) it is the cheapest large speed-up available, often 10x or more, with no new hardware. It is also one of the easiest ways to cause an outage: a script that fires 200 requests at once can overload the very service it is checking, exhaust file descriptors or trip API rate limits. This lesson teaches the three tools Python offers (threads, `asyncio` and processes), how to choose between them, how to collect results and errors per task, and how to be a good neighbour with caps, jitter and back-pressure.

**The problem this lesson solves:** sequential checks of many hosts are too slow, and naive parallelism is unsafe, loses errors and hammers the target; bounded concurrency with per-task results is fast and safe.

## 2. Prerequisites

- Functions, exceptions and `with` statements (C05-L05, C05-L08); the HTTP client and timeouts (C05-L12, C05-L13); `brewctl` and exit codes (C05-L15); tests with pytest (C05-L16).
- Python 3.12 or newer. `asyncio.TaskGroup` and `except*` need 3.11+.

**Self-check:**
1. What happens to a `requests.get(url)` call that has no `timeout=` when the server never answers?
2. What does a `with` block guarantee when the body raises an exception?
3. If one request takes 1 second and you need 10, how long do they take one after another, and what is the best case if you could run all 10 at the same time?

## 3. Learning objectives

After this lesson you will be able to:

1. **Explain** I/O-bound versus CPU-bound work and choose threads, `asyncio` or processes accordingly.
2. **Run** bounded parallel checks with `concurrent.futures`, collecting results and errors per task.
3. **Write** an `asyncio` and `httpx` client with a concurrency limit and per-request timeouts.
4. **Protect** downstream systems with concurrency caps and rate limits.

## 4. Conceptual explanation

### 4.1 Why sequential checks of 200 hosts are too slow

A health check spends almost no time computing. The timeline of one check looks like this:

```text
send request ----- wait for the network and the server ----- read answer
 (microseconds)           (20 ms ... 1000+ ms)                (microseconds)
```

Work whose duration is dominated by waiting for something outside the program (network, disk, a subprocess) is **I/O-bound**. Work dominated by the processor, such as parsing a 2 GB log or computing checksums, is **CPU-bound**. The distinction decides everything that follows.

The arithmetic of the sequential version is plain addition. In the lab's mock fleet: 164 healthy hosts at 20 ms, 12 hosts answering HTTP 503 at 20 ms, 18 loaded hosts at 220 ms and 6 hung hosts that make you wait for the whole 1 s timeout:

```text
164 x 0.02 + 12 x 0.02 + 18 x 0.22 + 6 x 1.0  =  3.28 + 0.24 + 3.96 + 6.0  =  13.5 s   (plus connection overhead)
```

If *N* tasks can wait at the same time, the wall time approaches the total divided by *N*, but never goes below the longest single task. With 20 at a time, the total work of about 13.5 s becomes roughly 0.7 s, and the six 1 s timeouts, which cannot be shortened, dominate the result: the measured time is near 2 s. Remember the rule: **speed-up is limited by the slowest unavoidable wait, and by the cap you choose**.

### 4.2 Three tools, and the GIL in one paragraph

| Tool | What runs concurrently | Best for | Main cost |
|---|---|---|---|
| **Threads** (`ThreadPoolExecutor`) | Several threads in one process; the OS switches between them | Blocking I/O with ordinary libraries (`requests`, `subprocess`, boto3); tens to a few hundred waits | Shared state needs care; threads cannot be killed from outside |
| **`asyncio`** | One thread, many *coroutines* that hand control back at every `await` | Thousands of simultaneous waits; code that already uses `async` libraries (`httpx.AsyncClient`) | Everything on the path must be async; one blocking call freezes all tasks |
| **Processes** (`ProcessPoolExecutor`) | Separate Python interpreters, each with its own memory | CPU-bound work on several cores (parsing big logs, hashing, compressing) | Startup cost; arguments and results are copied (pickled) between processes |

The **GIL** (global interpreter lock) is a lock inside the standard CPython interpreter that lets only one thread execute Python bytecode at a time. It is why two threads running a Python loop do not use two cores. But a thread that is *waiting* for the network releases the lock, so other threads run: threads therefore speed up I/O-bound work and do nothing (or slightly harm) CPU-bound work, as section 7.1 measures. Processes avoid the GIL because each has its own. **Free-threaded builds** of CPython (PEP 703, installed as a separate "t" build) can run Python threads on several cores. They were experimental in Python 3.13 and remain an optional build in later releases; check yours with `python -VV` and `sys._is_gil_enabled()`. For operations scripts, which are almost always I/O-bound, you do not need them.

### 4.3 Threads with `concurrent.futures`

`ThreadPoolExecutor` hides thread management behind a pool of workers. The pool size is your **concurrency cap**: at most that many tasks run at once.

```python
from concurrent.futures import ThreadPoolExecutor, as_completed

with ThreadPoolExecutor(max_workers=20) as pool:
    futures = {pool.submit(check_one, client, base, n): n for n in range(200)}
    for fut in as_completed(futures):          # yields each future as soon as it finishes
        n = futures[fut]
        try:
            results.append(fut.result())       # returns the value, or re-raises the task's exception
        except Exception as exc:
            results.append({"n": n, "ok": False, "reason": repr(exc)})
```

- **`submit(fn, *args)`** schedules a call and returns a **future**: a placeholder for the result. **`pool.map(fn, items)`** is shorter but raises the first exception when you iterate, which stops you from seeing the other results; prefer `submit` plus `as_completed` for health checks.
- **`as_completed(futures)`** yields futures in completion order, which suits progress reporting. **Exceptions are stored in the future** and re-raised by `.result()`: one failing task never kills the others, but you must call `.result()` to find out.
- **Timeouts.** `fut.result(timeout=5)` and `as_completed(futures, timeout=30)` raise `TimeoutError` if you wait too long, but **they do not stop the task**: a running thread cannot be cancelled. Put the real timeout inside the task (`httpx` timeout, `subprocess.run(timeout=...)`), and treat the executor-level timeout as a safety net.
- **The `with` block** waits for all submitted tasks before leaving, so a stuck task blocks the exit of the program.
- **Shared state.** Threads share memory. Appending to a list from several threads is safe in CPython, but `counter += 1` is not atomic: use a `threading.Lock`, or better, have tasks *return* values and combine them in one place, as above. A library client shared by threads must be documented as thread-safe; the lab shares one `httpx.Client` between threads, which the httpx documentation presents as supported (check the documentation of the version you use), while the `requests` documentation does not promise that a `Session` is thread-safe, so give each thread its own session there.

### 4.4 asyncio basics

`asyncio` runs many **coroutines** on one thread. A coroutine is a function defined with `async def`; `await` marks a point where it waits and the **event loop** can run another coroutine meanwhile. Nothing is parallel in the CPU sense: it is cooperative multitasking, with the switch points written by you.

```python
import asyncio

async def check(n: int) -> str:
    await asyncio.sleep(0.5)          # stands in for "await client.get(url)"
    return f"host {n} ok"

async def main():
    sem = asyncio.Semaphore(20)       # at most 20 inside the block at once

    async def limited(n):
        async with sem:
            return await check(n)

    async with asyncio.TaskGroup() as tg:                       # waits for every task
        tasks = [tg.create_task(limited(n)) for n in range(200)]
    return [t.result() for t in tasks]

results = asyncio.run(main())
```

- **`asyncio.run(main())`** starts the loop, runs the coroutine and closes the loop. Call it once, at the top.
- **`create_task`** schedules a coroutine to run concurrently; **`gather(*coros, return_exceptions=True)`** waits for several and, with that flag, returns exceptions as values instead of raising.
- **`asyncio.TaskGroup`** (3.11+) is the structured alternative: if one task raises, the group cancels the others and raises an `ExceptionGroup` (catch it with `except*`). That is right for "all or nothing" work and wrong for a health check where one dead host must not cancel 199 checks, so catch exceptions *inside* the task and return them as results.
- **`asyncio.Semaphore(n)`** is the concurrency cap, and **`asyncio.timeout(seconds)`** (3.11+) bounds a block of awaits.
- **A blocking call inside a coroutine** (`requests.get`, `time.sleep`, `subprocess.run`) freezes the whole loop, so every other task waits. Use async libraries, or push the blocking call to a thread with `await asyncio.to_thread(func, args)`.

### 4.5 `httpx.AsyncClient` with limits and timeouts

`httpx` is a modern HTTP client with a synchronous `Client` and an asynchronous `AsyncClient` that share the same API. Two settings matter for bulk checks:

```python
limits = httpx.Limits(max_connections=20, max_keepalive_connections=20)
timeout = httpx.Timeout(1.0)            # 1 second for each phase: connect, read, write and waiting for a pooled connection

async with httpx.AsyncClient(limits=limits, timeout=timeout) as client:
    r = await client.get("http://127.0.0.1:3190/svc/7/healthz")
```

- **Always set a timeout.** `httpx` has a default of 5 seconds per phase; the `requests` library has **no** default and waits forever. A float sets all four phases (connect, read, write, pool) to that value; `httpx.Timeout(connect=1, read=2, write=2, pool=5)` sets them separately. A timeout raises `httpx.TimeoutException` (subclasses `ConnectTimeout`, `ReadTimeout`, `WriteTimeout`, `PoolTimeout`); other network failures raise `httpx.TransportError` subclasses such as `ConnectError`.
- **`Limits(max_connections=...)`** caps the connections the client opens. The default is 100, which is already a lot to aim at one server. A `Semaphore` in your code and `max_connections` in the client are two layers of the same cap: the semaphore limits *tasks* (and includes work you do besides the request), the client limit protects the connection pool. Set both to the value you chose deliberately.
- **Use one client for the whole run** (`async with` once), not one per request: it reuses connections and applies the limits globally.

**Which phase timed out matters.** A `ConnectTimeout` means nothing accepted the connection (host down, firewall dropping packets); a `ReadTimeout` means the host accepted and then did not answer (hung application). Your report should keep them apart, since the fixes differ.

### 4.6 `ProcessPoolExecutor` for CPU-heavy work

When the cost is computation (summarising a 5 GB access log, hashing many files, parsing large JSON), threads cannot help because of the GIL, and `asyncio` cannot either. Use processes:

```python
from concurrent.futures import ProcessPoolExecutor

def summarise_file(path: str) -> dict: ...      # a plain top-level function: it must be picklable

if __name__ == "__main__":                       # mandatory: see below
    with ProcessPoolExecutor() as pool:           # default: one worker per CPU
        results = list(pool.map(summarise_file, paths))
```

Rules: the function and its arguments and results must be **picklable** (plain data: strings, numbers, lists, dicts, paths; no open files or lambdas); split work into **coarse chunks** (one file, or 100,000 lines), because each task has a fixed cost to send and receive; and guard the entry point with `if __name__ == "__main__":`. On Windows and macOS, and in newer Python versions on Linux, workers are started by importing your module afresh ("spawn" or "forkserver"), so unguarded top-level code would run again in every worker. Where there are fewer CPU-bound tasks than cores, or each task takes milliseconds, a pool loses to a plain loop.

### 4.7 Being a good neighbour: caps, jitter and back-pressure

A health checker is a client of the services it checks, and the checked hosts may be small, shared or already struggling. Four habits protect them:

1. **A cap on simultaneous requests,** chosen deliberately (10 to 50 is typical for an internal fleet) and exposed as `--concurrency`. In the lab, a cap of 200 let the mock fleet see 198 simultaneous requests: a stampede. A cap of 20 kept it at 20.
2. **A rate limit,** when the target counts requests per second or per minute (cloud APIs do, C05-L20): the number of request *starts* per second, enforced by a small shared limiter. A cap on concurrency does not limit the rate; fast responses with 20 workers can still mean hundreds of requests per second.
3. **Jitter:** a small random delay (here up to 20 ms) at the start of each task so that many workers started together do not hit the server in perfect lockstep. It matters even more for retries: if 200 clients all retry after exactly 2 seconds, they collide again. Add randomness to backoff delays (C05-L13).
4. **Back-pressure:** when the target says "slow down" (HTTP 429 or 503 with a `Retry-After` header, rising latency), reduce the load instead of retrying harder. A `Semaphore` provides back-pressure inside your program: when all slots are busy, new tasks wait; they do not pile onto the server.

Also decide the **timeout budget**: the per-request timeout times the number of attempts must fit in the time the whole run is allowed to take, or the run will overrun its slot.

### 4.8 Progress and partial-failure summaries

A long run needs two outputs: **progress for the human** (to stderr, so stdout stays machine-readable, as in C05-L15) and a **summary for the pipeline**. Rules:

- **Every task produces a result,** success or failure, with a stable reason (`http 503`, `timeout`, `error: ConnectError`). Never drop failures silently and never let the first failure end the run.
- **Count them:** total, ok, failed, and list the failed IDs with reasons. "182 of 200 healthy; 18 failed" is a report; "done" is not.
- **Exit codes:** 0 if all succeeded, 1 if some failed (partial failure), a different code for "could not run" (C05-L15). A partial failure is the normal, interesting outcome of a fleet check.
- **Sort the output** (by host or ID) so two runs can be compared; completion order is random.

## 5. Architecture and working principles

How the lab's `healthcheck.py` works, whichever mode you pick:

1. **Parse** the mode (`sequential`, `threads`, `async`) and the options (`--concurrency`, `--timeout`, `--jitter`).
2. **Create one client** with the timeout and the connection limit.
3. **Dispatch** the 200 tasks: a plain loop (sequential), a `ThreadPoolExecutor(max_workers=concurrency)` or a `Semaphore(concurrency)` plus a `TaskGroup` (async).
4. **Run `check_one` per endpoint.** It never raises: a timeout, a connection error or a non-200 status becomes `{"n": 29, "ok": false, "reason": "timeout"}`.
5. **Collect** the results as they finish, printing progress to stderr every 50 completions.
6. **Summarise** (counts, failure list sorted by `n`, wall time) and print JSON to stdout.
7. **Exit** 0 if all healthy, 1 otherwise.

The **mock fleet** is the other half of the experiment. It counts the requests it is serving at any moment (`in_flight`) and remembers the maximum (`max_in_flight`). That counter is independent evidence that your cap really worked: your own code can claim 20 workers, but only the server knows how many requests arrived together.

Choosing the tool:

| Situation | Choose | Why |
|---|---|---|
| A few dozen hosts, existing `requests`/`boto3`/`subprocess` code | Threads | Smallest change, blocking libraries just work |
| Thousands of simultaneous waits, an async library is available | `asyncio` | Cheap tasks; one thread; easy global cap |
| Parsing or compressing large files on a multi-core machine | Processes | The only option that uses several cores (with the standard build) |
| Mixed: download in parallel, then parse | Async or threads for download, processes for parse | Match the tool to each stage |
| Must stay simple and the list is small | A plain loop | Concurrency adds failure modes; do not add it without a measured need |

## 6. Real-world engineering examples

- **The nightly fleet audit that overran.** An audit script checked 400 hosts sequentially with a 5 s timeout. Twelve hosts being down made it take 11 minutes, overlapping the next run. With 25 threads, a 3 s timeout and a partial-failure report it finishes in under a minute, and the hosts that are down are listed instead of silently stretching the run. (Illustrative figures.)
- **The stampede.** A script with `ThreadPoolExecutor(max_workers=500)` against an internal metadata service caused the service to shed load for every team. A reviewer asked for a cap and a rate limit; the fix was one line and an agreement that the cap is a documented option.
- **Lost errors.** A script used `pool.map` and wrapped the loop in `try/except: pass`. One bad host raised an exception on the first iteration and the remaining results were never read; the report said "OK" with 3 of 40 hosts checked. Collecting each future's result separately fixed it.
- **CPU-bound surprise.** A team "parallelised" a log parser with 8 threads and saw no gain; the load average showed one busy core. Moving to a process pool with one file per task cut the run from 8 minutes to 2 on four cores. (Typical of misapplied threads: the GIL.)

## 7. Technical demonstration

Recorded on Windows 11 with Git Bash, CPython 3.13.17 (`sys._is_gil_enabled()` is `True`), a 12-core machine and httpx 0.28.1. Timings vary from machine to machine and from run to run; the ratios are what matter. On Ubuntu 24.04 the commands are the same.

### 7.1 Threads do not speed up CPU-bound work; processes do

```python
# cpu.py: four identical CPU-bound jobs
def burn(n):
    total = 0
    for i in range(n):
        total += i * i % 7
    return total
# run burn(20_000_000) four times: in a loop, with ThreadPoolExecutor(4), with ProcessPoolExecutor(4)
```

```text
cpus: 12 | GIL enabled: True
sequential x4          4.19 s
4 threads              7.16 s
4 processes            1.88 s
```

Four threads were *slower* than the plain loop (4.19 s against 7.16 s) because they fight over the GIL and pay for switching; four processes finished in 1.88 s, using several cores. A second run gave 4.26 s, 7.17 s and 1.87 s. The process version is not exactly four times faster because starting workers and sending the arguments has a cost.

### 7.2 Waiting work: threads and asyncio

```text
sequential 20 x 0.5 s   10.01 s
20 threads               0.51 s
1000 asyncio tasks       0.51 s
```

Twenty half-second waits one after another take 10 s; in 20 threads they take 0.5 s. A thousand `asyncio.sleep(0.5)` tasks also take 0.5 s in one thread, which is why `asyncio` suits very large numbers of waits. (Sleeping stands in for waiting on the network; with real requests, remember the server's capacity: section 7.5.)

### 7.3 Errors per task, timeouts and TaskGroup behaviour

```python
def probe(n):
    if n == 2: raise ValueError(f"host {n} refused")
    time.sleep(0.1 * n); return f"host {n} ok"

with ThreadPoolExecutor(4) as ex:
    futs = {ex.submit(probe, n): n for n in (1, 2, 3)}
    for f in as_completed(futs):
        try:    print(f.result())
        except Exception as e: print(f"host {futs[f]} failed: {e!r}")
```

```text
host 2 failed: ValueError('host 2 refused')
host 1 ok
host 3 ok
```

Host 2 failed immediately and was reported first; hosts 1 and 3 were not affected. The other behaviours from section 4, checked on the same machine:

```text
as_completed timeout: TimeoutError - 2 still running
TaskGroup raised: ["RuntimeError('boom')"] | sibling cancelled: True
gather(return_exceptions=True): [1, RuntimeError('boom'), 3]
asyncio.timeout fired: TimeoutError
```

`as_completed(..., timeout=0.5)` raised `TimeoutError`, yet both 2-second tasks were still running afterwards, which is why the real timeout must live inside the task. A failing task in a `TaskGroup` cancelled its sibling and raised an exception group; `gather(return_exceptions=True)` returned the exception as a value and let the other tasks finish, which is what a fleet check wants (or catch inside the task, as `healthcheck.py` does).

### 7.4 The lab experiment: sequential, threads and asyncio

The mock fleet is started with `python mock_fleet.py 3190`. Its `/_truth` endpoint lists what the answer must be: hosts 0, 17, 34, 51, 68, 85, 102, 119, 136, 153, 170 and 187 answer HTTP 503, and hosts 29, 58, 87, 116, 145 and 174 hang. Then:

```bash
curl -s -X POST localhost:3190/_reset
python healthcheck.py threads --concurrency 20 > threads.json; echo "exit $?"
curl -s localhost:3190/_stats
```

```text
progress: 50/200
progress: 100/200
progress: 150/200
progress: 200/200
exit 1
{"in_flight": 0, "max_in_flight": 20, "total": 200}
```

(The progress lines are on stderr and the JSON summary on stdout; the exit status is 1 because 18 endpoints are unhealthy, as expected.) The summary starts with:

```json
{
  "mode": "threads",
  "concurrency": 20,
  "total": 200,
  "ok": 182,
  "failed": 18,
  "failures": [
    {"n": 0, "reason": "http 503"},
    {"n": 17, "reason": "http 503"},
    {"n": 29, "reason": "timeout"},
```

(Printed more compactly here; the script writes each failure over several lines.) Results of the three modes, one run each, 200 endpoints, timeout 1 s, cap 20:

| Mode | Wall time | OK / failed | Peak in flight (mock's counter) |
|---|---|---|---|
| sequential | 19.3 s | 182 / 18 | 1 |
| threads | 1.8 s | 182 / 18 | 19 to 20 |
| asyncio | 2.0 s | 182 / 18 | 20 |

All three report exactly the same 18 failures. The concurrent versions are about ten times faster, and the lower bound of about 1 s comes from the hung hosts, as predicted in section 4.1.

### 7.5 The cap is a safety setting

The same asyncio code with different `--concurrency` values, measured by the mock:

| `--concurrency` | Wall time | Peak in flight at the server |
|---|---|---|
| 5 | 4.56 s | 5 |
| 20 | 2.06 s | 20 |
| 200 | 1.65 s | 198 |

Going from 20 to 200 saved 0.4 seconds and put 198 simultaneous requests on the service. The cap of 5 is slower but is what you would pick for a fragile target. The right value is a property of the *target*, not of your laptop.

### 7.6 A rate limit on top of the cap

The lab's stretch adds `--max-rps N` (no more than N request starts per second). With N = 100 and N = 50, 200 requests cannot start faster than 2 s and 4 s respectively:

```text
threads --max-rps 100   182 ok  18 failed  2.88 s
threads --max-rps 50    182 ok  18 failed  4.58 s
async   --max-rps 100   182 ok  18 failed  2.95 s
async   --max-rps 50    182 ok  18 failed  4.65 s
```

The failures are unchanged; only the pace is. The rate limiter reserves the next free start time under a lock, and each worker sleeps until its time slot comes.

## 8. Hands-on lab

The full lab is in [`../labs/LAB19_Parallel_Health_Checker/README.md`](../labs/LAB19_Parallel_Health_Checker/README.md). Summary:

- **Starting state:** `setup.sh` creates `~/c05-lab19` with a virtual environment (httpx 0.28.1), the **mock fleet** `mock_fleet.py` (200 endpoints: some slow, some returning 503, some hanging, with a server-side concurrency counter) and a starter `work/healthcheck.py` whose sequential mode and helpers are done.
- **Your task:** implement `run_threads` (`ThreadPoolExecutor`, `as_completed`, one result per endpoint) and `run_async_main` (`httpx.AsyncClient`, `Semaphore`, `TaskGroup`), then compare wall times.
- **Validation:** `bash check.sh` runs all three modes against the mock and verifies that every failure is reported with the right reason, that the concurrent modes finish under 5 seconds, that the mock's own counter never exceeded the cap (also with a cap of 5) and that concurrent runs are at least 3 times faster than sequential.
- **Cleanup:** `bash cleanup.sh`.

## 9. Common mistakes and troubleshooting

| Symptom | Cause | Fix |
|---|---|---|
| Threads are slower than the loop for parsing | CPU-bound work and the GIL | Use `ProcessPoolExecutor` with coarse chunks |
| Program hangs at the end of a `with ThreadPoolExecutor` block | A task is stuck (no timeout inside it) | Set client or `subprocess` timeouts inside the task |
| Only the first error is ever seen; later results missing | `pool.map` raised on iteration, or `except: pass` around the loop | `submit` plus per-future `try/except` around `.result()` |
| `RuntimeError: This event loop is already running` | `asyncio.run()` called inside a running loop (notebooks, async frameworks) | `await` the coroutine instead of `asyncio.run` |
| `RuntimeWarning: coroutine '...' was never awaited` | Called an `async def` function without `await` or `create_task` | Add `await` |
| Everything in an async program becomes slow in lockstep | A blocking call (`requests.get`, `time.sleep`) inside a coroutine | Use `httpx.AsyncClient` and `asyncio.sleep`, or `asyncio.to_thread` |
| `httpx.PoolTimeout` | More tasks than `max_connections` waiting for a free connection longer than the pool timeout | Match the semaphore to the connection limit; raise the pool timeout only deliberately |
| One failing task cancels the others (TaskGroup) | The exception escaped the task | Catch inside the task and return a result, or use `gather(return_exceptions=True)` |
| `OSError: [Errno 24] Too many open files` | Thousands of simultaneous sockets exceed the file descriptor limit | Lower the cap; check `ulimit -n` |
| ProcessPool code runs the whole script repeatedly or crashes at import | Missing `if __name__ == "__main__":` guard (spawn start method) | Guard the entry point |
| `PicklingError` or `AttributeError: Can't pickle local object` | A lambda or nested function was submitted to a process pool | Use a top-level function and plain-data arguments |
| Target alarms fire during the run | No cap or rate limit | Add `--concurrency` and `--max-rps`; agree values with the service owner |
| Timings differ a lot between runs | Network noise, other load, jitter | Repeat three times and compare medians |

**Debugging concurrency:** reproduce with `--concurrency 1` first (if it still fails, it is not a concurrency bug); print the exception class for each failed task (`reason_for`); use the target's own counters (as the mock does) instead of trusting your code; `asyncio.run(main(), debug=True)` reports slow callbacks and un-awaited coroutines.

**Security notes:** a concurrent client is a load generator. Only point it at systems you are allowed to test, with agreed caps; never run unthrottled checks against third-party or production services. Do not log full URLs with tokens, and keep credentials out of task arguments that appear in tracebacks.

## 10. Best practices

- **Measure before and after;** keep a plain loop if the list is short.
- **Pick the tool by the bottleneck:** waiting, so threads or `asyncio`; computing, so processes.
- **Bound everything:** a cap on simultaneous work, a timeout on every request, a rate limit where the target counts requests.
- **One result per task,** including failures with a stable reason; never let one failure end the run or disappear.
- **Share one client** and make sure it is safe for your concurrency model.
- **Add jitter** to starts and to retries; honour 429 and `Retry-After`.
- **Progress to stderr, summary to stdout,** exit 0 / 1 / other as in C05-L15; sort results.
- **Test the concurrent code:** inject failures with a mock (as the lab does) and assert on the failure list and on the server's concurrency counter.
- **Treat the cap as configuration** with a safe default and document who agreed to it.

## 11. Knowledge check

1. **(Multiple choice)** A script parses 40 large log files with a pure-Python loop. Which change is most likely to make it faster on an 8-core machine? a) `ThreadPoolExecutor(40)` b) `asyncio.gather` over 40 tasks c) `ProcessPoolExecutor` with one file per task d) a bigger timeout
2. **(Conceptual)** Explain in three or four sentences why threads speed up a health checker but not a log parser, using the GIL.
3. **(Calculation)** 120 endpoints each take 0.25 s to answer; 4 of them hang and hit a 2 s timeout instead (the 4 are among the 120). Compute the sequential time and the best possible time with a cap of 30 concurrent requests, stating the assumption you make.
4. **(Output interpretation)** After `as_completed(futs, timeout=5)` raises `TimeoutError`, `htop` still shows the program busy for another minute. Why, and what is the correct place for the real timeout?
5. **(Practical)** Write a `ThreadPoolExecutor` loop that calls `check(host)` for a list of hosts and builds a list of `(host, result_or_error_text)` without losing any failures.
6. **(Scenario)** In an `asyncio` health checker, a colleague adds `requests.get(url)` inside the coroutine "because it is simpler". What happens to the concurrency, and what are two ways to fix it?
7. **(Practical)** Write the `asyncio` code that limits 200 coroutines to 20 at a time using a `Semaphore`, and the `httpx` settings that give each request a 1-second timeout and at most 20 connections.
8. **(Decision)** The service owner asks that your nightly check never exceeds 10 requests per second and 8 in flight. Which two controls do you need, and why is one not enough?
9. **(Scenario)** A `TaskGroup` health check stops with an `ExceptionGroup` after the first dead host and 150 hosts were never checked. Explain and fix.
10. **(Conceptual)** Your report says only "done". List three things a partial-failure summary should contain and the exit code convention for it.

Answers with explanations: [`../exercises/L19_answers.md`](../exercises/L19_answers.md)

## 12. Practical assignment

**Add a global rate limit to the parallel health checker.** Starting from your working `healthcheck.py` (threads and asyncio modes), add `--max-rps N` so that, across all workers, at most N requests *start* per second (0 means unlimited, the default).

**Acceptance criteria:**

- Both `threads` and `async` modes honour `--max-rps`; `sequential` ignores it or honours it (document which).
- With `--max-rps 50` and 200 endpoints, the run takes at least 3.9 seconds; with `--max-rps 100` at least 1.9 seconds.
- The set of failures is identical to a run without the limit (the same 18 endpoints with the same reasons), and the mock's `max_in_flight` is still at most `--concurrency`.
- The limiter is a small class with a unit test that does not use the network: with a fake clock, 5 reservations at `rps=10` are 0.1 s apart.
- The JSON summary contains a `max_rps` field.
- No sleeping while holding the limiter's lock.

Hints (open only after a real attempt): [`../exercises/L19_hints.md`](../exercises/L19_hints.md) · Reference solution (open last): [`../exercises/L19_solution.md`](../exercises/L19_solution.md)

## 13. Lesson summary

- Operations work is mostly **waiting**: **I/O-bound** tasks speed up with concurrency; **CPU-bound** tasks need processes.
- **Threads** (`ThreadPoolExecutor`) suit blocking libraries; **`asyncio`** suits thousands of waits with async libraries; **processes** (`ProcessPoolExecutor`) suit CPU-heavy parsing. The **GIL** lets only one thread run Python bytecode at a time; free-threaded builds are optional and experimental for most tooling.
- With futures, **exceptions are stored per task**: use `submit` and `as_completed` and call `.result()` inside `try/except`; executor timeouts do not stop running work.
- With `asyncio`, use `async`/`await`, `Semaphore` for the cap, `TaskGroup` for structured waiting, `asyncio.timeout`, and never call blocking code inside a coroutine.
- **`httpx.AsyncClient`** with `Limits` and `Timeout` gives a per-request timeout and a connection cap; set a timeout on everything.
- **Be a good neighbour:** cap simultaneous requests, rate-limit request starts, add jitter, honour back-pressure; verify with the server's counter.
- A good run **reports every task**, prints progress to stderr, a sorted summary to stdout, and exits non-zero on partial failure.

## 14. Further learning

Optional. This lesson is complete without these.

- [The Python Tutorial (official)](https://docs.python.org/3/tutorial/) (Python Software Foundation): the standard-library reference linked from it documents `concurrent.futures`, `asyncio` and `multiprocessing` in detail.
- [Automate the Boring Stuff with Python](https://automatetheboringstuff.com/) (Al Sweigart): the chapters on web scraping and on running programs show many sequential tasks that benefit from the techniques here.
- [The Missing Semester of Your CS Education](https://missing.csail.mit.edu/) (MIT CSAIL): the "Debugging and Profiling" lecture helps you measure where time goes before you add concurrency.
