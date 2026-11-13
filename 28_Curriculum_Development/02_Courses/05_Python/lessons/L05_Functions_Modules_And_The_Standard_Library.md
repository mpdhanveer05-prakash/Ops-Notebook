---
id: C05-L05
course: C05
module: C05-M1
title: Functions, modules and the standard library
level: beginner
type: hands-on
estimated_minutes: 150
prerequisites: [C05-L04]
environment: local
cost: "Free"
tools: ["ubu1: Ubuntu Server 24.04 LTS, or WSL2 Ubuntu 24.04", "CPython 3.12 or newer (examples recorded with 3.13)", "In-browser Python on the course website"]
diagrams: []
labs: [C05-LAB05]
browser: {runtime: python, mode: full}
deprecations: []
status: draft
last_reviewed: 2026-11-13
validated_on: null
---

# Functions, modules and the standard library

## 1. Lesson introduction

The threshold checker you wrote in C05-L03 is one long script. It works, but it has a problem that every growing script reaches: you cannot reuse a part of it. The next tool you write also needs "is this disk too full?", so you copy the lines, and now two scripts carry the same logic. Six months later someone fixes a bug in one copy and not the other. And you cannot test the logic without running the whole script against a real disk.

The cure is to give each piece of logic a name. A **function** is a named, reusable block of code with inputs (parameters) and an output (a return value). A **module** is a Python file whose functions other files can **import**. The **standard library** is the large collection of modules that ships with Python: dates, paths, JSON, sockets, platform information, file copying, timing. A good automation engineer writes small functions, groups them in modules, and reaches for the standard library before writing anything by hand or installing anything.

**The problem this lesson solves:** you will refactor a long script into small functions with clear parameters and return values, understand why a function should not reach into global variables, split code across files, make a file usable both as a script and as a library with the `if __name__ == "__main__"` guard, and take a guided tour of the standard-library modules you will use for the rest of the course. The lab refactors your LAB03 checker into a reusable `checks` module and imports it from a second script.

## 2. Prerequisites

- Values and strings (C05-L02); decisions and loops, exit codes (C05-L03); lists, dicts and sets, mutable defaults previewed (C05-L04).
- Python 3.12 or newer. One standard-library module here, `zoneinfo`, needs the system's time-zone database: Ubuntu has it, but on Windows run `python -m pip install tzdata` once (section 7.7).

## 3. Learning objectives

By the end of this lesson you will be able to:

1. Refactor a script into small functions with clear parameters, return values and docstrings.
2. Explain local and global scope and avoid hidden shared state.
3. Split code into modules and import them, using the `if __name__ == '__main__'` guard.
4. Locate and use standard-library modules for dates, paths, platform data and JSON.

## 4. Conceptual explanation

### 4.1 Defining and calling functions

You define a function with `def`, a name, parentheses with its **parameters**, a colon, and an indented block. `return` sends a value back to the caller.

```python
def classify(value, warn, crit):
    """Return 'OK', 'WARNING' or 'CRITICAL' for a value where higher is worse."""
    if value >= crit:
        return "CRITICAL"
    if value >= warn:
        return "WARNING"
    return "OK"
```

The values you pass when calling are called **arguments**: `classify(85, 80, 90)`. Arguments can be **positional** (matched to parameters by order) or **keyword** (matched by name: `classify(value=95, warn=80, crit=90)`). Keyword arguments make calls self-documenting and let you change order; use them whenever a call has more than two or three arguments or any argument whose meaning is not obvious (`True`, `5`, `None`).

A **default value** (`def disk_status(pct, warn=80, crit=90)`) makes a parameter optional. Parameters with defaults must come after those without. Forgetting a required argument raises `TypeError: classify() missing 1 required positional argument: 'crit'`.

A function that reaches its end without a `return`, or has a bare `return`, returns `None`. This matters: a function that computes something but forgets `return` gives the caller `None`, and the bug appears far away, usually as `TypeError: 'NoneType' object is not subscriptable`.

A function can return **several values** by returning a tuple: `return min(values), max(values)`, unpacked by the caller as `lo, hi = min_max(values)` (the unpacking of C05-L04). For more than two or three results, return a dictionary or a named record so that callers cannot mix up the order.

### 4.2 What makes a good function

- **One job, described by its name.** `disk_percent(mount)` computes a percentage. A function named `check_everything_and_email` is several functions in a trench coat.
- **Inputs in, result out.** Take what you need as parameters and `return` the result. Do not read global variables or print inside a function that computes something; let the caller decide what to do with the result. A function that returns a value is easy to test; one that prints and exits is not.
- **Short.** If a function does not fit on a screen, or you need to scroll to see where a loop ends, split it.
- **Documented.** A **docstring** is a string literal as the first statement of the function. `help(classify)` and editors show it. One line is enough for simple functions: what it returns and any unusual condition.
- **Predictable.** Same inputs give the same result and nothing else changes. Such a function is called **pure**. Pure functions are the easiest to test (C05-L16 builds on this), and the structure "pure logic in the middle, input and output at the edges" is the main design rule of this lesson.

