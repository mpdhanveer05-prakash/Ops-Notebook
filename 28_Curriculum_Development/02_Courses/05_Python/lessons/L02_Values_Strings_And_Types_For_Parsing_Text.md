---
id: C05-L02
course: C05
module: C05-M1
title: Values, strings and types for parsing text
level: foundation
type: hands-on
estimated_minutes: 120
prerequisites: [C05-L01]
environment: local
cost: "Free"
tools: ["ubu1: Ubuntu Server 24.04 LTS, or WSL2 Ubuntu 24.04", "CPython 3.12 or newer (examples recorded with 3.13)", "In-browser Python on the course website"]
diagrams: []
labs: [C05-LAB02]
browser: {runtime: python, mode: full}
deprecations: []
status: draft
last_reviewed: 2026-11-12
validated_on: null
---

# Values, strings and types for parsing text

## 1. Lesson introduction

Almost everything an operations script reads arrives as **text**: a line from an NGINX access log, the output of `df`, an environment variable, a command-line argument. Almost everything it needs to decide is about **numbers** or **categories**: is the status code 500 or above, is the response bigger than a megabyte, is this the orders-api service. Between the two sits a step that beginners skip and production scripts get wrong: turning text into values of the right type, and back into readable text for people.

Here is a line from the access log of the NGINX reverse proxy in front of Brewbase:

```text
203.0.113.7 - - [10/Nov/2026:08:15:02 +0000] "GET /api/menu HTTP/1.1" 200 1843 "-" "curl/8.5.0" 0.012
```

A person sees "a successful GET of the menu, 1.8 KB, 12 milliseconds". A script sees 103 characters. To compare the status with 500 or add up bytes, it must cut the line into fields and convert `"200"` into the number `200`.

**The problem this lesson solves:** you will learn Python's basic value types, how to convert between them explicitly, how to cut fields out of a line with string methods and slicing, how to print aligned, readable reports with f-strings, and how a script receives its settings from environment variables and command-line arguments. That is enough to parse every field of the line above, which is the lab.

## 2. Prerequisites

- You can run Python in the REPL, from a file and as an executable script, and read a traceback (C05-L01).
- You recognise the parts of an NGINX access-log line (client address, request, status, size, user agent). If not, the line above is explained field by field in section 7.3.
- A terminal with Python 3.12+ (ubu1 or WSL2), or this lesson's in-browser Python.

## 3. Learning objectives

By the end of this lesson you will be able to:

1. Use numbers, strings, booleans and None correctly, converting between types explicitly.
2. Extract fields from a log line using string methods and slicing.
3. Format readable output with f-strings, including padding and number formatting.
4. Read configuration from environment variables and command-line arguments with defaults.

## 4. Conceptual explanation

### 4.1 Values, variables and names

A **value** is a piece of data: the number `200`, the text `"GET"`. Every value has a **type**, which decides what you can do with it: you can add numbers and you can uppercase text, not the other way round.

A **variable** is a **name** that refers to a value. The assignment `status = 200` creates the name `status` and makes it refer to the value `200`. Later `status = "OK"` makes the same name refer to a different value of a different type. That is **dynamic typing**: names do not have types, values do. Bash also lets a variable hold anything, but in Bash everything is a string; in Python `200` and `"200"` are genuinely different things.

Names are case-sensitive, may contain letters, digits and underscores, and may not start with a digit. The convention (from the style guide PEP 8) is lowercase with underscores: `bytes_sent`, `client_ip`. Names in capitals, like `DEFAULT_WARN = 80`, signal "a constant: do not change this".

Two built-in functions tell you about a value: `type(value)` returns its type, and `isinstance(value, int)` answers "is this value an int (or a subtype of int)?". Use `isinstance` in code; use `type` when exploring in the REPL.

### 4.2 The basic types

| Type | Examples | Used for |
|---|---|---|
| `int` | `200`, `-1`, `1_000_000` | counts, status codes, byte sizes, ports. No size limit |
| `float` | `0.012`, `3.5`, `1e6` | measurements with fractions: latency, load average, percentages |
| `str` | `"GET"`, `'orders-api'`, `""` | text: hostnames, paths, log lines |
| `bool` | `True`, `False` | results of comparisons and checks |
| `NoneType` | `None` | "no value": a missing field, a function that returns nothing |

