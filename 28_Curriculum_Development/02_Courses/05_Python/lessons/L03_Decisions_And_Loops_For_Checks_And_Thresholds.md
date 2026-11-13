---
id: C05-L03
course: C05
module: C05-M1
title: Decisions and loops for checks and thresholds
level: foundation
type: hands-on
estimated_minutes: 120
prerequisites: [C05-L02]
environment: local
cost: "Free"
tools: ["ubu1: Ubuntu Server 24.04 LTS, or WSL2 Ubuntu 24.04", "CPython 3.12 or newer (examples recorded with 3.13)", "In-browser Python on the course website"]
diagrams: []
labs: [C05-LAB03]
browser: {runtime: python, mode: full}
deprecations: []
status: draft
last_reviewed: 2026-11-12
validated_on: null
---

# Decisions and loops for checks and thresholds

## 1. Lesson introduction

A monitoring check is a tiny program with a big responsibility. At 03:00 nobody is watching; the check reads a number (disk 91 % full, load 7.2), compares it with thresholds, and its **exit code** decides whether someone gets woken up. Get the comparison wrong by one character (`>` instead of `>=`) and the page arrives an hour late. Write a loop without an exit condition and the check hangs until the monitoring system kills it, reporting "UNKNOWN" instead of "CRITICAL" on the night the disk fills.

So far your scripts ran top to bottom, once. Real checks make **decisions** (is this value above warning? above critical?) and **repeat** work (for every mount point; again every five seconds until the service is up or a deadline passes).

**The problem this lesson solves:** you will write `if`/`elif`/`else` logic for warning and critical thresholds, loop over sequences with `for`, `range`, `enumerate` and `zip`, write `while` loops that are guaranteed to stop, understand which values Python treats as true or false, read real disk and load numbers from the standard library, and return the exit codes that monitoring systems understand. The lab is a disk and load checker that a test harness drives through six scenarios.

## 2. Prerequisites

- Values, types and explicit conversion; string methods; f-strings; `os.environ.get` and `sys.argv` (C05-L02).
- Exit codes and how cron and the shell use them (C02-L09; C06-L03 covers the same ideas in Bash).
- Python 3.12+ on ubu1 or WSL2. `os.getloadavg()` exists only on Linux and macOS; the in-browser Python and Windows lack it, and the lab provides fake values for that case.

## 3. Learning objectives

By the end of this lesson you will be able to:

1. Write if, elif and else blocks that implement warning and critical thresholds.
2. Iterate over sequences with for, range and enumerate, and stop or skip with break and continue.
3. Use while loops with a clear exit condition for polling and retries.
4. Explain Python truthiness and avoid common comparison mistakes.

## 4. Conceptual explanation

### 4.1 Comparisons and boolean operators

A **comparison** produces a `bool`. Python's comparison operators are `==` (equal), `!=` (not equal), `<`, `<=`, `>`, `>=`, plus `in` / `not in` (membership) and `is` / `is not` (identity, section 4.3).

Comparisons combine with the **boolean operators** `and`, `or` and `not` (words, not `&&`, `||`, `!` as in Bash). Precedence is `not`, then `and`, then `or`; use parentheses when mixing them, for the reader's sake.

`and` and `or` **short-circuit**: `a and b` does not evaluate `b` if `a` is false, and `a or b` does not evaluate `b` if `a` is true. That makes guards like `if line and line[0] == "#":` safe: when `line` is empty, `line[0]` (which would raise `IndexError`) never runs.

Python allows **chained comparisons**: `200 <= status < 300` means `200 <= status and status < 300`. It reads like mathematics and is the idiomatic way to test ranges.

Three classic mistakes:

- **Comparing text with numbers.** `"10" < "9"` is `True` because text compares character by character (`"1"` comes before `"9"`). `10 < 9` is `False`. Convert first (C05-L02). Comparing `str` with `int` using `<` raises `TypeError`.
- **Exact float equality.** `0.1 + 0.2 == 0.3` is `False`. Compare with a tolerance, `abs(a - b) < 1e-9`, or use `math.isclose(a, b)`.
- **`=` versus `==`.** `=` assigns, `==` compares. `if status = 500:` is a `SyntaxError` in Python, which at least fails loudly.

