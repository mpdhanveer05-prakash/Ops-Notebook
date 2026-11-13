---
id: C05-L08
course: C05
module: C05-M2
title: Exceptions, logging and debugging
level: beginner
type: hands-on
estimated_minutes: 150
prerequisites: [C05-L07]
environment: local
cost: "Free"
tools: ["ubu1: Ubuntu Server 24.04 LTS, or WSL2 Ubuntu 24.04", "CPython 3.12 or newer (examples recorded with 3.13)", "standard library only: logging, json, pdb, contextlib", "optional: VS Code with the Python extension"]
diagrams: []
labs: [C05-LAB08]
browser: {runtime: python, mode: full}
deprecations: []
status: draft
last_reviewed: 2026-11-13
validated_on: null
---

# Exceptions, logging and debugging

## 1. Lesson introduction

At 06:00 every morning a monitoring system runs `verify_backups.py`, looks at its exit code and stays green. Three weeks later the team practises a restore and finds that the `orders` database backup stopped existing eleven days ago. The script had been reporting "OK" the whole time. Reading it, the cause is two lines long: a `try` block that catches **everything** and does `pass`, and a final `sys.exit(0)` that does not look at what happened before it. Nothing was wrong with Python; the script was written so that failure could never be seen.

Scripts that operate real systems fail all the time: files are missing, networks drop, JSON arrives half-written, disks are full. The difference between a script you can trust and one that lies to you is what happens next. This lesson teaches the three tools for that:

- **Exceptions**: how Python signals "this did not work", how to handle the failures you expect and let the unexpected ones stop the script loudly.
- **Logging**: leaving a record that says what happened, when, how serious it was and why, for a human at a terminal or for a machine that collects logs.
- **Debugging**: reading a traceback, adding evidence, and stepping through code with `pdb` when reading is not enough.

**The problem this lesson solves:** you will handle expected failures without hiding unexpected ones, raise your own errors that carry useful context, configure `logging` with levels, formats and handlers (including JSON lines for machines), choose exit codes deliberately, and diagnose a misbehaving script from its traceback, its log and the debugger. The lab hands you the always-OK backup verifier and asks you to find three separate faults.

## 2. Prerequisites

- Functions, modules and files from C05-L04 to C05-L07: you can write a function, import a module and read a text file with `open(..., encoding="utf-8")`.
- Exit codes and what cron, CI and monitoring do with them (C02-L09; C05-L03 section 4.10).
- JSON basics (`json.load`) are used in examples; C05-L10 teaches them in depth.
- Python 3.12+ on ubu1 or WSL2. Everything here uses the standard library.

## 3. Learning objectives

By the end of this lesson you will be able to:

1. Handle expected failures with try, except, else and finally without hiding unexpected ones.
2. Raise and define exceptions that carry useful context.
3. Configure the logging module with levels, formats and handlers, including JSON output.
4. Diagnose a misbehaving script with tracebacks, logging and the pdb debugger.

## 4. Conceptual explanation

### 4.1 What an exception is

When Python cannot continue with an operation (converting `"8o80"` to an integer, opening a file that does not exist, dividing by zero) it does not return a special value. It **raises an exception**: an object describing what went wrong. Raising stops the current line immediately and starts **unwinding**: Python leaves the current function, then the function that called it, and so on up the **call stack**, looking for code that has declared it can handle this kind of exception. If it reaches the top without finding any, the interpreter prints a **traceback** (section 4.8) and the script exits with code 1.

This design matters for automation. A function that returned `None` or `-1` on failure relies on every caller remembering to check; one forgotten check lets the program carry on with garbage. An exception cannot be ignored by accident: either someone handles it or the script stops.

### 4.2 The exception hierarchy

Exceptions are classes arranged in a family tree. The ones you will meet most often:

```text
BaseException
 +-- SystemExit              raised by sys.exit()
 +-- KeyboardInterrupt       Ctrl+C
 +-- Exception               everything an ordinary program should handle
      +-- ValueError         right type, unacceptable value: int("abc")
      |    +-- json.JSONDecodeError
      +-- TypeError          wrong type for the operation: "a" + 1
      +-- LookupError
      |    +-- KeyError      missing dict key
      |    +-- IndexError    list index out of range
      +-- OSError            the operating system said no
      |    +-- FileNotFoundError, PermissionError, TimeoutError,
      |        ConnectionError (ConnectionRefusedError, ...)
      +-- ZeroDivisionError, AttributeError, ImportError, RuntimeError, ...
```

The tree has a practical use: `except OSError` catches `FileNotFoundError`, `PermissionError` and `ConnectionRefusedError` too, because they are children of `OSError`. Catching a **parent** catches all its children; catching a child catches only that. Section 7.1 prints real family lines.

Note the top of the tree. `SystemExit` and `KeyboardInterrupt` are **not** under `Exception`. That is deliberate: `except Exception:` handles program errors but lets `sys.exit()` and Ctrl+C through.

### 4.3 try, except, else, finally

```python
try:
    risky_operation()          # code that may raise
except FileNotFoundError:      # handle ONE specific failure
    handle_it()
else:
    only_if_no_exception()     # runs when the try block raised nothing
finally:
    always_runs()              # runs whatever happened
```

- The **`try`** block contains only the lines that can raise the exception you are handling. Keep it short: every extra line in `try` is a line whose unrelated errors you might catch by mistake.
- Each **`except`** clause names the exception type(s) it handles. Python checks them top to bottom and runs the first that matches. `except (ValueError, KeyError):` handles either. `except OSError as exc:` binds the exception object to `exc` so you can print it or read its attributes (for `OSError`: `exc.errno`, `exc.filename`, `exc.strerror`).
- **`else`** runs only when `try` finished without raising. It is the right place for code that depends on success, because errors raised there are not caught by the `except` clauses above it.
- **`finally`** runs in every case, including when an exception is not handled or when the block returns early. Use it for cleanup (closing, unlocking, removing temporary files).