Some facts that matter in operations scripts:

- **Integer division and floats.** `7 / 2` is `3.5` (always a float); `7 // 2` is `3`. Floats are binary approximations: `0.1 + 0.2` prints `0.30000000000000004`. Never compare floats for exact equality; round or compare with a tolerance. For money, use integers in cents or the `decimal` module.
- **`round` uses banker's rounding** for exact halves: `round(2.5)` is `2`, `round(3.5)` is `4`. For display, use formatting (section 4.6) instead.
- **`bool` is a kind of `int`**: `True == 1` and `isinstance(True, int)` is `True`. This rarely matters, but explains odd results such as `sum([True, True, False]) == 2` (a handy way to count matches).
- **`None` is not zero or empty text.** It means "nothing here". Test for it with `is None`, not `== None`.

### 4.3 Converting types explicitly

Text from the outside world must be converted before you compute with it. Python **never converts silently between text and numbers**:

```python
int("42") + 1        # 43
"42" + 1             # TypeError: can only concatenate str (not "int") to str
str(200) + " OK"     # '200 OK'
float("0.012")       # 0.012
int("4.2")           # ValueError: invalid literal for int() with base 10: '4.2'
int(float("4.2"))    # 4 (truncates toward zero)
```

Compare that with Bash, where `$(( "42" + 1 ))` quietly works and `[[ 10 > 9 ]]` quietly compares as text and says false. Python's strictness is a feature: a field that should be a number but is not (`"-"` for the size of some NGINX responses) fails loudly at the conversion, where you can handle it, rather than producing a wrong total later.

Conversions you will use constantly: `int(text)`, `float(text)`, `str(value)`, `bool(value)` (section 4.4 of C05-L03 explains truthiness), and `int(text, 16)` for hexadecimal.

### 4.4 Strings and their methods

A **string** (`str`) is an immutable sequence of characters. **Immutable** means a string never changes: every method returns a *new* string, and you must keep the result (`line = line.strip()`, not just `line.strip()`).

Quotes: `"..."` and `'...'` are identical; use the other kind when the text contains one (`'"GET /api/menu HTTP/1.1"'`). Triple quotes `"""..."""` span lines. A backslash starts an **escape sequence**: `"\n"` newline, `"\t"` tab, `"\\"` a backslash. Prefix `r` for a **raw string** where backslashes are literal, `r"\d+"`, which C05-L07 needs for regular expressions.

The methods that do most of the parsing work in operations scripts:

| Method | Example | Result |
|---|---|---|
| `split()` | `"200 1843".split()` | `['200', '1843']`: splits on any run of whitespace, drops empty pieces |
| `split(sep)` | `"a,b,,c".split(",")` | `['a', 'b', '', 'c']`: exact separator, keeps empty pieces |
| `split(sep, maxsplit)` | `"k=v=w".split("=", 1)` | `['k', 'v=w']` |
| `partition(sep)` | `"x=1".partition("=")` | `('x', '=', '1')`: always three parts, even if `sep` is missing |
| `strip()`, `lstrip()`, `rstrip()` | `"  api \n".strip()` | `'api'`: removes whitespace (or given characters) at the ends |
| `startswith`, `endswith` | `"/api/menu".startswith("/api")` | `True` (accepts a tuple of options) |
| `lower()`, `upper()` | `"ERROR".lower()` | `'error'`: for case-insensitive comparison |
| `replace(old, new)` | `"GET /a".replace("GET", "POST")` | `'POST /a'` |
| `find`, `index` | `line.index("[")` | position of the first match; `find` returns -1 if absent, `index` raises `ValueError` |
| `in` operator | `"curl" in agent` | `True` if the substring occurs |
| `join` | `",".join(["a", "b"])` | `'a,b'`: the reverse of split |

`split()` with no argument and `split(" ")` differ: the first treats any amount of whitespace as one separator, the second produces empty strings for double spaces. For log fields separated by single spaces either works; for human-formatted output such as `df`, use `split()`.

### 4.5 Indexing and slicing

Strings (and later lists) are **sequences**: each character has a position, its **index**, starting at 0. Negative indexes count from the end: `-1` is the last character.