### 4.3 `*args` and `**kwargs`, with restraint

A parameter written `*paths` collects extra positional arguments into a tuple; `**options` collects extra keyword arguments into a dictionary. They also work in reverse at the call site: `classify(*args)` unpacks a sequence into positional arguments and `classify(95, **kw)` unpacks a dictionary into keyword arguments.

```python
def total_size(*paths, unit="MB"):
    ...
total_size("a", "b", unit="GB")
```

Parameters after `*paths` can only be passed by keyword, which is a good way to make an option unmistakable. Python also lets you mark parameters **positional-only** (before a `/`) or **keyword-only** (after a `*`), as in `def f(a, b, /, c, *, d)`; you will meet these in library documentation.

Use `*args` and `**kwargs` when you really forward arbitrary arguments to another function (wrappers, decorators). Do not use them to avoid naming your parameters: `def check(**options)` hides what the function accepts, so a misspelled option is silently ignored. Explicit parameters are better documentation and catch typos.

### 4.4 Type hints

**Type hints** are optional annotations that say what types a function expects and returns:

```python
def percent_used(used: int, total: int) -> float:
    """Return used/total as a percentage; 0.0 when total is 0."""
```

Python does **not** enforce them when running: `percent_used("a", "b")` still runs and fails inside with a `TypeError` from the division. Their value is for people and tools: they document the contract, editors use them for completion, and a type checker (for example mypy or pyright, C05-L17) can find mismatches before the script runs. Use them on function signatures; leave local variables unannotated unless the type is not obvious. Common forms: `str`, `int`, `float`, `bool`, `list[str]`, `dict[str, int]`, `tuple[int, str]`, and `X | None` for "either an `X` or `None`" (older code writes `Optional[X]`).

### 4.5 Scope: local, global and hidden shared state

**Scope** is the region of code where a name is visible. Names assigned inside a function are **local** to that call and disappear when it returns. Names assigned at the top of the file are **global** (module-level). Python looks a name up in this order: local, enclosing functions, module, built-ins.

Reading a global from inside a function works. **Assigning** to a name inside a function creates a *new local* variable, even when a global of the same name exists. Worse, if a function both reads and assigns the same name, Python treats it as local for the whole function, and the read fails: `UnboundLocalError: cannot access local variable 'x' where it is not associated with a value` (section 7.2). The `global` statement can force assignment to the module-level name, but needing it is nearly always a sign of **hidden shared state**: the function's result depends on, or changes, something that is not in its parameters, so you cannot understand or test it by reading its signature.

Two related facts from C05-L04 complete the picture. First, arguments are passed as references, so a function that receives a list or dictionary and calls `.append` on it changes the caller's object; a function that rebinds its parameter (`items = items + ["z"]`) does not. Document which your function does, and prefer returning a new object. Second, a default value is evaluated once, so never use a mutable default (`def f(x, items=[])`); use `None` and create the list inside the function, as shown in section 7.2.

### 4.6 Modules, packages and imports

Any `.py` file is a **module**; its name is the filename without `.py`. `import checks` runs `checks.py` once, creates a module object, and gives you a name `checks` through which you reach its functions: `checks.classify(...)`. There are three import styles:

| Style | Effect | Use when |
|---|---|---|
| `import checks` | you write `checks.classify(...)` | default; the origin of every name is visible |
| `from checks import classify, OK` | names enter your namespace directly | few names, used often |
| `import checks as ck` | shorter alias | long module names; conventions such as `import numpy as np` |

Avoid `from checks import *`: it hides where names come from and can overwrite your own.

Python searches for modules in a list called `sys.path`: first the folder of the script you ran (or the current folder for `python -c` and `python -m`), then the standard library, then installed packages (full detail in C05-L17, figure C05-D06). Consequence: **never name your file after a standard-library module** (`json.py`, `random.py`, `platform.py`, `socket.py`). Your file shadows the real one, and `import json` loads your code instead; section 7.5 shows it happening.

A **package** is a folder of modules that Python can import as a unit. Traditionally the folder contains an `__init__.py` file (it may be empty) and `from brewops import checks` then imports `brewops/checks.py`. Modern Python also accepts folders without `__init__.py` ("namespace packages"), but add one to your own packages: tools expect it, and it is the place to put package-level imports.

Importing a module runs its top-level code once and caches the module in `sys.modules`; a second `import checks` anywhere in the program reuses the cached object.