### 4.2 Truthiness

Every value, not only `True` and `False`, can stand in a condition. Python's rule: these are **falsy** (treated as false):

- `False` and `None`;
- zero of any numeric type: `0`, `0.0`;
- empty containers: `""`, `[]`, `{}`, `()`, `set()`.

Everything else is **truthy**, including `"0"`, `"False"`, `" "` (a space) and `[0]` (a list containing zero). So `if errors:` means "if the list of errors is not empty" and `if not name:` means "if the name is missing or empty". This is concise and idiomatic, with one trap: a legitimate zero is falsy. `if threshold:` is false when the threshold is configured as `0`. When zero is a valid value, test exactly what you mean: `if threshold is not None:`.

### 4.3 `is` versus `==`

`==` asks "equal value?"; `is` asks "the very same object?". Use `is` only with `None` (and `True`/`False` in rare cases): `if result is None:`. For numbers and strings always use `==`; `is` may appear to work for small numbers and short strings because Python reuses those objects, and then fail for others.

### 4.4 if, elif, else

```python
if pct >= crit:
    status = 2
elif pct >= warn:
    status = 1
else:
    status = 0
```

Python tests the conditions **top to bottom** and runs the first block whose condition is true; `else` runs when none was. Only one block runs. Order therefore matters: test the most severe condition first. If you test `pct >= warn` first, a disk at 95 % would be reported as a warning, because 95 is also above 80 and the `elif` for critical would never be reached.

There is no `switch` statement in the Bash sense; `elif` chains do that job (Python 3.10 added `match`, which this course uses only where it clearly helps).

A **conditional expression** chooses between two values on one line: `size = 0 if text == "-" else int(text)`. Use it for simple value choices, not for actions.

### 4.5 Nested conditions versus early exits

Deeply nested `if` blocks are hard to read:

```python
if os.path.exists(path):
    if size > 0:
        if is_recent:
            print("backup OK")
```

The usual alternative in scripts is the **early exit**: handle each failure as soon as you know about it and stop, so the main path stays at the left margin.

```python
if not os.path.exists(path):
    print("CRITICAL - backup missing"); sys.exit(2)
if size == 0:
    print("CRITICAL - backup empty"); sys.exit(2)
print("OK - backup present")
```

Inside loops, `continue` plays the same role (skip this item), and inside functions `return` does (C05-L05).

### 4.6 for loops, range, enumerate, zip

A `for` loop runs its block once for each item of an **iterable** (anything that can produce items one at a time: a list, a string, a file, a range).

```python
for mount in ["/", "/var", "/boot"]:
    print(mount)
```

- `range(stop)`, `range(start, stop)`, `range(start, stop, step)` produce integers up to but not including `stop`: `list(range(1, 10, 3))` is `[1, 4, 7]`. Use it when you need numbers, not to index lists (`for i in range(len(items))` is a Bash habit; loop over the items directly).
- `enumerate(items, start=1)` gives `(number, item)` pairs, for when you also need a position, such as a line number.
- `zip(a, b)` walks two sequences in step and stops at the shorter one: `for host, port in zip(hosts, ports):`.

`for host, port in ...` **unpacks** each pair into two names, as in C05-L02.

### 4.7 break, continue and the loop else

- `continue` skips the rest of the block and goes to the next item.
- `break` leaves the loop entirely.
- A `for` (or `while`) loop may have an `else:` block, which runs only if the loop finished **without** `break`. It answers "I searched everything and did not find it" without a flag variable. It is unusual enough that a comment helps.

### 4.8 while loops and guaranteed termination