If no `except` matches, the exception continues up the stack as if the `try` were not there (after `finally` runs).

### 4.4 Never a bare except, and what "specific" means

```python
try:
    entries = load_manifest(path)
except:                  # bare except: catches EVERYTHING
    pass
```

A **bare `except:`** catches every exception, including `SystemExit` and `KeyboardInterrupt`, so Ctrl+C no longer stops the script and a `sys.exit(2)` inside the block is swallowed. Together with `pass` it also hides typos (`NameError`), bugs (`TypeError`) and real problems (`PermissionError`) behind one silent "nothing happened". The backup script from the introduction did exactly this.

The rules:

1. **Catch the narrowest exception you can name and handle.** "The file may be missing, then use the default" is `except FileNotFoundError`. "The JSON may be malformed" is `except json.JSONDecodeError`.
2. **Handle it or let it go.** An `except` block that neither fixes the situation, nor reports it, nor re-raises is a bug.
3. **`except Exception` is allowed in exactly one kind of place**: at the outer edge of the program (or around one iteration of a loop that must continue), where you log the full traceback and then exit non-zero or move to the next item. Never in the middle of logic.
4. **Prefer try over check-then-act** where the check can go stale: `if os.path.exists(p): open(p)` can fail if the file disappears in between; `try: open(p) ... except FileNotFoundError:` cannot.

### 4.5 Cleanup with context managers

A **context manager** is an object that does something on entering a `with` block and guarantees something on leaving it, whether the block ended normally or by exception. You have used one: `with open(path) as f:` closes the file in every case. Other examples in automation: acquiring and releasing a lock file, opening and closing a network connection, changing directory and changing back (`contextlib.chdir`, Python 3.11+), a temporary directory (`tempfile.TemporaryDirectory`), measuring elapsed time.

`with` is `try`/`finally` with the boilerplate removed. Prefer it whenever a resource must be released. You can write your own with `contextlib.contextmanager` (section 7.3): code before `yield` is the setup, code after it (in a `finally`) is the cleanup.

### 4.6 Raising exceptions and defining your own

You raise with `raise`:

```python
if not 1 <= port <= 65535:
    raise ValueError(f"port {port} is outside 1-65535")
```

Good messages say **what** was wrong, **with which value** and **where it came from** (the setting name, the file, the line number). `"invalid port"` costs the reader ten minutes; `"PORT='80x': not a whole number"` costs none.

Inside an `except` block, a bare `raise` re-raises the same exception unchanged: useful after logging it. To **translate** a low-level error into one that your callers understand, raise a different exception **from** it:

```python
except ValueError as exc:
    raise PortError("PORT", raw, "not a whole number") from exc
```

`from exc` links the two: the traceback shows both, labelled "The above exception was the direct cause of the following exception". Without `from`, Python still links them, labelled "During handling of the above exception, another exception occurred", which means "a second error happened while handling the first" and usually signals that the author forgot `from` (or that the handler itself has a bug). `raise ... from None` hides the original when it is only noise.

A **custom exception** is a class that inherits from `Exception`:

```python
class ConfigError(Exception):
    """The configuration cannot be used."""
```

Define your own when callers need to tell your failure apart from Python's (`except ConfigError:`), when several failures belong together (a base class with children) or when the exception should carry data (attributes such as the setting name). Keep hierarchies small: a base class for your module and a handful of children.

### 4.7 Exit codes: what callers do with them

Every process ends with an **exit status** between 0 and 255. By convention 0 means success and anything else means failure. Callers act on that number and nothing else:

- **cron** has no notion of failure beyond the output it mails; wrappers and `|| alert` commands use the code.
- **CI systems** (GitHub Actions, Jenkins) mark the step red for a non-zero code and stop the pipeline.
- **systemd** treats a non-zero code from a service as failure and applies the `Restart=` policy.
- **Monitoring** (Nagios-style) reads 0 OK, 1 WARNING, 2 CRITICAL, 3 UNKNOWN (C05-L03).

In Python, `sys.exit(n)` raises `SystemExit(n)`; `sys.exit("message")` prints the message to standard error and exits with 1; an uncaught exception exits with 1 after printing the traceback. Design the codes as part of the script's interface and document them in the docstring: for example 0 = all verified, 1 = some backups missing or damaged, 2 = cannot verify at all. The last one matters: "I could not look" and "I looked and it is bad" are different situations for the person who is woken up.

### 4.8 Reading a traceback

A traceback lists the **call stack** from the oldest call (top) to the line that raised (bottom). Read it from the **bottom**:

1. The last line: exception type and message. This is what happened.
2. The line above it: the file, line number and function where it was raised, with the source line. This is where.
3. Lines further up: how the program got there. Find the first frame that is **your** code (not the standard library or a package) and start there; the bug is usually in how your code called the library.

When there are two tracebacks separated by "The above exception was the direct cause..." or "During handling of the above exception, another exception occurred", the **last** one is the exception that stopped the program; the earlier one is the cause. Read the cause first, then the final one (section 7.4 shows both forms).

### 4.9 Logging

`print` is for the output of your program (the report a user asked for). A **log** is a running diary about what the program does and what went wrong, with a timestamp, a severity and a source. Python's `logging` module gives you that with four ideas.