### 4.7 Script versus library: the `__main__` guard

The same file is often both: a tool you run (`python3 check_host.py`) and a source of functions others import. Python sets a special variable `__name__` in each module: it is `"__main__"` when the file is run directly and the module's own name (`"checks"`) when it is imported. The standard idiom runs the program only in the first case:

```python
def main() -> int:
    ...
    return status

if __name__ == "__main__":
    sys.exit(main())
```

Without the guard, importing the file would run the whole program (reading arguments, printing, exiting) as a side effect, so you could not import `classify` into a test or another script. The pattern also puts the program's logic in `main()`, where it can be called from tests with arguments passed in explicitly (`main(["/var"])` instead of reading `sys.argv`).

Two further conventions: put all `import` statements at the top of the file in three groups separated by blank lines (standard library, third-party, your own), and keep module-level code to definitions and constants.

### 4.8 A standard-library tour

"Batteries included" means that most operations tasks need no installation. The modules below cover the course; you will use each again in later lessons. Learn what exists and where to look (`help(module)`, the official library reference), not every function.

| Module | What it gives you | Typical use |
|---|---|---|
| `datetime` | `datetime`, `date`, `timedelta`, `timezone`; `strptime`/`strftime`, `isoformat`, `fromisoformat` | parse log timestamps, compute file ages, format reports |
| `zoneinfo` | `ZoneInfo("Europe/London")` time zones from the IANA database | convert UTC to local time, handle daylight saving |
| `time` | `time.monotonic()`, `time.sleep()`, `time.time()` | timing, polling deadlines (C05-L03) |
| `platform` | `platform.system()`, `release()`, `machine()`, `python_version()` | report which OS and Python a script runs on |
| `socket` | `gethostname()`, `create_connection()`, `getservbyname()` | TCP port checks, hostname |
| `json` | `dumps`, `loads`, `dump`, `load` | read and write JSON (C05-L10 covers it fully) |
| `pathlib` | `Path` objects for file paths | joining, existence checks, reading (C05-L06) |
| `shutil` | `disk_usage`, `copy2`, `move`, `which`, `make_archive` | copy and archive files, find programs |
| `os`, `sys` | environment, `getloadavg`, `argv`, `exit` | configuration, process information |
| `collections`, `itertools`, `functools` | `Counter`, grouping and iteration helpers | counting and data wrangling |

Two modules need a little more explanation because date and time handling is a classic source of automation bugs.

**Naive versus aware datetimes.** A `datetime` is **naive** if it has no time-zone information (`datetime(2026, 11, 13, 9, 30)`) and **aware** if it has (`..., tzinfo=timezone.utc`). You cannot subtract or compare a naive and an aware datetime (it raises `TypeError`), and a naive value silently means "whatever zone the machine is in", which differs between your laptop and a server. Rule for automation: **store and compute in UTC with aware datetimes; convert to a local zone only for display.** `datetime.now(timezone.utc)` gives the current aware UTC time. `dt.astimezone(ZoneInfo("Asia/Kolkata"))` converts it for display.

**Parsing and formatting.** `datetime.strptime(text, format)` parses text using format codes (`%d` day, `%b` abbreviated month name, `%Y` four-digit year, `%H:%M:%S` time, `%z` UTC offset); `dt.strftime(format)` goes the other way. `dt.isoformat()` and `datetime.fromisoformat(text)` handle the ISO 8601 form `2026-11-13T09:30:00+00:00`, which is the best format for data you store. Subtracting two datetimes gives a `timedelta` with `.days` and `.total_seconds()`.

**Time zones need data.** `ZoneInfo` reads the system's IANA time-zone database. Linux and macOS have one; Windows does not, so the `tzdata` package from PyPI supplies it (`python -m pip install tzdata`). That is the one place in this lesson where a standard-library feature depends on an installable package.

### 4.9 Finding the right module

When you need to do something, search in this order: (1) the built-ins and the standard library (`help()`, the library index of the official documentation); (2) a well-known third-party package (C05-L12 and C05-L17 cover installation and when to accept a dependency); (3) write it yourself. The standard library is preferable because it needs no installation, ships with every Python, receives security fixes with the interpreter and is understood by every Python developer. The deprecation notes in the official documentation also tell you when a module is being removed: since Python 3.13 a number of long-unused modules (such as `cgi`, `telnetlib`, `crypt` and `pipes`) are gone, so old tutorials that import them do not work on current Python.

### Key terms