A `while condition:` loop repeats as long as the condition is true. Operations scripts use it for **polling** (is the service up yet?) and **retries** (try again until it works or we give up). Every `while` loop needs an answer to "what guarantees this stops?" The usual answers:

- **A counter:** at most N attempts.
- **A deadline:** stop when a time limit passes. Measure elapsed time with `time.monotonic()`, a clock that never jumps backwards when the system time is corrected; `time.time()` can jump with NTP adjustments or daylight-saving mistakes.
- **A condition that must change:** the data being consumed shrinks each round.

`while True:` with a `break` inside is fine when the exit is clear, as in section 7.4. `time.sleep(seconds)` pauses between attempts so you do not hammer the service; C05-L13 adds backoff (waiting longer after each failure).

### 4.9 Real numbers: disk usage and load average

- `shutil.disk_usage(path)` returns `total`, `used` and `free` in bytes for the filesystem containing `path`. Percentage used is `used / total * 100`. (`df` divides by `used + free` instead, because of space reserved for root; both are valid, but be consistent.)
- `os.getloadavg()` returns the 1-, 5- and 15-minute **load averages** as three floats: on Linux, the average number of processes running or waiting for CPU (or in uninterruptible disk wait). Compare load with the number of CPUs (`os.cpu_count()`): 4.0 is busy on 2 CPUs and idle-ish on 32. It raises `AttributeError` on Windows, where it does not exist.

### 4.10 Exit codes as results

Monitoring systems that run **check plugins** (Nagios, Icinga, Sensu and other tools that adopted the Nagios plugin convention) read the exit code:

| Exit code | Meaning |
|---|---|
| 0 | OK |
| 1 | WARNING |
| 2 | CRITICAL |
| 3 | UNKNOWN (the check itself could not decide, e.g. bad arguments) |

The convention also asks for one line of text on standard output, starting with the state: `CRITICAL - disk /var 93% >= 90%`. `sys.exit(n)` ends the script with exit code `n`. If a script ends without calling it, the code is 0; if an exception escapes, it is 1, which a plugin-based monitor reads as WARNING, not as "the check is broken". That is one more reason to handle errors deliberately (C05-L08).

### Key terms

- **Comparison / boolean operator:** `==`, `<`, `in`, ... / `and`, `or`, `not`.
- **Short-circuit:** `and`/`or` stop evaluating once the result is known.
- **Chained comparison:** `a <= x < b`.
- **Truthy / falsy:** values treated as true / false in a condition.
- **Iterable:** something a `for` loop can take items from.
- **`break` / `continue`:** leave the loop / skip to the next item.
- **Polling:** checking repeatedly until a condition holds.
- **Deadline:** the time after which a loop gives up; measure with `time.monotonic()`.
- **Load average:** average number of runnable (or uninterruptibly waiting) processes over 1, 5 and 15 minutes.
- **Plugin exit codes:** 0 OK, 1 WARNING, 2 CRITICAL, 3 UNKNOWN.

## 5. Architecture and working principles

### 5.1 The structure of a check

Every check script in this course follows the same flow:

1. **Configure:** read thresholds and targets (environment, arguments) and convert them. Bad configuration is an UNKNOWN (exit 3), not an OK.
2. **Measure:** collect each value (disk per mount, load). Keep measuring separate from judging, so a test can supply fake values instead (this is how the lab harness works).
3. **Judge:** compare each value with its thresholds, most severe first, and remember the worst state seen: `status = max(status, 1)` raises the state to WARNING without lowering an earlier CRITICAL.
4. **Report:** print one line that starts with the state and names every value that is not OK, then `sys.exit(status)`.

The **worst state wins** rule is what makes a multi-value check honest: one critical mount among five healthy ones makes the whole check CRITICAL.

### 5.2 How a polling loop spends its time

A polling loop alternates "try" and "sleep" until success or the deadline. With a 10-second deadline and a 3-second interval, a service that never comes up is tried at about 0, 3, 6 and 9 seconds; after the fourth try the next one would land after the deadline, so the loop gives up. Two design rules follow:

- **Check the deadline before sleeping**, not only at the top of the loop, so the script never sleeps past it.
- **Bound each attempt too** (here `timeout=1` on the connection): an attempt that can hang forever defeats any deadline.

### 5.3 Working principles

- Most severe condition first in an `if`/`elif` chain.
- `>=` for thresholds: "warn at 80 %" includes 80 %.
- Every `while` has a counter, a deadline or a shrinking input.
- Separate measuring from judging so the logic can be tested with fake values.
- Exit codes are the check's real output; text is for humans.

## 6. Real-world engineering examples

These are illustrative scenarios of the kind operations teams meet regularly.

- **The order of the elifs.** A check tested `if pct > 80: WARNING elif pct > 90: CRITICAL`. For months a full disk produced only warnings, which the team had learned to ignore. Swapping the order (and using `>=`) made it page correctly.
- **The deploy that waited forever.** A deployment script polled a health endpoint with `while not healthy(): time.sleep(5)`. When a release had a bug that stopped the service from starting, the pipeline ran for six hours until the CI runner's global timeout killed it. A 120-second deadline with a clear "gave up" message would have failed the release in two minutes.
- **The zero that switched off alerting.** A team set `ERROR_BUDGET=0` to mean "alert on any error". The check said `if budget:` before comparing, so a budget of `0` was falsy and the comparison was skipped: no alerts at all. `if budget is not None:` fixed it.
- **Load average without context.** A load check alerted at a fixed `load > 4`. After a migration to 32-core machines it never fired; on the remaining 2-core VMs it fired constantly. Dividing by `os.cpu_count()` made one threshold work on both.

## 7. Technical demonstration

Run the examples in the REPL, as files on Ubuntu 24.04, or in the in-browser Python (except `os.getloadavg`). Outputs were recorded with CPython 3.13.

### 7.1 Comparisons and truthiness

```python
status = 503
print(status >= 500, 200 <= status < 300, status == 503 and status != 500, not status)
print(0.1 + 0.2 == 0.3, abs((0.1 + 0.2) - 0.3) < 1e-9)
print("10" < "9", 10 < 9)
for v in ["", "0", 0, 0.0, [], [0], None, "False"]:
    print(repr(v), bool(v))
```

```text
True False True False
False True
True False
'' False
'0' True
0 False
0.0 False
[] False
[0] True
None False
'False' True
```

### 7.2 Thresholds with if, elif, else

```python
def classify(pct, warn=80, crit=90):
    if pct >= crit:
        return "CRITICAL"
    elif pct >= warn:
        return "WARNING"
    else:
        return "OK"

for p in (79.9, 80, 89.99, 90, 100):
    print(p, classify(p))
```

```text
79.9 OK
80 WARNING
89.99 WARNING
90 CRITICAL
100 CRITICAL
```

`def` defines a **function**, a named, reusable block (C05-L05 covers them fully); `return` hands the result back. Testing the boundaries (79.9, 80, 89.99, 90) is how you prove `>=` and the order are right.

### 7.3 Looping: enumerate, zip, range, break, continue, else

```python
mounts = ["/", "/var", "/boot"]
for i, m in enumerate(mounts, start=1):
    print(i, m)
for host, port in zip(["web-prod-01", "db-prod-01"], [443, 5432]):
    print(f"{host}:{port}")
print(list(range(3)), list(range(1, 10, 3)), list(range(5, 0, -2)))

codes = [200, 200, 404, 503, 200]
for code in codes:
    if code == 404:
        continue            # not interesting here
    if code >= 500:
        print("first server error:", code)
        break
else:
    print("no server errors")   # runs only if the loop did not break
```

```text
1 /
2 /var
3 /boot
web-prod-01:443
db-prod-01:5432
[0, 1, 2] [1, 4, 7] [5, 3, 1]
first server error: 503
```

Change `503` to `304` and the last line becomes `no server errors`.

### 7.4 Polling with a deadline