**Levels** rank severity. In increasing order: `DEBUG` (10, details for developers), `INFO` (20, normal milestones: "starting", "verified 3 backups"), `WARNING` (30, something unexpected but handled), `ERROR` (40, an operation failed), `CRITICAL` (50, the program cannot continue). A logger or handler with a threshold shows messages at that level or above and hides the rest, so you can leave `DEBUG` calls in the code and switch them on only when needed.

**Loggers** are named sources, created with `logging.getLogger(name)`. The convention is one per module: `log = logging.getLogger(__name__)`. Names form a hierarchy by dots: `brewbase.backup.upload` is a child of `brewbase.backup`, which is a child of `brewbase`, and all are children of the **root logger**. Records travel up the hierarchy to the handlers attached to ancestors.

**Handlers** decide where records go: `StreamHandler` (a terminal; standard error by default), `FileHandler`, `RotatingFileHandler` (starts a new file at a size limit), `SysLogHandler`, and more. One logger can have several handlers, each with its own level and format: a short human format on the terminal and complete JSON in a file.

**Formatters** decide what a record looks like: `"%(asctime)s %(levelname)s %(name)s: %(message)s"`.

Two more points matter in practice:

- `logging.basicConfig(...)` is a shortcut that sets up the root logger once with one handler. It does nothing if the root logger already has handlers. It is fine for a small script's `main()`; for more than one destination, configure handlers yourself (section 7.6).
- **Libraries do not configure logging; applications do.** A module you write for others only calls `getLogger(__name__)` and logs; the program's `main()` decides levels and handlers. Otherwise two modules fight over the format.

Log messages take **lazy arguments**: `log.info("verified %d backups", n)`, not an f-string. The text is only built when the record is actually emitted, and log collectors can group records by the unchanged message template. Inside an `except` block, `log.exception("what failed")` logs at ERROR level and appends the traceback automatically.

Do not log secrets (tokens, passwords, URLs with credentials) and be careful with personal data. A log file is read by more people and kept longer than a program's memory.

### 4.10 Human logs and machine logs

A line like `10:18:56 WARNING brewbase.backup: disk at 91%` is easy for a person and awkward for a log system, which must guess where each field starts. **Structured logging** writes each record as one JSON object per line (JSON Lines):

```text
{"ts": "2026-11-13T04:49:07Z", "level": "ERROR", "logger": "verify", "message": "missing backup", "host": "db-prod-01", "backup": "orders-db.sql.gz"}
```

Collectors (Loki, Elasticsearch, CloudWatch Logs; see the monitoring course) can then filter on `level == "ERROR"` or `backup == "orders-db.sql.gz"` without regular expressions. The pattern is: **humans read the terminal, machines read the file**. The standard library has no JSON formatter built in, but a `Formatter` subclass of about fifteen lines produces one (section 7.6); packages such as `python-json-logger` and `structlog` exist when you need more.

### 4.11 Debugging: evidence before guesses

Debugging is a loop: form a hypothesis, collect evidence, confirm or reject it. In order of cost:

1. **Read the traceback** (4.8). Most bugs end here.
2. **Reproduce with the smallest input** that fails. A bug you can trigger in one line can be explained in one line.
3. **Look at the values**: add `log.debug("values=%r", values)` or a temporary `print(repr(x))`. `repr` shows quotes, trailing spaces and escapes that `print` hides.
4. **Use the debugger** when you need to follow the flow. `breakpoint()` stops the program at that line and opens `pdb`, Python's built-in debugger. Its commands:

| Command | Meaning |
|---|---|
| `l` (list) | show source around the current line |
| `n` (next) | run the current line, stop at the next one in this function |
| `s` (step) | step **into** a function call on this line |
| `c` (continue) | run until the next breakpoint or the end |
| `p expr` / `pp expr` | print (pretty-print) any expression |
| `w` (where) | show the call stack |
| `b 25` / `b func` | set a breakpoint at line 25 / at the start of `func` |
| `q` (quit) | stop the program |

`python -m pdb script.py` starts a script under the debugger, and when it raises an uncaught exception pdb drops you into the frame where it happened ("post-mortem") so you can print the variables that caused it. VS Code's debugger offers the same with clickable breakpoints, a variables panel and a call-stack panel; it uses the same concepts.

### Key terms

- **Exception:** an object raised when an operation fails; it unwinds the call stack until something handles it.
- **Traceback:** the printed call stack at the moment an exception escaped.
- **Bare except:** `except:` with no type; it catches everything, including `SystemExit` and Ctrl+C.
- **Context manager:** an object used with `with` that sets up and reliably cleans up.
- **Exception chaining:** `raise X from Y` links a new exception to its cause.
- **Log level:** a severity rank (DEBUG, INFO, WARNING, ERROR, CRITICAL) used to filter records.
- **Handler / formatter:** where a record goes / how it is written.
- **Structured log:** one machine-readable record (usually JSON) per line.
- **Exit status:** the number a process returns to its caller; 0 means success.
- **Breakpoint:** a place where the debugger stops the program.

## 5. Architecture and working principles

### 5.1 Where failures are handled

A well-structured script has three layers, and each has one job with failures:

1. **Low-level functions** (read a file, call a command, parse a line) **raise** specific exceptions with good messages. They do not print, log-and-continue or exit.
2. **Mid-level functions** catch the exceptions they can genuinely handle (use a default, skip an optional file, count a bad backup) and let the rest through. When they cannot handle an error but can add meaning, they translate it with `raise ... from`.
3. **The top level (`main`)** is the one place that decides what a failure means for the outside world: it logs with a traceback, maps each kind of failure to an exit code, and calls `sys.exit` exactly once.