- **Function / parameter / argument:** named reusable code / the name in the definition / the value in the call.
- **Return value:** what the function hands back; `None` when there is no `return`.
- **Keyword argument / default value:** passed by name / used when the caller omits it.
- **Docstring:** the string at the top of a function, module or class that documents it.
- **Pure function:** result depends only on its inputs; no side effects.
- **Scope:** where a name is visible; local, global, built-in.
- **Module / package:** a `.py` file / a folder of modules, usually with `__init__.py`.
- **`__name__` guard:** `if __name__ == "__main__":`, which runs code only when the file is executed directly.
- **Type hint:** an optional, unenforced annotation of parameter and return types.
- **Naive / aware datetime:** without / with time-zone information.

## 5. Architecture and working principles

### 5.1 From one long script to modules

The refactoring of this lesson follows the structure of every well-organised script in this course:

1. **Library module** (`checks.py`): small functions that take parameters and return values. No prints, no `sys.exit`, no reading of arguments or environment variables. Importing it does nothing visible.
2. **Thin script** (`check_host.py`): reads the environment and arguments, calls the library, prints, and turns the result into an exit code. It is short because the work is in the library.
3. **A second script** (`check_ports.py`) imports the same library for a different purpose.

```text
  check_host.py ----\                      /--- classify(), check_disk(), check_load()
                     >--- import checks ---<
  check_ports.py ---/                      \--- check_tcp(), summarise()
   (reads input,                           (pure logic or one clearly named
    prints, exits)                          side effect each; returns values)
```

The dividing line is simple: **input and output at the edges, logic in the middle.** The middle can be tested by calling functions with chosen values (C05-L16); the edges are tested by running the script.

### 5.2 How an import executes

`import checks` does four things the first time: finds `checks.py` along `sys.path`; creates a new module object; runs the file top to bottom inside that object's namespace (so `def` statements create the functions and any top-level `print` would run now); and stores the module in `sys.modules` under the name `checks`. Later imports skip steps 1 to 3. This explains three behaviours you will meet: top-level code in a module runs on first import, so keep it free of side effects; a function that reads `sys.argv` at import time makes the module hard to reuse; and editing a module while a long-running program is already running has no effect until it restarts, because the cached module object is reused.

### 5.3 Working principles

- Small functions with a clear name, a docstring, explicit parameters and a returned result.
- No function reads globals it was not given, or changes arguments without saying so.
- Library code returns values and raises errors; only the script prints and exits.
- Every importable file has a `__main__` guard or no executable code at all.
- Never name a file after a standard-library module.
- Prefer the standard library; add a dependency only when it earns its place.
- Compute in UTC; format for local time at the last moment.

## 6. Real-world engineering examples

These are illustrative scenarios of the kind operations teams meet regularly.

- **The copy-pasted threshold.** Three scripts each contained their own copy of "disk is critical at 90 %". When the team changed the policy to 85 % for database hosts, two scripts were updated and one was forgotten for a year. Moving the rule into one `classify` function in a shared module made the next change a one-line edit with one test.
- **The module that ran a deploy on import.** A helper script lacked the `__main__` guard. A colleague imported one of its functions into a report tool, and every time the report ran, it also started a deployment. The guard (and moving the work into `main()`) removed the side effect.
- **`json.py`.** A new engineer saved an experiment as `json.py` next to a script that began with `import json`. The script failed with `AttributeError: module 'json' has no attribute 'loads'`. The shadowing took an hour to find, because the traceback pointed at a perfectly correct line.
- **Local time in the logs.** A job wrote timestamps with naive `datetime.now()` on servers in different zones, and the incident timeline merged events several hours apart. Switching to `datetime.now(timezone.utc)` and ISO 8601 output made logs from all machines sortable.
- **The shared state function.** A counting helper updated a global `total` and was called from two code paths, one of which reset it. Reports were occasionally wrong by a few hundred. Passing the running total in and returning the new one (no globals) made the behaviour obvious and testable.

## 7. Technical demonstration

Outputs were recorded with CPython 3.13 (Windows, with the same Python code that runs on Ubuntu). Run the examples as files in an empty folder or in the in-browser Python, except where the text says a second file or a terminal is needed.

### 7.1 Parameters, defaults, keywords, return values

```python
def classify(value, warn, crit):
    """Return 'OK', 'WARNING' or 'CRITICAL' for a value where higher is worse."""
    if value >= crit:
        return "CRITICAL"
    if value >= warn:
        return "WARNING"
    return "OK"

print(classify(85, 80, 90), classify(value=95, warn=80, crit=90), classify(5, crit=9, warn=7))

def disk_status(pct, warn=80, crit=90):
    return classify(pct, warn, crit)
print(disk_status(85), disk_status(85, crit=84))

try:
    classify(1, 2)
except TypeError as e:
    print("TypeError:", e)

def no_return(x):
    x + 1
print(no_return(1))

def min_max(values):
    return min(values), max(values)
lo, hi = min_max([3, 9, 4])
print(lo, hi, min_max([3, 9, 4]))
print(classify.__name__, "|", classify.__doc__)
```