`wait_port.py` waits for a TCP port to accept connections, for example after starting orders-api:

```python
#!/usr/bin/env python3
"""Wait until a TCP port accepts connections, or give up after a deadline."""
import socket
import sys
import time

host = sys.argv[1] if len(sys.argv) > 1 else "127.0.0.1"
port = int(sys.argv[2]) if len(sys.argv) > 2 else 8080
timeout_s = 10
interval_s = 3

deadline = time.monotonic() + timeout_s
attempt = 0
while True:
    attempt += 1
    try:
        with socket.create_connection((host, port), timeout=1):
            print(f"attempt {attempt}: {host}:{port} is up")
            sys.exit(0)
    except OSError as exc:
        print(f"attempt {attempt}: {host}:{port} not ready ({exc.__class__.__name__})")
    if time.monotonic() + interval_s > deadline:
        print(f"gave up after {attempt} attempts and {timeout_s} s")
        sys.exit(2)
    time.sleep(interval_s)
```

`try`/`except OSError` catches the "connection failed" error so the loop can continue (C05-L08 explains exceptions); `attempt += 1` is short for `attempt = attempt + 1`. With nothing listening on port 8089:

```bash
python3 wait_port.py 127.0.0.1 8089; echo "exit $?"
```

```text
attempt 1: 127.0.0.1:8089 not ready (ConnectionRefusedError)
attempt 2: 127.0.0.1:8089 not ready (ConnectionRefusedError)
attempt 3: 127.0.0.1:8089 not ready (ConnectionRefusedError)
attempt 4: 127.0.0.1:8089 not ready (ConnectionRefusedError)
gave up after 4 attempts and 10 s
exit 2
```

On Linux a closed local port refuses immediately, so the attempts are at about 0, 3, 6 and 9 seconds (section 5.2). (Recorded on Windows, each refused attempt instead took about one second and was reported as `TimeoutError`, so the loop gave up after 3 attempts; the deadline logic held either way.) Start a server in another terminal during the wait, `python3 -m http.server 8089 --bind 127.0.0.1`, and the next attempt prints `is up` and the script exits 0.

### 7.5 Real disk and load numbers

```python
import os
import shutil

for mount in ["/", "/boot"]:
    u = shutil.disk_usage(mount)
    print(f"{mount:<6} {u.used / u.total * 100:5.1f}% used of {u.total / 1024**3:.1f} GiB")
load1, load5, load15 = os.getloadavg()
cpus = os.cpu_count()
print(f"load {load1:.2f} {load5:.2f} {load15:.2f} on {cpus} CPUs = {load1 / cpus:.2f} per CPU")
```

On ubu1 this prints lines like `/       34.1% used of 29.4 GiB` and `load 0.08 0.03 0.01 on 2 CPUs = 0.04 per CPU` (your numbers differ). A missing mount raises `FileNotFoundError`, which a robust check turns into UNKNOWN (C05-L08).

### 7.6 A complete check with exit codes

This is the core of the lab's checker for one mount and the load, with the worst-state-wins rule:

```python
import os, shutil, sys

disk_warn, disk_crit = 80, 90
load_warn, load_crit = 4, 8
u = shutil.disk_usage("/")
pct = u.used / u.total * 100
load1 = os.getloadavg()[0]

status = 0
problems = []
if pct >= disk_crit:
    status = 2
    problems.append(f"disk / {pct:.0f}% >= {disk_crit}%")
elif pct >= disk_warn:
    status = max(status, 1)
    problems.append(f"disk / {pct:.0f}% >= {disk_warn}%")
if load1 >= load_crit:
    status = 2
    problems.append(f"load {load1:.2f} >= {load_crit}")
elif load1 >= load_warn:
    status = max(status, 1)
    problems.append(f"load {load1:.2f} >= {load_warn}")

label = ["OK", "WARNING", "CRITICAL"][status]
print(f"{label} - " + ("; ".join(problems) if problems else f"disk / {pct:.0f}%, load {load1:.2f}"))
sys.exit(status)
```