```text
main()  --- catches ManifestError -> log.critical, exit 2
  |                 catches Exception   -> log.exception, exit 3   (a bug: we want the traceback)
  +-- load_manifest()  raises ManifestError(from OSError / UnicodeDecodeError)
  +-- verify()         counts and logs each bad backup, returns the count
```

This is why the exit codes in the lab's fixed script come out right: only `main` talks to the caller, and it decides from what the lower layers reported.

### 5.2 Anatomy of a log record

When code calls `log.error("upload failed for %s", name)`, Python creates a **record** holding the message, level, logger name, time, file and line, and any exception information. The record is checked against the logger's level, then handed to each handler on that logger and on its ancestors (unless `propagate` is turned off). Each handler checks its own level and then asks its formatter to turn the record into text. Two thresholds therefore apply: the logger's and each handler's. A common setup: the root logger at `DEBUG`, the console handler at `INFO`, a file handler at `DEBUG`.

### 5.3 Working principles

- **Fail loudly, early, specifically.** A script that stops with a clear message is better than one that continues with wrong data.
- **Distinguish "bad" from "cannot tell".** Use different exit codes for "the backup is damaged" and "the manifest could not be read".
- **Log the cause, not only the symptom.** `cannot read manifest.txt: 'ascii' codec can't decode byte 0xc3 in position 61` points at the fix; `error` points nowhere.
- **One place decides.** Low-level code raises; `main` decides exit codes and final messages.
- **Logs are for the reader at 03:00.** Include identifiers (host, file, order id) so the line makes sense without the source code.
- **Test the failure paths**, not only the success path (C05-L16). A fault-injection run, as the lab does, is the only proof that "exit non-zero on failure" is true.

## 6. Real-world engineering examples

These are illustrative scenarios of the kind operations teams meet regularly.

- **The green dashboard over a dead job.** A nightly export script wrapped its main loop in `try/except Exception: continue` so that one bad record would not stop the run. When the database password was rotated, every record failed, the loop "finished" and the script exited 0 with an empty output file. A counter of failures, a threshold ("more than 5 % failed: exit 1") and a logged traceback for the first failure turned a silent outage into a page.
- **The cron job that logged nothing.** A script printed progress with `print` and relied on `>> /var/log/job.log`. After a deployment moved it to a container, standard output was discarded and nobody could say whether it had run. Switching to `logging` with a file handler and an `INFO` line at the start and end ("started", "finished: 3 backups verified in 4.2 s") made absence of the "finished" line itself an alert condition.
- **The traceback that pointed at a library.** An engineer saw `KeyError: 'status'` raised deep inside a JSON helper and spent an hour reading the helper. Reading the traceback from the bottom up to the first line of *their* code showed they had passed it a list instead of a dict; the library was behaving correctly.
- **One log line, three fields.** During an incident, the on-call engineer needed all failed uploads for one database host. Free-text logs forced regular-expression guesses; the JSON log lines made it `jq 'select(.level=="ERROR" and .host=="db-prod-01")'`.

## 7. Technical demonstration

All outputs below were recorded with CPython 3.13 on Windows; file paths in tracebacks are shortened to `/home/ana/...` for readability, and your paths and timestamps will differ. The code uses only the standard library and behaves the same on ubu1 (Python 3.12+), except where a note says otherwise.

### 7.1 The family tree in practice

```python
import json

def attempt(label, func):
    try:
        print(label, "->", func())
    except Exception as exc:
        print(f"{label} -> {type(exc).__name__}: {exc}")

attempt("int('8o80')", lambda: int("8o80"))
attempt("1 / 0", lambda: 1 / 0)
attempt("{}['port']", lambda: {}["port"])
attempt("open missing", lambda: open("/no/such/file"))
attempt("json.loads('{bad')", lambda: json.loads("{bad"))
attempt("'a' + 1", lambda: "a" + 1)
attempt("[1][3]", lambda: [1][3])
print([c.__name__ for c in FileNotFoundError.__mro__])
print([c.__name__ for c in json.JSONDecodeError.__mro__])
print([c.__name__ for c in KeyError.__mro__])
```

```text
int('8o80') -> ValueError: invalid literal for int() with base 10: '8o80'
1 / 0 -> ZeroDivisionError: division by zero
{}['port'] -> KeyError: 'port'
open missing -> FileNotFoundError: [Errno 2] No such file or directory: '/no/such/file'
json.loads('{bad') -> JSONDecodeError: Expecting property name enclosed in double quotes: line 1 column 2 (char 1)
'a' + 1 -> TypeError: can only concatenate str (not "int") to str
[1][3] -> IndexError: list index out of range
['FileNotFoundError', 'OSError', 'Exception', 'BaseException', 'object']
['JSONDecodeError', 'ValueError', 'Exception', 'BaseException', 'object']
['KeyError', 'LookupError', 'Exception', 'BaseException', 'object']
```

`type(exc).__name__` is the class name; `__mro__` ("method resolution order") lists the class and its ancestors, which is the family tree from section 4.2. (`attempt` itself uses `except Exception` as a demonstration harness; that is the "outer edge" case from section 4.4.)

### 7.2 try, except, else, finally

```python
import json

def load_port(path):
    try:
        with open(path, encoding="utf-8") as f:
            data = json.load(f)
    except FileNotFoundError:
        print(f"config {path} not found, using default")
        return 8080
    except json.JSONDecodeError as exc:
        print(f"config {path} is not valid JSON: line {exc.lineno}: {exc.msg}")
        raise SystemExit(2)
    else:
        print("config read cleanly")
        return int(data["port"])
    finally:
        print("load_port finished")
```

With `good.json` containing `{"port": "8081"}`, with a path that does not exist, and with `bad.json` containing `{"port": 8081,}` (a trailing comma):