```text
WARNING CRITICAL OK
WARNING CRITICAL
TypeError: classify() missing 1 required positional argument: 'crit'
None
3 9 (3, 9)
classify | Return 'OK', 'WARNING' or 'CRITICAL' for a value where higher is worse.
```

`disk_status(85, crit=84)` overrides only `crit` and gets CRITICAL. `no_return` computed `x + 1` and threw it away, so the caller received `None`. `min_max` returned one tuple that the caller unpacked into two names.

### 7.2 `*args`, `**kwargs`, type hints and scope

```python
def total_size(*paths, unit="MB"):
    return f"{len(paths)} paths in {unit}"
print(total_size("a", "b", unit="GB"), "|", total_size())

def show(**opts):
    return sorted(opts.items())
print(show(a=1, b=2))
args = (85, 80, 90)
kw = {"warn": 80, "crit": 90}
print(classify(*args), classify(95, **kw))

def percent_used(used: int, total: int) -> float:
    """Return used/total as a percentage; 0.0 when total is 0."""
    return used / total * 100 if total else 0.0
print(percent_used(41, 100), percent_used(1, 0))
print(percent_used.__annotations__)
try:
    percent_used("a", "b")
except TypeError as e:
    print("TypeError:", e)

x = "global"
def read():
    return x
def shadow():
    x = "local"
    return x
def broken():
    x = x + "!"
    return x
def use_global():
    global x
    x = "changed"
print(read(), shadow(), x)
try:
    broken()
except UnboundLocalError as e:
    print("UnboundLocalError:", e)
use_global()
print(x)

def append_to(items, item):
    items.append(item)          # changes the caller's list
def rebind(items):
    items = items + ["z"]       # makes a new list; the caller's is untouched
    return items
orig = ["a"]
append_to(orig, "b")
print(orig, rebind(orig), orig)
```

```text
2 paths in GB | 0 paths in MB
[('a', 1), ('b', 2)]
WARNING CRITICAL
41.0 0.0
{'used': <class 'int'>, 'total': <class 'int'>, 'return': <class 'float'>}
TypeError: unsupported operand type(s) for /: 'str' and 'str'
global local global
UnboundLocalError: cannot access local variable 'x' where it is not associated with a value
changed
['a', 'b'] ['a', 'b', 'z'] ['a', 'b']
```

The type hints did not stop `percent_used("a", "b")`; the failure came from inside the division. `shadow()` created its own local `x` and left the global alone. `broken()` assigns `x`, so Python made `x` local for the whole function, and reading it on the right-hand side failed. `use_global()` changed the module-level `x` through `global`, which is what you should rarely do.

### 7.3 A module and the `__main__` guard

Create `checks.py`:

```python
"""Tiny checks module."""
print("checks.py is being executed, __name__ =", __name__)

def classify(value, warn, crit):
    """Return OK/WARNING/CRITICAL."""
    return "CRITICAL" if value >= crit else "WARNING" if value >= warn else "OK"

def main():
    print(classify(85, 80, 90))

if __name__ == "__main__":
    main()
```

and `use1.py` next to it:

```python
import checks
import checks as c2
from checks import classify
print(checks.classify(95, 80, 90), classify(10, 80, 90), c2 is checks)
import sys
print("checks" in sys.modules)
```

```bash
python3 checks.py
python3 use1.py
```

```text
checks.py is being executed, __name__ = __main__
WARNING
checks.py is being executed, __name__ = checks
CRITICAL OK True
True
```

Run directly, `__name__` is `__main__` and `main()` runs. Imported three times in `use1.py`, the file executed **once** (one "being executed" line), and all three names refer to the same module object (`c2 is checks` is `True`). The imported run did not call `main()`, so there is no `WARNING` line: that is the guard working. The `print` at the top of `checks.py` is a deliberate bad example of module-level side effects.

### 7.4 A package

```bash
mkdir brewops
echo '"""brewops package."""' > brewops/__init__.py
cp checks.py brewops/checks.py
```

```python
from brewops import checks
from brewops.checks import classify
print(classify(81, 80, 90))
```

```text
checks.py is being executed, __name__ = brewops.checks
WARNING
```

The module's name is now `brewops.checks`, the dotted path to the file; the program ran from the folder that contains `brewops/`, which is on `sys.path`.

### 7.5 Shadowing a standard-library module

In a folder where you have saved a file `json.py` containing `print("I am a local file")`:

```bash
python3 -c "import json; print(json.__file__)"
```

```text
I am a local file
/home/you/work/json.py
```