`problems` is a **list** that collects messages (`append` adds one; C05-L04 covers lists), and `"; ".join(problems)` glues them into one line. `["OK", "WARNING", "CRITICAL"][status]` picks the label by index. Run it and check the code with `echo $?`. The lab version reads thresholds from the environment, loops over several mounts and accepts fake values so all six cases can be tested on a healthy machine.

## 8. Hands-on lab

The full lab is in [`../labs/LAB03_Disk_And_Load_Threshold_Checker/README.md`](../labs/LAB03_Disk_And_Load_Threshold_Checker/README.md). Summary:

- **Objective:** write `check_host.py` that reads disk usage for several mount points and the one-minute load average, compares them with warning and critical thresholds and exits 0, 1 or 2 with a one-line message.
- **Environment and cost:** ubu1 or WSL2 (tier `local`); free; about 60 minutes.
- **You will:** start from a starter script that prints the raw numbers, add thresholds from environment variables (`DISK_WARN`, `DISK_CRIT`, `LOAD_WARN`, `LOAD_CRIT`), loop over mounts given as arguments, apply worst-state-wins, and accept fake values (`FAKE_DISK="/=45,/var=93"`, `FAKE_LOAD="0.7"`) so every case can be tested.
- **Validation:** `check.sh` runs six faked cases (all OK, disk warning, disk critical, load warning, load critical, warning plus critical) and checks the exit code, the first word and the named culprit, then runs once with real values.

**Browser practice:** the in-browser Python on this page runs the threshold logic with fake values and checks the six cases automatically; real disk and load values need a terminal.

## 9. Common mistakes and troubleshooting

| Symptom | Cause | Fix |
|---|---|---|
| A 95 % disk reports WARNING | `elif` order: warning tested before critical | Test the most severe condition first |
| Exactly 80 % reports OK | `>` instead of `>=` | Thresholds include the boundary: `>=` |
| `TypeError: '>=' not supported between instances of 'str' and 'int'` | Threshold from `os.environ` not converted | `int(os.environ.get("DISK_WARN", "80"))` |
| A configured threshold of 0 is ignored | `if threshold:` treats 0 as false | `if threshold is not None:` |
| Script hangs; monitoring reports a timeout | `while` loop with no deadline or an attempt with no timeout | Deadline with `time.monotonic()`; timeouts on every network call |
| A later healthy value hides an earlier critical one | `status = 1` overwrote `status = 2` | `status = max(status, 1)` |
| Exit code is always 0 | No `sys.exit(status)` at the end | End with `sys.exit(status)` |
| Monitoring shows WARNING for a crashed check | An uncaught exception exits with 1 | Catch expected errors and exit 3 (UNKNOWN) with a message (C05-L08) |
| `AttributeError: module 'os' has no attribute 'getloadavg'` | Running on Windows or in the browser | Use ubu1/WSL2, or the lab's `FAKE_LOAD` |
| `for i in range(len(hosts)): print(hosts[i])` works but is awkward | Index-based loop habit | `for host in hosts:`; `enumerate` if you need the number |

## 10. Best practices

- Write thresholds as `>=` and test the boundary values explicitly.
- Order `if`/`elif` from most to least severe; combine many checks with worst-state-wins (`max`).
- Prefer early exits and `continue` to deep nesting.
- Loop over items, not indexes; use `enumerate` and `zip` when you need positions or pairs.
- Give every `while` loop a counter, a deadline (`time.monotonic()`) or a shrinking input, and every attempt its own timeout.
- Use truthiness for "empty or missing" checks, and explicit `is not None` when zero or empty is valid.
- Follow the plugin convention: one line, state first, exit 0/1/2/3.
- Keep measurement separate from judgement so tests can inject values.

## 11. Knowledge check