```python
order = "BB-004211"
order[0]      # 'B'
order[-1]     # '1'
order[3:]     # '004211'   from index 3 to the end
order[:2]     # 'BB'       from the start up to (not including) index 2
order[-6:]    # '004211'   the last six characters
order[::-1]   # '1124004-BB' a step of -1 reverses
```

A **slice** `s[start:stop:step]` takes characters from `start` up to but not including `stop`. Out-of-range slices are forgiving (`"abc"[1:99]` is `'bc'`), whereas out-of-range indexes are not (`"abc"[5]` raises `IndexError`). Combine slicing with `index` to cut out a field between two markers: `line[line.index("[") + 1 : line.index("]")]` is the timestamp.

### 4.6 f-strings: formatting output

An **f-string** is a string literal prefixed with `f` in which expressions in braces are evaluated and inserted: `f"{method} {path} -> {status}"`. After the expression, a colon introduces a **format specification**:

| Spec | Meaning | Example | Output |
|---|---|---|---|
| `:<15` | left-align in 15 characters | `f"{ip:<15}"` | `'203.0.113.7    '` |
| `:>5` | right-align in 5 | `f"{200:>5}"` | `'  200'` |
| `:^8` | centre in 8 | `f"{'GET':^8}"` | `'  GET   '` |
| `:,` | thousands separator | `f"{1843:,}"` | `'1,843'` |
| `:.1f` | fixed, 1 decimal | `f"{12.04:.1f}"` | `'12.0'` |
| `:.1%` | percentage (multiplies by 100) | `f"{0.0347:.1%}"` | `'3.5%'` |
| `:03d` | zero-padded integer | `f"{7:03d}"` | `'007'` |
| `=` | debugging: name and value | `f"{size=}"` | `'size=1843'` |

Specs combine: `f"{bytes_sent:>10,}"` right-aligns a number with separators in ten characters. Alignment is what turns a pile of values into a report a colleague can scan. Older code uses `"%s" % x` or `"{}".format(x)`; f-strings (Python 3.6+) are the modern form and the only one this course uses.

### 4.7 Input from the environment and the command line

Scripts that run under cron, systemd or CI get their settings in two simple ways before you learn proper argument parsing (C05-L15):

- **Environment variables** through `os.environ`, a mapping from names to string values. `os.environ.get("DISK_WARN", "80")` returns the variable's value or the default `"80"` when it is not set. The value is **always a string**: convert it (`int(...)`). `os.environ["X"]` without `.get` raises `KeyError` when `X` is missing, which is right only for truly required settings.
- **Command-line arguments** through `sys.argv`, a list of strings: `sys.argv[0]` is the script path, `sys.argv[1]` the first argument and so on. Check `len(sys.argv)` before using an index, or provide a default.

Defaults make scripts safe to run with no configuration; explicit conversion makes bad configuration fail at the first line rather than deep inside the logic.

### 4.8 Bytes, str and encodings

Files, sockets and subprocess output are, underneath, **bytes**: numbers from 0 to 255. Text (`str`) is a sequence of Unicode characters. An **encoding** maps between the two; **UTF-8** is the standard on Linux and the web. `"Zürich".encode("utf-8")` gives `b'Z\xc3\xbcrich'` (7 bytes for 6 characters, because `ü` needs two bytes), and `.decode("utf-8")` turns the bytes back into text.

You will meet this at three points: opening files (always pass `encoding="utf-8"`, C05-L06), reading command output (`subprocess.run(..., text=True)`, C05-L09), and HTTP bodies (C05-L12). When bytes are not valid in the expected encoding, decoding raises `UnicodeDecodeError`; `errors="replace"` substitutes `�` instead, which is the right choice for log files that may contain junk.

### 4.9 Type hints as documentation

You may annotate names with their intended type: `status: int = 200`, `def parse(line: str) -> dict:`. These **type hints** are not enforced when the code runs; `status: int = "x"` runs fine. They document intent for readers and editors, and tools such as mypy can check them. This course uses hints on functions from C05-L05 onwards.

### Key terms

- **Type:** the kind of a value (`int`, `float`, `str`, `bool`, `NoneType`).
- **Dynamic typing:** names can refer to values of any type; the value carries the type.
- **Conversion:** turning a value into another type explicitly (`int("42")`).
- **Immutable:** cannot be changed in place; string methods return new strings.
- **Index / slice:** a position in a sequence / a range of positions `[start:stop:step]`.
- **f-string:** `f"..."` literal with `{expression:format_spec}` fields.
- **Environment variable:** a named string inherited from the parent process; `os.environ`.
- **`sys.argv`:** list of the command-line arguments as strings.
- **Encoding:** the mapping between text and bytes; use UTF-8.
- **Type hint:** an annotation of intended type, not enforced at run time.