(Recorded on Windows with a Windows path.) The real `json` was never loaded. `python3 -I -c "import json"` (isolated mode: ignore the current directory and environment) imported the real one. Delete or rename your `json.py`, and also remove its `__pycache__` entry if Python complains. Section 9 lists the symptom.

### 7.6 Refactoring: logic into a pure function

Before (one block, reading the environment, printing and judging in one place):

```python
import os, shutil, sys
usage = shutil.disk_usage("/")
pct = usage.used / usage.total * 100
warn = float(os.environ.get("DISK_WARN", "80"))
if pct >= warn:
    print(f"WARNING - disk / {pct:.0f}%")
    sys.exit(1)
print(f"OK - disk / {pct:.0f}%")
```

After (logic in functions that take values and return values; the script is the thin edge):

```python
import os
import shutil
import sys

def disk_percent(mount: str) -> float:
    """Percentage of the filesystem at mount that is used."""
    usage = shutil.disk_usage(mount)
    return usage.used / usage.total * 100

def judge(pct: float, warn: float) -> tuple[int, str]:
    """Return (exit_code, label) for a usage percentage."""
    return (1, "WARNING") if pct >= warn else (0, "OK")

def main() -> int:
    pct = disk_percent("/")
    code, label = judge(pct, float(os.environ.get("DISK_WARN", "80")))
    print(f"{label} - disk / {pct:.0f}%")
    return code

if __name__ == "__main__":
    sys.exit(main())
```

`judge` is pure: `judge(80, 80) == (1, "WARNING")` and `judge(79.9, 80) == (0, "OK")` can be checked without a disk, and a three-line test file could assert both:

```python
from checks import classify          # or wherever the function lives
assert classify(80, 80, 90) == "WARNING"
assert classify(79.9, 80, 90) == "OK"
print("ok")
```

```text
ok
```

(Run against the `classify` of section 7.3.) The test calls the function with chosen numbers; testing the pre-refactoring script would have meant filling a real disk.

### 7.7 A tour of the standard library

```python
import json, platform, shutil, socket, sys, time
from datetime import date, datetime, timedelta, timezone
from pathlib import Path
from zoneinfo import ZoneInfo      # Windows: python -m pip install tzdata

now = datetime(2026, 11, 13, 9, 30, tzinfo=timezone.utc)
print(now.isoformat(), now + timedelta(hours=36), (now - timedelta(days=7)).date())
local = now.astimezone(ZoneInfo("Asia/Kolkata"))
print(local.isoformat(), local.strftime("%d %b %Y %H:%M %Z"))
print(datetime.strptime("10/Nov/2026:13:18:07 +0000", "%d/%b/%Y:%H:%M:%S %z").isoformat())
print(datetime.fromisoformat("2026-11-10T13:18:07+00:00") - datetime.fromisoformat("2026-11-10T09:00:00+00:00"))
print((date(2026, 11, 13) - date(2026, 10, 1)).days)
london = datetime(2026, 7, 1, 12, 0, tzinfo=ZoneInfo("Europe/London"))
print(london.utcoffset(), london.astimezone(timezone.utc).hour)

print(platform.system(), sys.version_info[:2] >= (3, 12), socket.getservbyname("https"))
data = {"host": "web-prod-01", "ports": [80, 443], "ok": True, "note": None}
text = json.dumps(data)
print(text, json.loads(text) == data)
print(json.dumps(data, indent=2, sort_keys=True))

p = Path("logs") / "orders-api" / "app.log"
print(p, p.name, p.suffix, p.stem, p.parent, p.parts)
print(shutil.which("python3"), shutil.disk_usage(".").total > 0)
t0 = time.monotonic()
time.sleep(0.05)
print(0.04 < time.monotonic() - t0 < 0.5)
```

```text
2026-11-13T09:30:00+00:00 2026-11-14 21:30:00+00:00 2026-11-06
2026-11-13T15:00:00+05:30 13 Nov 2026 15:00 IST
2026-11-10T13:18:07+00:00
4:18:07
43
1:00:00 11
Linux True 443
{"host": "web-prod-01", "ports": [80, 443], "ok": true, "note": null} True
{
  "host": "web-prod-01",
  "note": null,
  "ok": true,
  "ports": [
    80,
    443
  ]
}
logs/orders-api/app.log app.log .log app logs/orders-api ('logs', 'orders-api', 'app.log')
/usr/bin/python3 True
True
```