```text
config read cleanly
load_port finished
8081
config none.json not found, using default
load_port finished
8080
config bad.json is not valid JSON: line 1: Illegal trailing comma before end of object
load_port finished
exit code 2
```

Four things to notice. `finally` ran in all three cases, including the one that left through `SystemExit` and the ones that returned. The `else` block ran only for the good file; if `int(data["port"])` had raised `KeyError`, it would **not** have been caught by the `except` clauses above, which is intended: a missing `"port"` key is a different problem from a missing file. `return` inside `except` and `else` still lets `finally` run first. And the exact wording of the JSON message depends on the Python version (3.13 added "Illegal trailing comma"; earlier versions say "Expecting property name enclosed in double quotes"), so never compare error messages in code; compare exception types.

### 7.3 Context managers: with and contextlib

```python
import contextlib, os, tempfile, time

@contextlib.contextmanager
def lockfile(path):
    fd = os.open(path, os.O_CREAT | os.O_EXCL | os.O_WRONLY)   # fails if the lock exists
    try:
        print("lock taken")
        yield
    finally:
        os.close(fd)
        os.remove(path)
        print("lock released")

lock = os.path.join(tempfile.gettempdir(), "demo.lock")
try:
    with lockfile(lock):
        print("working")
        raise RuntimeError("boom")
except RuntimeError as exc:
    print("caught:", exc)
print("lock file still there?", os.path.exists(lock))
```

```text
lock taken
working
lock released
caught: boom
lock file still there? False
```

The lock was released **before** the exception reached the outer `except`, and no lock file was left behind. `os.O_EXCL` with `O_CREAT` makes the creation fail with `FileExistsError` if another run holds the lock: a simple way to stop two copies of a cron job from running together. The `finally` inside a generator-based context manager is what guarantees the cleanup; without it, an exception in the `with` body would be re-raised at the `yield` and skip the lines after it.

### 7.4 Custom exceptions, raise from, and the traceback chain

```python
# portcheck.py
class ConfigError(Exception):
    """The configuration cannot be used."""

class PortError(ConfigError):
    def __init__(self, name, value, reason):
        super().__init__(f"{name}={value!r}: {reason}")
        self.name, self.value, self.reason = name, value, reason

def read_port(env):
    raw = env.get("PORT", "8080")
    try:
        port = int(raw)
    except ValueError as exc:
        raise PortError("PORT", raw, "not a whole number") from exc
    if not 1 <= port <= 65535:
        raise PortError("PORT", raw, "outside 1-65535")
    return port

def start(env):
    return read_port(env)

if __name__ == "__main__":
    print(start({"PORT": "8081"}))
    start({"PORT": "80x"})
```

```text
8081
Traceback (most recent call last):
  File "/home/ana/portcheck.py", line 12, in read_port
    port = int(raw)
ValueError: invalid literal for int() with base 10: '80x'

The above exception was the direct cause of the following exception:

Traceback (most recent call last):
  File "/home/ana/portcheck.py", line 24, in <module>
    start({"PORT": "80x"})
    ~~~~~^^^^^^^^^^^^^^^^^^
  File "/home/ana/portcheck.py", line 20, in start
    return read_port(env)
  File "/home/ana/portcheck.py", line 14, in read_port
    raise PortError("PORT", raw, "not a whole number") from exc
PortError: PORT='80x': not a whole number
```

Read it bottom-up: the final exception is `PortError: PORT='80x': not a whole number`, raised at line 14 of `read_port`, called from `start`, called from the main block. The block above the blank line is the **cause**: the `ValueError` from `int(raw)`. The `~~~^^^` markers (Python 3.11+) point at the part of the line that failed. The exit status is 1; `echo $?` prints `1`.

Now the version without `from`:

```python
def parse(line):
    try:
        return int(line)
    except ValueError:
        raise RuntimeError("bad line")      # forgot 'from'
parse("x")
```

```text
Traceback (most recent call last):
  File "/home/ana/b2.py", line 3, in parse
    return int(line)
ValueError: invalid literal for int() with base 10: 'x'

During handling of the above exception, another exception occurred:

Traceback (most recent call last):
  File "/home/ana/b2.py", line 6, in <module>
    parse("x")
  File "/home/ana/b2.py", line 5, in parse
    raise RuntimeError("bad line")      # forgot 'from'
RuntimeError: bad line
```

Same two exceptions, different sentence. "During handling" tells you the second error happened inside an `except` block; when you did not mean that, add `from exc`.

### 7.5 What a bare except does to exit codes

```python
import sys
def check():
    try:
        sys.exit(2)
    except:                       # bare
        print("swallowed the exit")
check()
print("still running")
```

```text
swallowed the exit
still running
```

`sys.exit(2)` raised `SystemExit`, the bare `except:` caught it and the script carried on as if nothing had happened and finished with exit code 0. Change `except:` to `except Exception:` and `SystemExit` passes through, as it should. The related one-liners: `raise SystemExit("config missing")` prints `config missing` to standard error and exits with 1; `python -c "raise ValueError('x')"` exits with 1 as well.

### 7.6 Logging: levels, handlers, JSON

First the simplest useful setup, with `basicConfig`:

```python
import logging
logging.basicConfig(level=logging.INFO,
                    format="%(asctime)s %(levelname)-8s %(name)s: %(message)s",
                    datefmt="%H:%M:%S")
log = logging.getLogger("brewbase.backup")
log.debug("not shown at INFO")
log.info("starting, %d files", 3)
log.warning("disk at %d%%", 91)
try:
    1 / 0
except ZeroDivisionError:
    log.exception("division failed")
logging.getLogger("brewbase.backup.upload").error("upload failed for %s", "orders.sql.gz")
```