## 5. Architecture and working principles

### 5.1 The shape of every parsing script

Every text-processing script in this course has the same four stages:

1. **Read** text from somewhere: a file, a command, an environment variable, an argument. It arrives as `str` (or `bytes` to be decoded).
2. **Split** it into fields with string methods (this lesson), regular expressions (C05-L07) or a real parser such as `json` (C05-L10).
3. **Convert** each field to the type you will compute with, handling the values that do not convert (`"-"`, empty strings).
4. **Format** the results for the reader: aligned text for people, JSON for machines.

Keeping these stages separate in your head (and later in separate functions) is what makes a parser debuggable: when the output is wrong, you print the value after each stage and see where it went wrong.

### 5.2 Anatomy of the access-log line

The Brewbase NGINX proxy logs in the **combined** format plus the request time. Splitting the sample line on the double-quote character `"` gives seven pieces, because each of the three quoted fields contributes an opening and a closing quote:

| Piece | Content | Holds |
|---|---|---|
| `parts[0]` | `203.0.113.7 - - [10/Nov/2026:08:15:02 +0000] ` | client IP, identity, user, time |
| `parts[1]` | `GET /api/menu HTTP/1.1` | the request line: method, path, protocol |
| `parts[2]` | ` 200 1843 ` | status, response size in bytes |
| `parts[3]` | `-` | the referer (here none) |
| `parts[4]` | ` ` | the space between referer and user agent |
| `parts[5]` | `curl/8.5.0` | the user agent, which may contain spaces |
| `parts[6]` | ` 0.012` | request time in seconds |

Splitting on `"` first, then on spaces inside each piece, is what keeps a user agent such as `Mozilla/5.0 (Windows NT 10.0; Win64; x64) Firefox/132.0` in one piece. Splitting the whole line on spaces would chop it into five.

### 5.3 Working principles

- **Convert at the boundary.** Turn text into the right type as soon as you have isolated a field, and keep typed values inside the program.
- **Expect non-numbers in numeric fields.** NGINX writes `-` for some sizes; environment variables may be misspelt. Decide what each means (`0`? an error?) on purpose.
- **Cut by structure, not by position.** `line[0:11]` works for one IP address length only. Split on delimiters.
- **Text out for people, typed data inside.** Format only at the end, with f-strings.

## 6. Real-world engineering examples

These are illustrative scenarios of the kind operations teams meet regularly.

- **The bandwidth report that concatenated.** A script summing response sizes from a log printed a total of `18435120...`, a number hundreds of digits long. It used `total = total + size` where `size` was still a string, and `total` started as `""`. Python concatenated text. Converting with `int()` at the boundary would have given a number, and starting `total = 0` would have raised a `TypeError` at the first line instead.
- **Thresholds from the environment.** An alert script read `DISK_WARN` from the environment and compared `usage > os.environ["DISK_WARN"]`. In Python 3 comparing a float with a string raises `TypeError`, so the script crashed at every run and the alert never fired; nobody noticed, because cron mailed the traceback to a mailbox nobody read. `int(os.environ.get("DISK_WARN", "80"))` fixes the comparison and supplies a default.
- **The user agent with spaces.** A quick parser split access-log lines on spaces and took field 8 as the status code. For clients whose user agent contained spaces it worked, by luck, because the agent comes after the status; when the team added `$request_time` and a custom field before the status, every parsed status was wrong. Splitting on quotes first (section 5.2) is robust to that change.
- **Hostnames in different case.** An inventory check said `DB-PROD-01` was missing from monitoring, which listed `db-prod-01`. DNS names are case-insensitive; comparing `name.lower()` fixed it.

## 7. Technical demonstration

All examples run in the REPL (`python3`) or as files on Ubuntu 24.04, and equally in the in-browser Python. Outputs were recorded by running the code with CPython 3.13.

### 7.1 Types and conversions