Check the arithmetic: 09:30 UTC plus 5 h 30 min is 15:00 in India (no daylight saving there); plus 36 hours from 09:30 on the 13th is 21:30 on the 14th; 13:18:07 minus 09:00:00 is 4:18:07; 1 October to 13 November is 30 + 13 = 43 days; London on 1 July is on British Summer Time, UTC+1, so noon in London is 11:00 UTC. The recorded run used Windows, so lines with the platform name and `which` show `Windows` and a Windows path there; the text block above shows what Ubuntu prints for the system-dependent values (`Linux`, `/usr/bin/python3`, and `/`-separated paths, which were verified with `PurePosixPath`). `json.dumps` writes Python's `True`, `None` as JSON's `true`, `null`.

## 8. Hands-on lab

The full lab is in [`../labs/LAB05_Turn_The_Checker_Into_A_Reusable_Module/README.md`](../labs/LAB05_Turn_The_Checker_Into_A_Reusable_Module/README.md). Summary:

- **Objective:** refactor the LAB03 checker (provided as one script, `check_host_lab03.py`) into a `checks.py` module with one documented function per check, a thin `check_host.py`, and a second script `check_ports.py` that imports the same module to test TCP ports from a targets file.
- **Environment and cost:** ubu1 or WSL2 (tier `local`); free; about 60 minutes.
- **You will:** write `classify`, `check_disk`, `check_load`, `check_tcp` and `summarise`, each returning a `(status, message)` pair, with type hints and docstrings; write `main()` and the `__main__` guard in both scripts; and prove that importing the module prints nothing.
- **Validation:** `check.sh` imports every file and requires no output, runs plain assertions against your functions, checks that both scripts import `checks` and have a guard, runs `check_host.py`, and runs `check_ports.py` against a local listening port and a closed one.

**Browser practice:** the in-browser Python on this page can run the function exercises; modules across several files need a terminal.

## 9. Common mistakes and troubleshooting

| Symptom | Cause | Fix |
|---|---|---|
| The function returns `None` | Missing `return` (result computed and dropped) | `return` the value; check by `print(type(result))` |
| `TypeError: f() missing 1 required positional argument` | Wrong number of arguments | Match the signature; use keywords; add a default if optional |
| `UnboundLocalError: cannot access local variable` | Function both reads and assigns a name | Use another variable name, or pass the value in as a parameter |
| A function remembers data between calls | Mutable default (`items=[]`) | `items=None`, then `if items is None: items = []` |
| Importing the module prints output or starts the program | Top-level code with no `__main__` guard | Move it into `main()` and guard the call |
| `AttributeError: module 'json' has no attribute 'loads'` (or `random`, `platform`, `socket`...) | A file of yours with the same name shadows the library | Rename your file; delete its `__pycache__`; `python3 -c "import json; print(json.__file__)"` shows which one loaded |
| `ModuleNotFoundError: No module named 'checks'` | Running from another folder, or file in another directory | Run from the folder containing it, or fix `sys.path`/package layout (C05-L17) |
| `ImportError: cannot import name 'x' from 'checks'` | Name misspelled, or circular import | Check the spelling; avoid two modules importing each other |
| `ZoneInfoNotFoundError: 'No time zone found with key ...'` | No time-zone database (Windows, minimal containers) | `python -m pip install tzdata` |
| `TypeError: can't subtract offset-naive and offset-aware datetimes` | Mixing naive and aware datetimes | Use aware UTC everywhere: `datetime.now(timezone.utc)` |
| Edited module, but the running program behaves as before | The program imported it earlier; the old object is cached | Restart the program |
| Type hint violated but nothing complained | Hints are not enforced at runtime | Use a type checker (C05-L17) or tests |

## 10. Best practices

- One job per function, named for what it returns; a docstring on every function of a module.
- Pass data in as parameters and return results; avoid globals, `global`, and printing inside logic.
- Use keyword arguments for anything not obvious at the call site; avoid `**kwargs` unless forwarding.
- Add type hints to function signatures.
- Never use a mutable default argument.
- Library modules have no side effects on import; scripts have `main()` and the `__main__` guard.
- Imports at the top, in groups (standard library, third party, your own); prefer `import module` or explicit `from module import name`; never `import *`.
- Never name a file after a standard-library module.
- Reach for the standard library first; read `help()` and the official reference before writing helper code.
- Use aware UTC datetimes and ISO 8601 text; convert to local time only for display.

## 11. Knowledge check