```text
10:18:56 INFO     brewbase.backup: starting, 3 files
10:18:56 WARNING  brewbase.backup: disk at 91%
10:18:56 ERROR    brewbase.backup: division failed
Traceback (most recent call last):
  File "/home/ana/b3.py", line 8, in <module>
    1 / 0
    ~~^~~
ZeroDivisionError: division by zero
10:18:56 ERROR    brewbase.backup.upload: upload failed for orders.sql.gz
```

`log.debug` printed nothing because the level is `INFO`; the `%%` prints a literal percent sign (lazy arguments use `%` placeholders); `log.exception` added the traceback; and the child logger `brewbase.backup.upload` used the root configuration because records travel up the hierarchy. `basicConfig` writes to standard error by default, which keeps standard output clean for the script's real output.

Now two handlers, one human and one machine:

```python
import json, logging, sys, time

class JsonFormatter(logging.Formatter):
    def format(self, record):
        entry = {
            "ts": time.strftime("%Y-%m-%dT%H:%M:%S", time.gmtime(record.created)) + "Z",
            "level": record.levelname,
            "logger": record.name,
            "message": record.getMessage(),
        }
        for key in ("host", "backup"):            # fields passed with extra={...}
            if hasattr(record, key):
                entry[key] = getattr(record, key)
        if record.exc_info:
            entry["exception"] = self.formatException(record.exc_info)
        return json.dumps(entry)

def setup(json_file=None):
    root = logging.getLogger()
    root.setLevel(logging.DEBUG)
    console = logging.StreamHandler(sys.stderr)
    console.setLevel(logging.INFO)
    console.setFormatter(logging.Formatter("%(levelname)s %(message)s"))
    root.addHandler(console)
    if json_file:
        fh = logging.FileHandler(json_file, encoding="utf-8")
        fh.setFormatter(JsonFormatter())
        root.addHandler(fh)

setup("run.jsonl")
log = logging.getLogger("verify")
log.debug("checking %s", "orders-db.sql.gz")
log.error("missing backup", extra={"host": "db-prod-01", "backup": "orders-db.sql.gz"})
try:
    int("x")
except ValueError:
    log.exception("bad size in manifest")
```

On the terminal (standard error), only INFO and above, in the short format:

```text
ERROR missing backup
ERROR bad size in manifest
Traceback (most recent call last):
  File "/home/ana/c1.py", line 35, in <module>
    int("x")
    ~~~^^^^^
ValueError: invalid literal for int() with base 10: 'x'
```

And in `run.jsonl`, everything from DEBUG up, one object per line (the long traceback string is shortened here):

```text
{"ts": "2026-11-13T04:49:07Z", "level": "DEBUG", "logger": "verify", "message": "checking orders-db.sql.gz"}
{"ts": "2026-11-13T04:49:07Z", "level": "ERROR", "logger": "verify", "message": "missing backup", "host": "db-prod-01", "backup": "orders-db.sql.gz"}
{"ts": "2026-11-13T04:49:07Z", "level": "ERROR", "logger": "verify", "message": "bad size in manifest", "exception": "Traceback (most recent call last):\n  File ... ValueError: invalid literal for int() with base 10: 'x'"}
```

The root logger is at `DEBUG` so that nothing is lost; the console handler filters to `INFO` for people; the file keeps all. `extra={...}` attaches custom fields to the record, which the formatter reads with `hasattr`/`getattr`. Filter the file with `jq`: `jq -c 'select(.level=="ERROR")' run.jsonl` (C06 covers `jq`; C05-L10 covers JSON).

### 7.7 Debugging with pdb

```python
# avg.py
def average(values):
    total = 0
    for v in values:
        total += v
    return total / len(values)

def report(groups):
    for name, values in groups.items():
        print(name, average(values))

report({"orders": [4, 6], "menu": []})
```

Run normally, it prints `orders 5.0` and then fails:

```text
orders 5.0
Traceback (most recent call last):
  File "/home/ana/avg.py", line 11, in <module>
    report({"orders": [4, 6], "menu": []})
  File "/home/ana/avg.py", line 9, in report
    print(name, average(values))
  File "/home/ana/avg.py", line 5, in average
    return total / len(values)
ZeroDivisionError: division by zero
```

The traceback already says what and where: `len(values)` is 0 because the `menu` list is empty. To see how the program reached that state, set a breakpoint at `average` and step:

```bash
python3 -m pdb -c "break average" -c continue avg.py
```

```text
Breakpoint 1 at /home/ana/avg.py:2
> /home/ana/avg.py(2)average()
-> total = 0
(Pdb) n
> /home/ana/avg.py(3)average()
-> for v in values:
(Pdb) n
> /home/ana/avg.py(4)average()
-> total += v
(Pdb) p values
[4, 6]
(Pdb) p total
0
(Pdb) c
orders 5.0
> /home/ana/avg.py(2)average()
-> total = 0
(Pdb)
```

`n` ran lines one at a time, `p` printed variables, and `c` continued to the next call, which is the one for `menu`. At that stop `p values` would show `[]`. The fix is a decision for the author: return `0.0`, return `None`, or raise a clearer error. (The recorded session passed the commands on standard input; in a terminal you type them at the `(Pdb)` prompt.) In your own code, writing `breakpoint()` on the line where you want to stop does the same without command-line options; set `PYTHONBREAKPOINT=0` to disable all `breakpoint()` calls in a run.

### 7.8 A deliberate exit code policy