```python
print(type(42), type(4.2), type("42"), type(True), type(None))
print(isinstance(42, int), isinstance(True, int))
print(int("42") + 1, float("0.012") * 1000, str(200) + " OK")
print(int(float("4.2")), round(2.5), round(3.5), 0.1 + 0.2)
```

```text
<class 'int'> <class 'float'> <class 'str'> <class 'bool'> <class 'NoneType'>
True True
43 12.0 200 OK
4 2 4 0.30000000000000004
```

The failures are just as instructive:

```text
>>> "42" + 1
TypeError: can only concatenate str (not "int") to str
>>> int("4.2")
ValueError: invalid literal for int() with base 10: '4.2'
```

`TypeError` means "this operation does not apply to these types"; `ValueError` means "right type, unacceptable value". C05-L08 shows how to catch them; for now, read them as pointers to the conversion you forgot or the value you did not expect.

### 7.2 String methods in the REPL

```python
print("  orders-api \n".strip(), "ORDERS".lower(), "/api/menu".startswith("/api"))
print("a,b,,c".split(","), "x=1".partition("="), "GET /a".replace("GET", "POST"))
print("BB-004211"[3:], "BB-004211"[-6:], "abc"[::-1])
```

```text
orders-api orders True
['a', 'b', '', 'c'] ('x', '=', '1') POST /a
004211 004211 cba
```

### 7.3 Parsing the access-log line

```python
line = '203.0.113.7 - - [10/Nov/2026:08:15:02 +0000] "GET /api/menu HTTP/1.1" 200 1843 "-" "curl/8.5.0" 0.012'

ip, _, rest = line.partition(" ")       # first field; _ is a "don't care" name
parts = line.split('"')
print(len(parts))
print(parts)
method, path, proto = parts[1].split()  # unpack three pieces into three names
status, size = parts[2].split()
print(method, path, proto, status, size)
ts = line[line.index("[") + 1 : line.index("]")]
print(ts, ts[:11], ts[12:20], ts[-5:])
```

```text
7
['203.0.113.7 - - [10/Nov/2026:08:15:02 +0000] ', 'GET /api/menu HTTP/1.1', ' 200 1843 ', '-', ' ', 'curl/8.5.0', ' 0.012']
GET /api/menu HTTP/1.1 200 1843
10/Nov/2026:08:15:02 +0000 10/Nov/2026 08:15:02 +0000
```

Points to notice:

- `a, b, c = some_list` is **unpacking**: it assigns each piece to a name and raises `ValueError: too many values to unpack` (or `not enough`) if the count differs, which is a useful sanity check on the line's shape. C05-L04 covers it properly.
- `_` is a conventional name for a value you do not need.
- `status` and `size` are still **strings** here. Convert before comparing: `int(status) >= 500`.
- The timestamp is cut out by finding the brackets, not by counting characters.

### 7.4 Converting and formatting a summary line

```python
st = int(status)
b = int(size)
rt = float(parts[6])
print(f"{ip:<15}|{method:^8}|{st:>5}|{b:>10,}|{rt*1000:8.1f} ms|{0.0347:.1%}|{7:03d}")
print(f"{b=}")
```

```text
203.0.113.7    |  GET   |  200|     1,843|    12.0 ms|3.5%|007
b=1843
```

The `|` characters are only there to show the column edges. `rt*1000:8.1f` converts seconds to milliseconds and prints them in eight characters with one decimal. In the lab the summary line has a fixed layout; the check compares it character for character, so field widths matter.

What about a size of `-`? `int("-")` raises `ValueError`. Decide what it means (NGINX writes `-` when no body was sent) and convert explicitly: `size = 0 if size_text == "-" else int(size_text)`. That one-line conditional expression is covered with `if` in C05-L03.

### 7.5 Settings from the environment and the command line

`env.py`:

```python
import os
import sys

warn = int(os.environ.get("DISK_WARN", "80"))
service = sys.argv[1] if len(sys.argv) > 1 else "orders-api"
print(f"service={service} warn={warn}% argv={sys.argv}")
```

```bash
python3 env.py
DISK_WARN=70 python3 env.py menu-api extra
DISK_WARN=seventy python3 env.py
```

```text
service=orders-api warn=80% argv=['env.py']
service=menu-api warn=70% argv=['env.py', 'menu-api', 'extra']
Traceback (most recent call last):
  File "/home/learner/c05/env.py", line 4, in <module>
    warn = int(os.environ.get("DISK_WARN", "80"))
ValueError: invalid literal for int() with base 10: 'seventy'
```