1. What does this print for `pct = 85`? `if pct > 80: print("WARN")` / `elif pct > 90: print("CRIT")` / `else: print("OK")`. What is wrong with it for `pct = 95`?
2. Which of these values are falsy? `"0"`, `0`, `[]`, `" "`, `None`, `0.0`, `"False"`, `{}`
3. Rewrite `if status >= 200 and status < 300:` as a chained comparison.
4. Write a loop that prints each line number (starting at 1) and line of `lines`, but skips lines that start with `#` and stops completely at the first line equal to `END`.
5. A retry loop is written `while not ok: ok = try_connect(); time.sleep(5)`. Explain the two risks and rewrite it with a 60-second deadline.
6. Why should a polling loop use `time.monotonic()` rather than `time.time()` to measure elapsed time?
7. A check reports `load 6.0`. Is that a problem? Explain what more you need to know and how you would compute a threshold that works on any machine.
8. Scenario: your disk check script crashes with `FileNotFoundError` when a mount point is missing. What exit code does Nagios-style monitoring receive, what state does it show, and what should the script do instead?

## 12. Practical assignment

**Task: wait for orders-api after a deploy.** Write `wait_healthy.py TARGETS_FILE` for the Brewbase deployment pipeline. The file contains one `host:port` per line for the orders-api replicas; lines starting with `#` and blank lines are ignored.

1. Poll every replica until all accept TCP connections, or until a deadline from `WAIT_TIMEOUT` seconds (default 60) passes. Poll interval from `WAIT_INTERVAL` (default 5). Each connection attempt has a 2-second timeout.
2. Once a replica is up, do not test it again.
3. Print one line per attempt round: `round N: 2/3 up (waiting for 10.0.0.12:8080)`.
4. Exit 0 when all are up, 2 when the deadline passes (naming the replicas still down), and 3 if the file is empty or a line has no valid port.

**Acceptance criteria:** with three local ports of which one starts listening after 8 seconds (`python3 -m http.server PORT` in another terminal), the script reports progress and exits 0; with one port never opened it exits 2 within `WAIT_TIMEOUT + WAIT_INTERVAL` seconds; an empty file exits 3; no `while` loop can run forever.

Hints: [`../exercises/L03_hints.md`](../exercises/L03_hints.md) · Reference solution: [`../exercises/L03_solution.md`](../exercises/L03_solution.md) · Knowledge-check answers: [`../exercises/L03_answers.md`](../exercises/L03_answers.md)

## 13. Lesson summary

- Comparisons return `bool`; combine them with `and`, `or`, `not` (short-circuiting) and chain ranges as `a <= x < b`.
- Falsy values: `False`, `None`, zero, empty containers. Everything else is truthy; use `is not None` when zero is meaningful. Use `is` only for `None`.
- `if`/`elif`/`else` runs the first matching block: put the most severe threshold first and use `>=`.
- `for` loops over items; `range`, `enumerate` and `zip` provide numbers, positions and pairs; `continue` skips, `break` leaves, loop `else` runs when nothing broke out.
- Every `while` loop needs a counter, a deadline measured with `time.monotonic()`, or a shrinking input; every attempt needs its own timeout.
- `shutil.disk_usage` and `os.getloadavg` provide real numbers; compare load with `os.cpu_count()`.
- Checks report through exit codes: 0 OK, 1 WARNING, 2 CRITICAL, 3 UNKNOWN; worst state wins.

## 14. Further learning

Optional. This lesson is complete without these.

- [The Python Tutorial (official)](https://docs.python.org/3/tutorial/) (Python Software Foundation): section 4, "More Control Flow Tools", covers `if`, `for`, `range`, `break`, `continue` and loop `else` with more examples.
- [Automate the Boring Stuff with Python](https://automatetheboringstuff.com/) (Al Sweigart): the "Flow Control" chapter explains Boolean logic and loops step by step for beginners.
- [Exercism (Python, Go, Bash and 70+ language tracks)](https://exercism.org/) (Exercism): the Python track's conditionals and loops exercises add test-checked practice.