```python
import logging, sys
log = logging.getLogger("verify")
OK, BAD, CANNOT_VERIFY = 0, 1, 2

def main():
    try:
        entries = load_manifest("manifest.txt")     # raises ManifestError
    except ManifestError as exc:
        log.critical("cannot verify: %s", exc)
        return CANNOT_VERIFY
    failed = verify(entries)                        # logs each problem, returns a count
    if failed:
        print(f"FAILED: {failed} of {len(entries)} backups missing or damaged")
        return BAD
    print(f"OK: {len(entries)} backups verified")
    return OK

if __name__ == "__main__":
    logging.basicConfig(level=logging.INFO, format="%(levelname)s %(name)s: %(message)s")
    sys.exit(main())
```

`main()` **returns** a code and the last line passes it to `sys.exit`, so `main` can be tested by calling it and comparing the number (C05-L16). The fixed script in the lab's solution follows this shape.

## 8. Hands-on lab

The full lab is in [`../labs/LAB08_The_Script_That_Always_Says_OK/README.md`](../labs/LAB08_The_Script_That_Always_Says_OK/README.md). Summary:

- **Objective:** fix `verify_backups.py`, which reports success while backups are missing, and write a five-line incident note.
- **Environment and cost:** ubu1 or WSL2 (tier `local`); free; about 90 minutes.
- **You will:** run the script against a backup directory where `orders-db.sql.gz` is gone and see it say OK; read the code; use `pdb` and `logging` to find three faults (a bare `except` that swallows a decoding error, an `except Exception: continue` that discards per-file errors, and an unconditional `sys.exit(0)`); fix them; and give the script exit codes 0 / 1 / 2 and a logged cause for each failure.
- **Validation:** `check.sh` runs your script against a healthy directory and three injected faults (a missing backup, a damaged backup, a manifest that cannot be decoded) and checks exit code, that the output no longer says OK, and that the cause appears in the log on standard error; it also checks for a bare `except:` and for the incident note.

**Browser practice:** the in-browser Python on this page runs the exception, logging and pdb-free examples of this lesson; the lab itself needs a terminal and real files.

## 9. Common mistakes and troubleshooting

| Symptom | Cause | Fix |
|---|---|---|
| The script always exits 0, even when it printed an error | Final `sys.exit(0)` or no exit code; errors were printed but not counted | Count failures; `sys.exit(1)` when the count is above 0 |
| Ctrl+C does not stop the script | Bare `except:` (or `except BaseException`) inside a loop | Catch specific exceptions; `except Exception` at most |
| `sys.exit(2)` inside a `try` has no effect | The handler caught `SystemExit` | Do not use a bare `except`; call `sys.exit` outside the `try` |
| An empty report and exit 0 after an unreadable input | `except: pass` returned an empty list | Raise a specific error and exit 2 ("cannot verify") |
| `UnicodeDecodeError: 'ascii' codec can't decode byte 0xc3` | File opened with the wrong encoding | `open(path, encoding="utf-8")` (C05-L02, L06); decide `errors=` policy explicitly |
| Two tracebacks and "During handling of the above exception, another exception occurred" | New exception raised inside `except` without `from` | `raise NewError(...) from exc`; also check the handler for its own bug |
| Log lines are missing | Level too high (`WARNING` default) or `basicConfig` called after another handler existed | Set the level; configure logging once, early in `main`; `basicConfig(force=True)` to replace handlers |
| Every message appears twice | Handler added to both a child logger and root, or `basicConfig` plus `addHandler` | One handler on the root logger; or set `logger.propagate = False` |
| `TypeError: not all arguments converted during string formatting` printed by logging | Mismatch between `%s` placeholders and arguments | Match placeholders and arguments; never mix f-strings and `%` args |
| A password appears in the log | The record included a full URL or header dump | Log identifiers, not credentials; redact before logging |
| `pdb` shows `(Pdb)` but typed commands do nothing under cron | No terminal (stdin) | Debug interactively; in unattended runs rely on logs and `faulthandler` |
| Exception message differs between Python versions | Messages are not a stable interface | Compare exception types and attributes, not text |

## 10. Best practices

- Catch the narrowest exception that you can handle; keep the `try` body to the lines that can raise it.
- No bare `except:`; `except Exception` only at the outer edge, always with the traceback logged.
- Never `except ...: pass`. If you really want to ignore something, say why in a comment and prefer `contextlib.suppress(FileNotFoundError)` for one specific, harmless case.
- Raise specific exceptions with messages that name the value and where it came from; translate with `raise ... from exc`.
- Use `with` for anything that must be released; write small context managers for locks and temporary state.
- Design exit codes as an interface (0 success, 1 failure found, 2 cannot do the job) and document them in the docstring.
- One `getLogger(__name__)` per module; applications configure handlers once in `main`; libraries do not.
- Use lazy `%s` arguments, `log.exception` inside `except`, and `extra={...}` or JSON for fields that machines will filter on.
- Humans read the terminal (INFO, short format), machines read the file (DEBUG, JSON lines).
- Never log secrets; log identifiers.
- Debug by evidence: smallest reproduction, `repr` of values, then `breakpoint()`; fix the cause, then add a test or a fault-injection case.

## 11. Knowledge check

1. What does this print?

   ```python
   def f(x):
       try:
           r = 10 / x
       except ZeroDivisionError:
           print("zero")
           r = None
       else:
           print("ok")
       finally:
           print("done")
       return r
   print(f(2))
   print(f(0))
   ```
2. A colleague's script contains `try: ... except: pass` around its main loop. Give two concrete things that can now go wrong that would not go wrong without it.
3. In this code, which message is printed when `data.json` does not exist, and why does the second `except` never run?

   ```python
   try:
       open("data.json")
   except Exception:
       print("something failed")
   except FileNotFoundError:
       print("file missing")
   ```