`VAR=value command` sets an environment variable for one command only (C02). The third run fails at the first line, with the bad value in the message: exactly where you want a configuration mistake to show up. Extra arguments are simply ignored here; C05-L15 uses `argparse` to reject them with a usage message.

### 7.6 Bytes and encodings

```python
s = "Zürich"
e = s.encode("utf-8")
print(e, len(s), len(e), e.decode("utf-8"))
print(b"\xff".decode("utf-8", errors="replace"))
e.decode("ascii")
```

```text
b'Z\xc3\xbcrich' 6 7 Zürich
�
UnicodeDecodeError: 'ascii' codec can't decode byte 0xc3 in position 1: ordinal not in range(128)
```

`len` counts characters for `str` and bytes for `bytes`. Decoding UTF-8 bytes with the wrong encoding fails; C05-LAB08 is an incident caused by exactly this. (On Windows, printing `�` or `ü` to a console that uses a legacy code page can itself raise `UnicodeEncodeError`; set `PYTHONUTF8=1` or use Windows Terminal. Linux terminals use UTF-8 and are not affected.)

## 8. Hands-on lab

The full lab is in [`../labs/LAB02_Parse_An_Access_Log_Line_By_Hand/README.md`](../labs/LAB02_Parse_An_Access_Log_Line_By_Hand/README.md). Summary:

- **Objective:** for five NGINX access-log lines in front of Brewbase, extract client IP, method, path, status and bytes with string methods only, and print one fixed-layout summary line each.
- **Environment and cost:** ubu1 or WSL2 (tier `local`); free; about 45 minutes.
- **You will:** run `setup.sh` (creates `~/c05-lab02/lines.txt`), write `parse_line.py` that reads the file named on the command line, converts status and bytes to `int` (a size of `-` means 0) and prints the summary with f-strings.
- **Validation:** `check.sh` compares your five output lines with the expected text exactly, feeds one hidden line, and fails if the script imports `re`.

**Browser practice:** the same exercise runs in this lesson's in-browser Python, with the five lines pre-loaded as a file and the expected output checked automatically.

## 9. Common mistakes and troubleshooting

| Symptom | Cause | Fix |
|---|---|---|
| `TypeError: can only concatenate str (not "int") to str` | Adding a number to text | Convert: `str(n)` for text, `int(s)` for numbers; or use an f-string |
| `TypeError: '>' not supported between instances of 'str' and 'int'` | Comparing a field that is still text | `int(status) >= 500` |
| `ValueError: invalid literal for int() with base 10: '-'` | Non-numeric value in a numeric field | Handle it explicitly: `0 if text == "-" else int(text)` |
| `ValueError: too many values to unpack (expected 3)` | The piece has more fields than names, e.g. a path with a space or an extra field | Print the piece with `repr()`; split differently or use `maxsplit` |
| Total is a huge "number" or text like `12001843` | String concatenation instead of addition | Start numeric totals at `0`; convert fields |
| `line.strip()` "did nothing" | Strings are immutable; the result was discarded | `line = line.strip()` |
| `KeyError: 'DISK_WARN'` | `os.environ["X"]` for an unset variable | `os.environ.get("X", "default")` unless it is truly required |
| `IndexError: list index out of range` on `sys.argv[1]` | No argument given | Check `len(sys.argv)` or provide a default |
| Comparison fails for `"db-prod-01"` vs `"DB-PROD-01 "` | Case or stray whitespace | `.strip().lower()` both sides |
| `UnicodeDecodeError` | Wrong encoding for the bytes | Decode with UTF-8; `errors="replace"` for untrusted logs |

**Debugging approach:** print `repr(value)` and `type(value)` for the field that misbehaves. `repr` shows quotes, spaces and `\n` that `print` hides: `' 200 1843 '` is not `'200 1843'`.

## 10. Best practices

- Convert text to the right type as soon as a field is isolated; keep typed values inside the program.
- Handle placeholder values (`-`, empty) explicitly and deliberately.
- Split on structure (quotes, separators), never on fixed character positions.
- Use f-strings for all output; align columns for people.
- Read settings with `os.environ.get(name, default)` and convert them on the first line.
- Name things for what they mean (`bytes_sent`, not `x`), lowercase with underscores.
- Use `repr()` when debugging text.
- Pass `encoding="utf-8"` whenever you turn bytes into text.