1. What does a function return if it has no `return` statement, and what kind of bug does that cause?
2. Predict the output: `def f(a, b=2, *args, c=0): return (a, b, args, c)` and the calls `f(1)`, `f(1, 5, 6, 7)`, `f(1, c=9)`.
3. A function has the line `count = count + 1` where `count` is a module-level variable and the function never declares it global. What happens when it runs, and what is the better design?
4. Explain what the `if __name__ == "__main__":` guard does, and what goes wrong without it when another script imports your file.
5. You saved a helper as `socket.py` and now your script says `AttributeError: module 'socket' has no attribute 'create_connection'`. Explain the cause and the fix.
6. Which of these is a pure function and why? (a) `def double(x): return x * 2`, (b) `def log(msg): print(msg)`, (c) `def now_str(): return datetime.now().isoformat()`.
7. Write `parse_ts(text)` that converts `"10/Nov/2026:13:18:07 +0000"` into an aware `datetime` and returns the hour in UTC.
8. Convert the aware datetime `2026-11-13T09:30:00+00:00` to Asia/Kolkata time. What is the result, and what do you install on Windows to make `ZoneInfo` work?
9. Scenario: a colleague's `check_disk(mount)` function prints the result and calls `sys.exit(2)` when the disk is critical. You want to call it for five mounts and report them in one line. What is the problem and how would you restructure the code?

## 12. Practical assignment

**Task: a small, tested library for backup-age checks.** Brewbase's nightly backup writes `backup-YYYYMMDD.tar.gz` files into a directory. Write a module `backup_checks.py` and a script `check_backup_age.py`:

1. `backup_date(filename: str) -> date | None` returns the date encoded in a name like `backup-20261112.tar.gz`, or `None` when the name does not match that pattern (use `str` methods or slicing; regular expressions arrive in C05-L07).
2. `age_in_days(d: date, today: date) -> int` returns the whole days between the two dates.
3. `newest_age(names: list[str], today: date) -> int | None` returns the age of the newest valid backup in `names`, or `None` if there is none.
4. `judge(age: int | None, warn_days: int = 2, crit_days: int = 4) -> tuple[int, str]` returns `(0, "OK")`, `(1, "WARNING")` or `(2, "CRITICAL")`; `None` is CRITICAL.
5. All four functions have type hints and docstrings, are pure (`today` is a parameter, never read inside), and the module has no code that runs on import.
6. `check_backup_age.py DIRECTORY` lists the files with `os.listdir`, uses `date.today()`, prints one line (`WARNING - newest backup is 3 days old`) and exits with the code. It has `main()` and the `__main__` guard. Exit 3 with a message if the directory does not exist.

**Acceptance criteria:** a test script `test_backup_checks.py` that imports your module and asserts at least these cases passes: `backup_date("backup-20261112.tar.gz") == date(2026, 11, 12)`; `backup_date("notes.txt") is None`; `newest_age(["backup-20261110.tar.gz", "backup-20261112.tar.gz", "x"], date(2026, 11, 13)) == 1`; `judge(2) == (1, "WARNING")` and `judge(1) == (0, "OK")`; `judge(None)[0] == 2`; `judge(4) == (2, "CRITICAL")`. `python3 -c "import backup_checks"` prints nothing. The script exits 0, 1, 2 and 3 in the four situations (fresh backup, 3-day-old, none or 5-day-old, missing directory).

Hints: [`../exercises/L05_hints.md`](../exercises/L05_hints.md) · Reference solution: [`../exercises/L05_solution.md`](../exercises/L05_solution.md) · Knowledge-check answers: [`../exercises/L05_answers.md`](../exercises/L05_answers.md)

## 13. Lesson summary

- A function is a named block with parameters and a `return` value; no `return` means `None`. Use keyword arguments for clarity and defaults for optional parameters; never a mutable default.
- Good functions do one job, take inputs as parameters, return results, carry a docstring and type hints, and avoid globals. Pure functions are the easiest to test.
- Assigning inside a function creates a local variable; mixing read and assign of one name gives `UnboundLocalError`. Hidden shared state is a design smell.
- A module is a `.py` file; `import module` runs it once and caches it. Packages are folders of modules with `__init__.py`. Never shadow a standard-library module name.
- The `if __name__ == "__main__":` guard lets a file be both a script and a library. Put logic in `main()`; keep imports free of side effects.
- The standard library covers dates (`datetime`, `zoneinfo`), paths (`pathlib`), JSON, platform data, sockets, `shutil` and `time`. Use aware UTC datetimes; `zoneinfo` needs `tzdata` on Windows.
- Structure: logic in a library module of pure functions; scripts are thin edges that read input, print and exit.

## 14. Further learning

Optional. This lesson is complete without these.

- [The Python Tutorial (official)](https://docs.python.org/3/tutorial/) (Python Software Foundation): section 4.8 on defining functions, section 6 on modules and the "Brief Tour of the Standard Library" sections.
- [Automate the Boring Stuff with Python](https://automatetheboringstuff.com/) (Al Sweigart): the "Functions" chapter explains parameters, return values and scope for beginners.
- [Learn X in Y Minutes (YAML, JSON, Bash, Python, Go, HCL and more)](https://learnxinyminutes.com/) (Community): a one-page tour of Python syntax, handy for quick lookup of the forms used here.