4. Read this traceback from the bottom. What happened, where, and which line of the script's own code would you open first?

   ```text
   Traceback (most recent call last):
     File "/home/ana/q4.py", line 7, in <module>
       print(port(load("cfg.json")))
     File "/home/ana/q4.py", line 6, in port
       return int(cfg["port"])
   KeyError: 'port'
   ```
5. What does this print, and why is `a` missing?

   ```python
   import logging
   logging.basicConfig(format="%(levelname)s:%(message)s")
   log = logging.getLogger("x")
   log.info("a")
   log.warning("b")
   log.setLevel(logging.DEBUG)
   log.debug("c")
   ```
6. A backup-verification script can end in three situations: all backups good; some backups missing or damaged; the manifest file cannot be read. Assign an exit code to each, explain why the third is not the same as the second, and say what `main` should do so the code is correct.
7. Multiple choice. A function catches a `ValueError` from `int(raw)` and wants to raise its own `PortError` so that the traceback still shows the original. Which is correct?
   - (a) `raise PortError("bad port")`
   - (b) `raise PortError("bad port") from exc`
   - (c) `return PortError("bad port")`
   - (d) `except PortError: raise ValueError`
8. Practical. You have a script `avg.py` and suspect `average()` receives an empty list. Give the command that starts it under `pdb` with a breakpoint on `average`, and name the pdb commands to run the current line, step into a call, print a variable and continue.
9. Why should library modules call `logging.getLogger(__name__)` but never `logging.basicConfig()`?
10. You want a terminal that shows only `INFO` and above in short form while a file keeps everything as JSON lines. Which objects do you need, and at what level should the logger itself be set?

Answers: [`../exercises/L08_answers.md`](../exercises/L08_answers.md)

## 12. Practical assignment

**Task: `check_deploy_config.py` for the Brewbase pipeline.** Write a script that validates a deployment settings file before a release is allowed to continue.

Input: `check_deploy_config.py SETTINGS.json`. A valid file is a JSON object such as `{"service": "orders-api", "port": 8080, "replicas": 3}` where `service` is a non-empty string, `port` is an integer from 1 to 65535 and `replicas` is an integer from 1 to 20.

1. Define `ConfigError` and at least two child classes (for example `SettingsFileError` for an unreadable or malformed file, and `InvalidSetting` carrying the setting name and the bad value).
2. `load_settings(path)` and `validate(settings)` **raise** these exceptions with messages that name the file or setting and the value; the original `OSError` or `JSONDecodeError` must be chained with `from`.
3. `main()` is the only place that logs the final outcome and returns an exit code: **0** all settings valid, **1** one or more settings invalid (report **all** invalid settings, not only the first), **2** the file cannot be read or is not valid JSON, **3** an unexpected bug (log the traceback with `log.exception`).
4. Logging: human format at `INFO` on standard error; additionally, when the environment variable `LOG_JSON` names a file, write every record at `DEBUG` as JSON lines to that file, with `ts`, `level`, `logger` and `message` fields. `LOG_LEVEL` sets the console level (default `INFO`).
5. No bare `except`, no `except Exception` outside `main`, and `print` only for the final one-line result on standard output.

**Acceptance criteria:** a valid file exits 0 and prints `OK`; a file with `port: 99999` and `replicas: 0` exits 1 and the log names both settings; a missing file and a file containing `{bad` each exit 2 with the cause logged; `LOG_JSON=run.jsonl` produces a file where every line parses with `json.loads`; running with `LOG_LEVEL=DEBUG` shows extra detail on the terminal; `grep -n "except:" check_deploy_config.py` finds nothing.

Hints: [`../exercises/L08_hints.md`](../exercises/L08_hints.md) · Reference solution: [`../exercises/L08_solution.md`](../exercises/L08_solution.md) · Knowledge-check answers: [`../exercises/L08_answers.md`](../exercises/L08_answers.md)

## 13. Lesson summary

- An exception is raised when an operation fails and unwinds the call stack until something handles it; uncaught, it prints a traceback and the script exits with code 1.
- Exceptions form a hierarchy. Catch the narrowest type you can handle; `except OSError` also catches `FileNotFoundError`. `SystemExit` and `KeyboardInterrupt` are outside `Exception`.
- `try` holds only the risky lines; `else` runs on success; `finally` always runs; `with` is the shortcut for guaranteed cleanup.
- Never use a bare `except:` or `except: pass`; it hides bugs, swallows `sys.exit` and Ctrl+C and makes failures invisible. `except Exception` belongs at the outer edge, with the traceback logged.
- Raise specific exceptions with messages that name the value and its origin; define small custom hierarchies; use `raise New from exc` to keep the cause.
- Exit codes are the interface to cron, CI, systemd and monitoring: choose them deliberately, distinguish "bad" from "cannot tell", and decide them in one place (`main`).
- `logging`: levels (DEBUG to CRITICAL), named loggers per module, handlers (where), formatters (how); applications configure, libraries only log; lazy `%s` arguments; `log.exception` in handlers; JSON lines for machines and short text for people.
- Debug with evidence: read the traceback bottom-up, reproduce small, look at `repr` values, then `breakpoint()` / `python -m pdb` with `l n s p c w q`.

## 14. Further learning

Optional. This lesson is complete without these.

- [The Python Tutorial (official)](https://docs.python.org/3/tutorial/) (Python Software Foundation): chapter 8, "Errors and Exceptions", covers try, except, else, finally, raising and chaining; the standard library's Logging HOWTO and `pdb` pages are linked from the same documentation.
- [Automate the Boring Stuff with Python](https://automatetheboringstuff.com/) (Al Sweigart): the chapters on debugging and logging walk through tracebacks, assertions and the logging module for beginners.