## 11. Knowledge check

1. What does each line print? a) `print(type(3 / 1))` b) `print("5" * 3)` c) `print(int("007") + 1)` d) `print(bool("False"))`
2. Which expression extracts `/api/orders` from `req = "POST /api/orders HTTP/1.1"`? a) `req[5:]` b) `req.split()[1]` c) `req.partition("/")[2]` d) `req.strip("POST ")`
3. Explain the difference between `"a  b".split()` and `"a  b".split(" ")`, and say which you would use for the output of `df -h`.
4. A colleague writes `latency = parts[6]` and later `if latency > 1:`. What error occurs and how should the line be written?
5. Write an f-string that prints `orders-api      12,345 req   3.5% errors` from `name = "orders-api"`, `n = 12345`, `rate = 0.0347`, with the name left-aligned in 15 characters and the count right-aligned in 7.
6. Your script reads `THRESHOLD` from the environment. It must default to 500 milliseconds, and a non-numeric value must stop the script with a clear error. Write the line.
7. Scenario: a parser takes `size = int(parts[2].split()[1])`. It crashes at 03:00 on one line. Name the most likely value of the field and two ways to handle it.
8. Why does `"Zürich".encode("utf-8")` have length 7 while `"Zürich"` has length 6?

## 12. Practical assignment

**Task: parse `df` output into a capacity line.** The weekly report needs one line per filesystem. Given the text of `df -P -B1` (POSIX format, sizes in bytes), write `df_summary.py` that:

1. Runs on a captured sample: save `df -P -B1 > df.txt` on ubu1 and pass the file name as `sys.argv[1]` (default `df.txt`).
2. Skips the header line and processes each other line with string methods only.
3. Prints, per filesystem, `MOUNT  USED/SIZE GiB  PCT` with the mount left-aligned in 20 characters, used and size in GiB with one decimal, and the percentage (computed by you from used and size, not copied from the `Capacity` column) with one decimal.
4. Reads a warning level from `DF_WARN` (default 80) and appends `  <-- WARN` to lines at or above it.

**Acceptance criteria:** works on the provided sample in the hints file and on your own `df.txt`; mounts with spaces are not required; numbers agree with `df -h` within rounding; a non-numeric `DF_WARN` stops the script with a `ValueError` naming the value; no `re` module.

Hints: [`../exercises/L02_hints.md`](../exercises/L02_hints.md) · Reference solution: [`../exercises/L02_solution.md`](../exercises/L02_solution.md) · Knowledge-check answers: [`../exercises/L02_answers.md`](../exercises/L02_answers.md)

## 13. Lesson summary

- Values have types: `int`, `float`, `str`, `bool`, `None`. Names refer to values and can be rebound to any type (dynamic typing).
- Python never converts between text and numbers silently: use `int()`, `float()`, `str()`, and handle values that do not convert.
- String methods (`split`, `partition`, `strip`, `startswith`, `lower`, `replace`, `index`) and slicing (`s[start:stop:step]`) cut fields out of lines; strings are immutable, so keep the result.
- Split structured lines on their delimiters (quotes first for access logs), not on character positions.
- f-strings format output: `{value:<15}`, `{n:>10,}`, `{x:.1f}`, `{rate:.1%}`, `{name=}`.
- `os.environ.get(name, default)` and `sys.argv` give scripts their settings; both are strings.
- Bytes become text through an encoding; use UTF-8, and `errors="replace"` for untrusted logs.
- Type hints document intent and are not enforced at run time.

## 14. Further learning

Optional. This lesson is complete without these.

- [The Python Tutorial (official)](https://docs.python.org/3/tutorial/) (Python Software Foundation): section 3, "An Informal Introduction to Python", and 7.1, "Fancier Output Formatting", go deeper into numbers, strings and format specifications.
- [Learn X in Y Minutes (YAML, JSON, Bash, Python, Go, HCL and more)](https://learnxinyminutes.com/) (Community): the Python page is a one-page syntax tour to keep open while you work.
- [Exercism (Python, Go, Bash and 70+ language tracks)](https://exercism.org/) (Exercism): the Python track's string exercises give extra practice with automatic tests.
