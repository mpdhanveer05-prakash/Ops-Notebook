---
id: C05-L07
course: C05
module: C05-M2
title: Parsing logs with regular expressions
level: beginner
type: hands-on
estimated_minutes: 150
prerequisites: [C05-L06]
environment: local
cost: "Free"
tools: ["ubu1: Ubuntu Server 24.04 LTS, or WSL2 Ubuntu 24.04", "CPython 3.12 or newer (examples recorded with 3.13)", "In-browser Python on the course website", "regex101.com (optional, to experiment with patterns)"]
diagrams: [C05-D03]
labs: [C05-LAB07]
browser: {runtime: python, mode: full}
deprecations: []
status: draft
last_reviewed: 2026-11-13
validated_on: null
---

# Parsing logs with regular expressions

## 1. Lesson introduction

When something goes wrong at 14:02, the first thing an engineer asks is a question about a log: how many requests failed, from which clients, on which URLs, starting when? A web server writes one line per request. A busy service writes millions of them a day. Nobody reads them; you ask questions of them by turning each line into **fields** (the client address, the time, the URL, the status code) and counting.

`grep` and `awk` answer some of these questions in a terminal (C06). Python answers all of them, and the answer is reusable: a script that turns an access log into "top clients, top failing URLs, errors per minute" runs the same way every night, can be tested, and can feed a dashboard or an alert. The tool for finding the fields inside unstructured text is the **regular expression**, a compact pattern language. Python's `re` module runs it.

Logs are also messy. A crash writes half a line. A scanner sends binary garbage to a web port. A deployment changes the format halfway through the file. A parser that assumes every line is perfect stops at the first bad line, on the night it is needed. This lesson teaches both halves: extracting fields with named groups, and surviving the lines that do not fit by counting them instead of crashing.

**The problem this lesson solves:** you will parse the NGINX "combined" access-log format and Brewbase's JSON application log, choose between string methods, regular expressions and `json` for each job, count and rank the results with `Counter`, compute error rates per minute, treat malformed lines as data, and avoid the performance traps of regular expressions. The lab produces a traffic and error report from a 50,000-line access log and a 20,000-line JSON log.

## 2. Prerequisites

- Files and iterating lines, `errors="replace"` (C05-L06); `Counter`, dicts, sorting with keys (C05-L04); functions and modules (C05-L05); `datetime.strptime` (C05-L05).
- Basic regular-expression syntax from the shell tools in C06: character classes, quantifiers, anchors and groups. Section 4.1 refreshes it, so C06 is not required first.
- Python 3.12 or newer.

## 3. Learning objectives

By the end of this lesson you will be able to:

1. Apply the `re` module to extract structured fields from unstructured log lines with named groups.
2. Compare regular expressions with string methods and JSON parsing and choose the simplest that works.
3. Aggregate parsed log data into top-N reports and error-rate figures.
4. Parse structured JSON log lines and mixed-format logs robustly.

## 4. Conceptual explanation

### 4.1 Regular-expression refresher

A **regular expression** (regex) is a pattern that describes a set of strings. Most characters match themselves; a few have special meaning.

| Element | Meaning | Example |
|---|---|---|
| `.` | any one character (except newline) | `a.c` matches `abc` |
| `\d`, `\w`, `\s` | a digit; a letter, digit or `_`; whitespace | `\d\d` matches `42` |
| `\D`, `\W`, `\S` | the opposites: not a digit, not a word character, not whitespace | `\S+` is "a run of non-space characters" |
| `[abc]`, `[a-z]`, `[^"]` | one character from the set; from the range; **not** from the set | `[^"]*` is "anything up to the next quote" |
| `*`, `+`, `?` | zero or more, one or more, zero or one of the previous item | `\d+` is one or more digits |
| `{3}`, `{2,4}` | exactly 3; between 2 and 4 | `\d{3}` is a status code |
| `^`, `$` | start and end of the string (or of each line with `re.MULTILINE`) | `^ERROR` |
| `\b` | a word boundary | `\bGET\b` |
| `( ... )` | a **group**: treat as one unit and capture the matched text | `(\d+)\.(\d+)` |
| `(?P<name> ... )` | a **named group** (section 4.3) | `(?P<status>\d{3})` |
| `a\|b` | alternatives | `GET\|POST` |
| `\.`, `\[`, `\"` | a backslash makes a special character literal | `\.` matches a dot |

Python's `re` flavour is close to the Perl-compatible expressions used by many tools; `grep -P` and regex101 (set to the Python flavour) behave alike, while `grep -E` and `sed -E` use the smaller POSIX "extended" syntax (no `\d`, no named groups, no lazy quantifiers). If you move a pattern between tools, test it in the target tool.

### 4.2 The `re` functions and raw strings

Write patterns as **raw strings**, `r"..."`. In a normal string `"\d"` is an invalid escape (a warning in current Python, an error in future versions) and `"\n"` is a newline; in a raw string the backslash is left alone, so `r"\d+"` reaches the regex engine intact. Habit: every regex literal starts with `r`.

| Function | What it does | Returns |
|---|---|---|
| `re.search(p, s)` | find the pattern **anywhere** in `s` | a match object or `None` |
| `re.match(p, s)` | the pattern must match at the **start** of `s` | match or `None` |
| `re.fullmatch(p, s)` | the pattern must match the **whole** string | match or `None` |
| `re.findall(p, s)` | all non-overlapping matches | a list of strings (or tuples of groups) |
| `re.finditer(p, s)` | the same, one match object at a time | an iterator of matches |
| `re.sub(p, repl, s)` | replace matches | a new string |
| `re.split(p, s)` | split on matches | a list |
| `re.compile(p, flags)` | pre-build the pattern | a compiled pattern object with the same methods |

The mistake to avoid: **`match` is not "contains".** `re.match(r"\d+", "abc 123")` is `None` because `match` only looks at the start; use `search` for "contains" and `fullmatch` for "the whole line has this shape". For parsing log lines, `fullmatch` is usually the right choice: it rejects lines that only partly fit instead of returning half-parsed garbage.

A **match object** `m` has `m.group()` (the whole match), `m.group(1)` or `m["name"]` (one group), `m.groups()` (a tuple of all groups), `m.start()`, `m.end()` and `m.span()` (positions). Always test for `None` before using it: `re.search(...).group()` on a non-matching line raises `AttributeError: 'NoneType' object has no attribute 'group'`.

Useful **flags**: `re.IGNORECASE` (or `(?i)` inside the pattern), `re.MULTILINE` (`^` and `$` match at every line), `re.VERBOSE` (allow whitespace and `#` comments in the pattern, for long ones).

**Compile once.** `re.compile(pattern)` returns a pattern object. The `re` module caches recent patterns, but compiling a long pattern once at module level (`LOG = re.compile(...)`) and calling `LOG.fullmatch(line)` inside the loop is clearer and avoids any repeated work over millions of lines.

### 4.3 Named groups and `groupdict()`

Numbered groups (`m.group(3)`) break as soon as you add a group in front. **Named groups** give each field a name: `(?P<status>\d{3})`. Then `m["status"]` or `m.group("status")` reads it, and `m.groupdict()` returns all named groups as a dictionary: `{'ip': '203.0.113.31', 'status': '503', ...}`. A dictionary of strings is a convenient intermediate form: convert the values you need (`int(rec["status"])`) in one place, and pass the dictionary to the code that counts.

Remember that every captured value is a **string**, even digits. Convert before comparing: `"503" >= "500"` happens to work as text but `"99" > "500"` is `True` as text.

### 4.4 Greedy versus lazy quantifiers

Quantifiers (`*`, `+`, `?`, `{n,m}`) are **greedy** by default: they match as much as possible, then give back characters if the rest of the pattern fails. Adding `?` after the quantifier makes it **lazy**: as little as possible.

On `<b>one</b> and <b>two</b>`, the greedy `<b>.*</b>` matches the entire string (from the first `<b>` to the **last** `</b>`) while the lazy `<b>.*?</b>` matches just `<b>one</b>`. In logs the classic case is quoted fields: for `"a b" "c d"` the greedy `"(.*)"` returns `a b" "c d`, a lazy `"(.*?)"` returns each quoted part, and the most robust, `"([^"]*)"`, says exactly what is meant: "a quote, anything but quotes, a quote". When a negated class is possible (`[^"]*`, `[^\]]*`, `\S+`), prefer it to a lazy dot: it is clearer and cannot run into the backtracking problem of section 4.8.

### 4.5 The NGINX combined log format

NGINX (and Apache) write one line per request. The standard **combined** format is:

```text
$remote_addr - $remote_user [$time_local] "$request" $status $body_bytes_sent "$http_referer" "$http_user_agent"
```

Brewbase's NGINX also appends `$request_time` (seconds, with milliseconds) as the last field, so a line looks like:

```text
203.0.113.31 - - [10/Nov/2026:13:18:07 +0000] "GET /api/orders/1042?x=1 HTTP/1.1" 503 512 "-" "curl/8.5.0" 0.231
```

The fields: client IP; two legacy fields (`-` for identd and for the user when there is no authentication); the time in `day/Mon/year:HH:MM:SS +offset`; the **request line** in quotes (method, path with query string, protocol); the status code; the size of the response body in bytes (`-` when there is none); the referrer and user agent in quotes (each `-` when absent); and the request time. The pattern follows the line piece by piece, using `\S+` for space-free fields, `[^\]]+` for the bracketed time, `[A-Z]+` for the method and `[^"]*` for quoted text. Section 7.2 builds it.

NGINX writes `"-"` as the whole request when the client sent something that is not valid HTTP (a TLS handshake to a plain port, for instance) and logs it with status 400. Such a line has the right overall shape but does not match a pattern that expects a method; decide whether you count it as a parse failure or as its own kind of request, and say which in the report.

### 4.6 Structured logs: JSON lines

A modern application writes **structured logs**: one JSON object per line ("JSON Lines", `.jsonl`). The Brewbase orders-api writes lines such as:

```text
{"ts":"2026-11-10T00:01:13.440Z","level":"ERROR","service":"orders-api","msg":"request failed","method":"GET","path":"/api/inventory","status":503,"latency_ms":220,"order":"BB-263200"}
```

Never parse JSON with a regular expression. `json.loads(line)` returns a dictionary with correct types (`503` is already an `int`), handles nesting and escaping, and raises `json.JSONDecodeError` on damaged input, which you catch per line. Parsing JSON per line (instead of `json.load` on the whole file) is what makes the approach scale and lets one truncated line (the process was killed mid-write) cost one line, not the file.

### 4.7 Choosing the simplest tool

Use the first of these that works:

1. **String methods** (`in`, `startswith`, `split`, `partition`, `strip`) when the shape is trivial: "lines containing `ERROR`", "the second whitespace-separated word". They are the easiest to read and the fastest.
2. **`json.loads`** (or another real parser) for JSON, and for CSV the `csv` module, for key=value pairs sometimes `shlex`: formats with a real grammar deserve the real parser, not a pattern.
3. **A regular expression** when the text has a repeating shape with variable parts and mixed delimiters, like the access log, where `split()` fails because the request line and user agent contain spaces inside quotes.

A regular expression you cannot read in a month is a liability. Keep it as short as the job allows, use named groups, split long ones with `re.VERBOSE` and comments, and put at least a few real sample lines in a test (C05-L16).

### 4.8 Performance and catastrophic backtracking

For ordinary log patterns, Python processes tens or hundreds of thousands of lines per second. Three rules keep it that way: compile once; anchor with `fullmatch`/`match` where you can, so a non-matching line fails fast; and avoid **nested quantifiers over the same characters**.

The engine is a **backtracking** matcher: when a path fails it goes back and tries alternatives. A pattern such as `^(a+)+$` has exponentially many ways to split a string of `a` characters, so on `"aaaa...ab"` (which cannot match) the engine tries them all. Section 7.7 times it: each two extra characters multiply the time. This is called **catastrophic backtracking** and it is a real denial-of-service risk (**ReDoS**) when the input comes from users. Prevention: no `(x+)+`, `(x*)*` or `(a|a)*` shapes; prefer specific classes (`[^"]*`) to `.*` in the middle of a pattern; and test patterns against a long non-matching line of the kind the log may contain.

### Key terms

- **Regular expression (regex):** a pattern language for matching text.
- **Raw string (`r"..."`):** a string in which backslashes are literal; the form for regex patterns.
- **Match object:** the result of a successful match; holds the groups and positions.
- **Named group:** `(?P<name>...)`, read back as `m["name"]` or in `groupdict()`.
- **Greedy / lazy:** match as much as possible / as little as possible.
- **Combined log format:** the standard NGINX/Apache access-log layout.
- **JSON Lines:** one JSON object per line.
- **Malformed line:** a line that does not fit the expected format; counted and skipped, not fatal.
- **Top-N report:** the N most frequent items, here from a `Counter`.
- **Catastrophic backtracking:** exponential matching time caused by nested quantifiers.

## 5. Architecture and working principles

### 5.1 From raw line to report

```mermaid
%% C05-D03 From raw log line to report (parse, aggregate, render)
%% Used in: C05-L07. Alt text: A log file is read one line at a time; each line goes to a parser that either returns a dictionary of fields or None; None lines are counted as malformed and skipped; valid records update counters (top IPs, status codes, 5xx paths, requests and errors per minute); when the file ends the counters are turned into a report with top-N lists and an error rate, and the malformed count is printed beside it.
flowchart LR
    F["Log file<br/>access.log / orders-api.jsonl"] -->|"for line in f<br/>(one line in memory)"| L["raw line (str)"]
    L --> P{"parse(line)<br/>re.fullmatch or json.loads"}
    P -->|"matches: dict of fields<br/>{ip, time, path, status ...}"| V["validate and convert<br/>int(status), parse time,<br/>normalise path /orders/42 -> /orders/{id}"]
    P -->|"no match / bad JSON: None"| M["malformed += 1<br/>(keep a sample, never crash)"]
    V --> A["aggregate<br/>Counter: ips, statuses, 5xx paths<br/>per-minute requests and errors"]
    M --> A
    A -->|"end of file"| R["render report<br/>top-N lists, error rate = errors / requests,<br/>worst minute, malformed count"]
    R --> O["stdout summary<br/>and JSON file"]
```

*Figure C05-D03: the three stages of every log report: parse, aggregate, render.*

1. The file is read **one line at a time** (C05-L06), so memory use does not depend on file size.
2. A **parser function** takes one line and returns either a dictionary of fields or `None`. This is the only place that knows the log format.
3. A line that parses is **validated and converted**: text to numbers, the timestamp to a `datetime` (or just the minute), and URLs **normalised** so `/api/orders/1042` and `/api/orders/87` count as one endpoint, `/api/orders/{id}`.
4. A line that does not parse increments a **malformed** counter (and optionally keeps a few samples for the report) and the loop carries on.
5. **Aggregation** updates small summaries (`Counter` objects, per-minute counts) instead of storing records.
6. At end of file, **rendering** turns the summaries into the report: the top N entries, error rates, the worst minute, and the malformed count next to the numbers, so a reader can judge how complete the report is.

*Alt text: A log file is read one line at a time; each line goes to a parser that either returns a dictionary of fields or None; None lines are counted as malformed and skipped; valid records update counters (top IPs, status codes, 5xx paths, requests and errors per minute); when the file ends the counters are turned into a report with top-N lists and an error rate, and the malformed count is printed beside it.*

### 5.2 Why separate parse, aggregate and render

Each stage has one job and can be tested alone. `parse(line)` is a pure function (C05-L05): you test it with a handful of sample lines, good and bad, without any file. Aggregation takes records, so a test can feed it three hand-made dictionaries. Rendering takes the summary, so you can change the output format (text, JSON, CSV) without touching the parser. When the log format changes, one function changes.

### 5.3 Error rate and what it needs

The **error rate** for a period is `errors / requests`. Two decisions make it meaningful. First, define "error": for HTTP, the 5xx status codes (server errors) are the standard choice; 4xx are mostly client mistakes (a 404 for a missing page, a 401 for a wrong password) and would drown the signal. Second, avoid tiny denominators: one failed request out of one in a quiet minute is a 100 % error rate and means nothing, so reports often ignore periods with fewer than a threshold number of requests (the lab uses 20). Always print the counts beside the percentage (`8/35 = 22.9 %`).

### 5.4 Working principles

- A parser function returns a record or `None`; the caller counts the `None` results.
- `fullmatch` and a compiled, named-group pattern; raw strings.
- Choose the simplest tool: string methods, then a real parser (JSON), then regex.
- Never let one bad line stop the run; always report how many were skipped and keep a sample.
- Normalise before counting (IDs in URLs, case of methods, query strings).
- Aggregate while streaming; do not keep all records in memory.
- Make rankings deterministic: sort with `(-count, key)`.
- Test the pattern against sample lines of every kind, including awkward and hostile ones.

## 6. Real-world engineering examples

These are illustrative scenarios of the kind operations teams meet regularly.

- **The 502 spike nobody saw.** Alerts looked at the overall error rate, which stayed under 1 % because most traffic was static files. A per-endpoint report built from the access log showed that one URL, `/api/orders`, was failing for 30 % of its requests for twenty minutes. Normalising paths and counting 5xx per path made the pattern visible.
- **The parser that died on line 998.** A report script assumed every line matched. A scanner had sent a binary probe to the web port, producing a line the regex did not match, and `m.groupdict()` raised `AttributeError` on `None`. The nightly report stopped, and nobody noticed for a week. Counting unmatched lines (and failing only when more than 1 % are bad) turned a silent outage into a reported number.
- **ReDoS in the log viewer.** A log-search feature used a user-supplied regex with a pattern of the shape `(\w+\s?)+$` to highlight lines. One long line with a trailing odd character pinned a CPU core for minutes. Replacing the pattern with `[\w\s]+$` and limiting line length removed the problem.
- **Two formats in one file.** After a library upgrade, an application began writing JSON lines in the same file as its old plain-text lines. The parser handled the old format; the new lines were counted as errors for a day. A dispatching parser (JSON when the line starts with `{`, otherwise the text pattern) handled both.
- **Time zones in the access log.** A team computed "requests per minute" by cutting the first 17 characters of the time field, which silently ignored the `+0200` offset; servers in two zones merged into the wrong minutes. Parsing with `strptime("%z")` and converting to UTC fixed it.

## 7. Technical demonstration

Outputs were recorded with CPython 3.13 on the lab data generated by `C05-LAB07/setup.sh` (`access.log` with 50,050 lines and `orders-api.jsonl` with 20,000), with UTF-8 mode on. Sections 7.1 to 7.4 and 7.7 use small samples you can type into the REPL or the in-browser Python.

### 7.1 The basic functions

```python
import re
line = '203.0.113.31 - - [10/Nov/2026:13:18:07 +0000] "GET /api/orders/1042?x=1 HTTP/1.1" 503 512 "-" "curl/8.5.0" 0.231'
print(re.search(r"\d+\.\d+\.\d+\.\d+", line).group())
print(re.match(r"\d+", line).group(), re.match(r"GET", line))
print(re.fullmatch(r"\d+", "123"), re.fullmatch(r"\d+", "123x"))
print(re.findall(r"\b\d{3}\b", line))
print([m.group() for m in re.finditer(r"\d+\.\d+", line)])
print(re.search(r"\[(.*?)\]", line).group(1))
print(re.search(r'"(\w+) (\S+) (HTTP/[\d.]+)" (\d{3})', line).groups())
print(len("\n"), len(r"\n"))
```

```text
203.0.113.31
203 None
<re.Match object; span=(0, 3), match='123'> None
['203', '113', '503', '512', '231']
['203.0', '113.31', '1.1', '8.5', '0.231']
10/Nov/2026:13:18:07 +0000
('GET', '/api/orders/1042?x=1', 'HTTP/1.1', '503')
1 2
```

`re.match(r"GET", line)` is `None` because `GET` is not at the start. `\b\d{3}\b` finds every standalone three-digit number, including the `203`, `113` and `231` that are parts of other numbers: a pattern that is too loose gives surprising results, which is why the full parser below describes the whole line. The last line shows a raw string keeping two characters (`\` and `n`) where an ordinary string holds one newline.

### 7.2 A named-group parser for the access log

```python
import re

LOG = re.compile(
    r'(?P<ip>\S+) \S+ \S+ \[(?P<time>[^\]]+)\] '
    r'"(?P<method>[A-Z]+) (?P<path>\S+) (?P<proto>HTTP/[0-9.]+)" '
    r'(?P<status>\d{3}) (?P<size>\d+|-) "(?P<referer>[^"]*)" "(?P<agent>[^"]*)" '
    r'(?P<rt>\d+\.\d+)'
)

def parse(line):
    """Return a dict of fields, or None when the line does not match."""
    m = LOG.fullmatch(line.rstrip("\n"))
    return m.groupdict() if m else None

line = '203.0.113.31 - - [10/Nov/2026:13:18:07 +0000] "GET /api/orders/1042?x=1 HTTP/1.1" 503 512 "-" "curl/8.5.0" 0.231'
rec = parse(line)
print(rec)
print(rec["status"], int(rec["status"]) >= 500)
print(parse("garbage"), parse(""))
```

```text
{'ip': '203.0.113.31', 'time': '10/Nov/2026:13:18:07 +0000', 'method': 'GET', 'path': '/api/orders/1042?x=1', 'proto': 'HTTP/1.1', 'status': '503', 'size': '512', 'referer': '-', 'agent': 'curl/8.5.0', 'rt': '0.231'}
503 True
None None
```

The pattern is built from adjacent raw strings, which Python concatenates, one line per part of the log format, so it can be read next to the format description. Note how each field uses the **narrowest** class that fits: `\S+` for the space-free IP and path, `[^\]]+` for the bracketed time, `[^"]*` inside quotes. The fields are still all strings; `int(rec["status"])` converts one when needed.

### 7.3 Greedy versus lazy, substitution, key=value

```python
import re
html = '<b>one</b> and <b>two</b>'
print(re.search(r"<b>.*</b>", html).group())
print(re.search(r"<b>.*?</b>", html).group())
q = 'GET "a b" "c d" HTTP'
print(re.findall(r'"(.*)"', q), re.findall(r'"(.*?)"', q), re.findall(r'"([^"]*)"', q))
print(re.sub(r"/\d+", "/{id}", "/api/orders/1042/items/7"))
line = "2026-11-13T10:00:01 ERROR orders-api payment failed order=BB-927067 retry=3"
print(dict(re.findall(r"(\w+)=(\S+)", line)))
print(bool(re.search(r"^ERROR", "x\nERROR", re.M)), bool(re.search(r"^ERROR", "x\nERROR")))
```

```text
<b>one</b> and <b>two</b>
<b>one</b>
['a b" "c d'] ['a b', 'c d'] ['a b', 'c d']
/api/orders/{id}/items/{id}
{'order': 'BB-927067', 'retry': '3'}
True False
```

`re.sub` with a pattern for "a slash and digits" turns specific IDs into a placeholder; that is the normalisation step of the report. `findall` with two groups returned `(key, value)` tuples that `dict()` turned into a dictionary. Without `re.M`, `^` only matches at the very start of the string.

### 7.4 String methods are often enough

```python
s = "orders-api payment failed"
print(s.startswith("orders"), "failed" in s, s.split()[1], s.partition(" ")[2])
```

```text
True True payment payment failed
```

If the question is "does this line contain `failed`", `"failed" in line` is the answer; no pattern is needed. The same holds for counting lines with `ERROR`: `sum(1 for line in f if " ERROR " in line)`.

### 7.5 Aggregating the access log: top-N, status codes, errors per minute

This script reads the lab's 50,050-line access log in one pass. It uses the `LOG` pattern and `parse` of section 7.2 (imported or pasted above).

```python
import re
import sys
from collections import Counter
from datetime import datetime

ips, statuses, paths5xx = Counter(), Counter(), Counter()
per_min, err_min = Counter(), Counter()
total = bad = 0
with open(sys.argv[1], encoding="utf-8", errors="replace") as f:
    for line in f:
        total += 1
        rec = parse(line)
        if rec is None:
            bad += 1
            continue
        ips[rec["ip"]] += 1
        statuses[rec["status"]] += 1
        minute = datetime.strptime(rec["time"], "%d/%b/%Y:%H:%M:%S %z").strftime("%H:%M")
        per_min[minute] += 1
        if rec["status"].startswith("5"):
            err_min[minute] += 1
            paths5xx[re.sub(r"/\d+", "/{id}", rec["path"].partition("?")[0])] += 1

print(total, total - bad, bad)
print(ips.most_common(3))
print(sorted(statuses.items()))
print(paths5xx.most_common(3))
print(len(per_min), per_min.most_common(1))
rate, minute = max((err_min[m] / n, m) for m, n in per_min.items() if n >= 20)
print(f"{minute} {err_min[minute]}/{per_min[minute]} = {rate:.1%}")
```

```bash
python3 report.py ~/c05-lab07/logs/access.log
```

```text
50050 50000 50
[('203.0.113.31', 9945), ('203.0.113.82', 4909), ('203.0.113.244', 3613)]
[('200', 44881), ('201', 1000), ('304', 1945), ('404', 1280), ('499', 139), ('500', 297), ('502', 371), ('503', 87)]
[('/api/menu', 156), ('/api/orders', 125), ('/menu', 108)]
1440 [('00:00', 35)]
13:18 8/35 = 22.9%
```

How to read this: 50,050 lines, 50,000 parsed, **50 malformed**; one client address makes about 20 % of requests (9,945 of 50,000, worth asking why); 5xx responses total 297 + 371 + 87 = 755 of 50,000 requests (1.5 %); the access log covers 1,440 distinct minutes, a full day; and in the worst minute (13:18) 8 of 35 requests failed. (`max` on tuples compares the rate first and, if equal, the minute text, so the later minute wins a tie: the lab breaks ties explicitly towards the earliest minute.)

What are the 50 malformed lines? Adding a breakdown (blank line, a request recorded as `"-"`, anything else) to the same loop gave 12 blank lines, 13 lines with the request `"-"` and status 400 (NGINX's record of a request it could not parse), and 25 lines of the text ` binary handshake sent to the plain-HTTP port` (a scanner's garbage written into the log). All 50 fail `LOG.fullmatch`. A production report might count the 13 `"-"` lines as 400 responses; the lab keeps the simpler rule, "does not match the pattern means malformed", and checks the number 50.

### 7.6 JSON lines, and a file with mixed formats

```python
import json
from collections import Counter

good = bad = 0
errors = Counter()
with open("orders-api.jsonl", encoding="utf-8", errors="replace") as f:
    for lineno, line in enumerate(f, start=1):
        try:
            rec = json.loads(line)
            ms = int(rec["latency_ms"])
        except (json.JSONDecodeError, KeyError, ValueError, TypeError) as exc:
            bad += 1
            if bad <= 2:
                print("bad line", lineno, type(exc).__name__, repr(line[:60]))
            continue
        good += 1
        if rec.get("level") == "ERROR":
            errors[rec["path"]] += 1
print(good, bad, errors.most_common(3))
```

```text
bad line 500 JSONDecodeError '{"ts":"2026-11-10T00:35:55.680Z","level":"INFO","service":"o'
bad line 1000 JSONDecodeError '{"ts":"2026-11-10T01:11:55.680Z","level":"INFO","service":"o'
19960 40 [('/api/orders', 377), ('/api/menu', 336), ('/api/inventory', 119)]
```

Every 500th line in the lab file is cut off mid-record (a process killed while writing), so 40 of 20,000 lines fail. Catching **specific** exceptions (`JSONDecodeError` for damaged text, `KeyError` for a record without the field, `ValueError` and `TypeError` for a wrong value) handles the expected failures without hiding programming errors; C05-L08 covers exceptions properly. `rec.get("level")` is used for an optional field and `rec["path"]` for one that must be present.

A log that mixes formats needs a **dispatcher**: look at the first character and pick the parser.

```python
import json, re

PLAIN = re.compile(r"(?P<ts>\d{4}-\d\d-\d\d \d\d:\d\d:\d\d) (?P<level>[A-Z]+) (?P<msg>.*)")

def parse(line):
    s = line.strip()
    if s.startswith("{"):
        try:
            d = json.loads(s)
            return {"ts": d["ts"], "level": d["level"], "msg": d["msg"]}
        except (json.JSONDecodeError, KeyError):
            return None
    m = PLAIN.fullmatch(s)
    return m.groupdict() if m else None

for l in ['{"ts":"2026-11-13T10:00:01Z","level":"ERROR","msg":"db timeout"}',
          '2026-11-13 10:00:02 WARN cache miss ratio high',
          'Traceback (most recent call last):', '']:
    print(parse(l))
```

```text
{'ts': '2026-11-13T10:00:01Z', 'level': 'ERROR', 'msg': 'db timeout'}
{'ts': '2026-11-13 10:00:02', 'level': 'WARN', 'msg': 'cache miss ratio high'}
None
None
```

Both formats come out as the same dictionary shape; the traceback line and the empty line are `None` and would be counted as malformed (or, for a traceback, attached to the previous record in a more advanced parser).

### 7.7 Catastrophic backtracking, measured

```python
import re, time

evil = re.compile(r"^(a+)+$")
for n in (16, 20, 22, 24):
    t = time.perf_counter()
    evil.match("a" * n + "b")
    print(n, f"{time.perf_counter() - t:.3f}s")

safe = re.compile(r"^a+$")
t = time.perf_counter()
safe.match("a" * 100000 + "b")
print("safe", f"{time.perf_counter() - t:.4f}s")
```

```text
16 0.008s
20 0.131s
22 0.660s
24 2.613s
safe 0.0052s
```

Each two extra characters multiply the time by about four, so 40 characters would take roughly two days (2.6 s times 4 to the 8th power); the equivalent pattern without the nested quantifier handles 100,000 characters in about 5 milliseconds. (Timings are from one Windows run and vary by machine; the growth rate is the lesson.) Hostile or just unlucky input can reach this with patterns that look harmless, so test patterns on long lines that almost match.

## 8. Hands-on lab

The full lab is in [`../labs/LAB07_Traffic_And_Error_Report_From_Real_Looking_Logs/README.md`](../labs/LAB07_Traffic_And_Error_Report_From_Real_Looking_Logs/README.md). Summary:

- **Objective:** write `traffic_report.py` that parses a generated 50,000-request NGINX access log (plus 50 malformed lines) and the 20,000-line orders-api JSON log (40 lines cut off), and produces a report of the top client IPs, the top 5xx paths, requests per minute, and the minute with the highest error rate.
- **Environment and cost:** ubu1 or WSL2 (tier `local`); free; about 90 minutes.
- **You will:** build and test the line parser first, then add `Counter` aggregation, per-minute buckets with `strptime`, path normalisation, a worst-minute calculation with a minimum request count, and a JSON report file; malformed lines are counted, never fatal.
- **Validation:** `setup.sh` generates the logs deterministically and verifies their SHA-256 checksums; `check.sh` runs your script and compares every figure of the report with the published values, then feeds it a small messy input to prove it does not crash.

**Browser practice:** paste a few sample lines into the in-browser Python and run the pattern and `Counter` code of section 7; the full 50,000-line files are used in the terminal lab.

## 9. Common mistakes and troubleshooting

| Symptom | Cause | Fix |
|---|---|---|
| `AttributeError: 'NoneType' object has no attribute 'group'` | `search`/`match` found nothing and you used the result unchecked | `m = ...; if m is None: ...` or a `parse` function that returns `None` |
| `re.match` finds nothing though the text is in the line | `match` anchors at the start | `re.search` for "contains", `fullmatch` for the whole line |
| `SyntaxWarning: invalid escape sequence '\d'` | Pattern not written as a raw string | `r"\d+"` |
| Pattern works in regex101 but not in Python (or `grep -E`) | Different regex flavour | Select the Python flavour in regex101; remember `grep -E` lacks `\d` and named groups |
| Quoted field captures too much | Greedy `.*` between quotes | `[^"]*` or `.*?` |
| Dots match too much (`1.2` also matches `1x2`) | Unescaped `.` | `\.` |
| Comparing `status >= 500` raises `TypeError` or compares as text | Captured group is a string | `int(rec["status"])` |
| One bad line stops the script with a traceback | Unhandled `None`, `KeyError` or `JSONDecodeError` | Parser returns `None` for bad lines; count them; catch specific exceptions |
| Report numbers do not add up | Malformed lines silently dropped | Print `lines`, `parsed` and `malformed` beside every report |
| URLs such as `/orders/1042` appear as thousands of separate paths | IDs not normalised | `re.sub(r"/\d+", "/{id}", path)` after removing the query string |
| Per-minute counts look wrong around midnight or between servers | Time zone offset ignored | Parse with `strptime(..., "%z")` and convert to UTC |
| Script is slow or hangs on certain lines | Nested quantifiers (catastrophic backtracking) | Remove `(x+)+`; use `[^"]*`; test with long near-misses |
| `UnicodeDecodeError` on an access log | Bytes that are not UTF-8 | `open(..., encoding="utf-8", errors="replace")` |
| Top-N lists differ between runs or machines | Ties resolved by input order | Sort with `(-count, key)` |

## 10. Best practices

- Put all knowledge of the log format in one `parse(line)` function that returns a dictionary or `None`; test it with real sample lines, good and bad.
- Raw-string patterns, compiled once, named groups, `fullmatch`; break long patterns into commented pieces (`re.VERBOSE`) or adjacent strings.
- Use the narrowest character class (`\S+`, `[^"]*`, `\d{3}`) rather than `.*`.
- Use `str` methods when they are enough, `json.loads` for JSON, and a regular expression only for text with a repeating shape.
- Convert captured strings to numbers and times in one place; use UTC.
- Count malformed lines and report the count; keep a few samples; fail only when the share of bad lines is implausible.
- Normalise URLs before counting; ignore tiny denominators in rates; print counts beside percentages.
- Stream the file; aggregate into `Counter` objects; never keep every record.
- Make ranking output deterministic with explicit tie-breakers.
- Check patterns for catastrophic backtracking before using them on untrusted input.

## 11. Knowledge check

1. What is the difference between `re.match`, `re.search` and `re.fullmatch`? Which would you use to check that a whole line has the shape of an access-log line, and why?
2. Why are regex patterns written as raw strings (`r"..."`)? What does `len(r"\n")` return?
3. Write a pattern with named groups `user` and `ip` that extracts both from `Failed password for admin from 198.51.100.7 port 51234 ssh2`, and show how you get them as a dictionary.
4. For the text `a "b c" "d e" f`, what do `re.findall(r'"(.*)"', s)` and `re.findall(r'"([^"]*)"', s)` return? Explain the difference with the words greedy and negated class.
5. Which tool would you use for each: (a) lines containing the word `timeout`; (b) the `latency_ms` of every line of an `.jsonl` file; (c) the status code and path from an NGINX access line? Explain each choice.
6. A parser raises `AttributeError: 'NoneType' object has no attribute 'groupdict'` on line 998 of a log. What is the cause and how do you fix it so the report still completes?
7. Write the three-line loop that counts the 3 most frequent client IPs from a list of parsed records, with deterministic tie-breaking.
8. A report shows an error rate of 100 % for 02:14. What two questions do you ask before believing it, and what rule would you add to the script?
9. A colleague's pattern `^(\w+\s?)+$` is used on user-supplied text and sometimes pins a CPU at 100 %. Explain what is happening and give a safer pattern.
10. Scenario: after the deployment of a new library version, your report suddenly shows 40 % of lines malformed. List three steps you take to find out why before changing any code.

## 12. Practical assignment

**Task: an error digest for a mixed-format log.** After a library upgrade the orders-api writes some lines as text and some as JSON into the same file. Write `error_digest.py LOGFILE` that summarises it. Save this sample as `sample.log`:

```text
2026-11-13 10:02:11,431 ERROR orders-api payment gateway timeout order=BB-100234 attempt=2 duration=5012ms
2026-11-13 10:02:15,002 INFO orders-api order accepted order=BB-100235 attempt=1 duration=83ms
{"ts":"2026-11-13T10:07:44.120Z","level":"ERROR","service":"orders-api","msg":"payment gateway timeout","order":"BB-100236","attempt":3,"duration_ms":5003}
2026-11-13 10:09:01,900 WARN orders-api slow query order=BB-100237 attempt=1 duration=1204ms

{"ts":"2026-11-13T10:15:02.001Z","level":"INFO","service":"orders-api","msg":"order accepted","order":"BB-100238","attempt":1,"duration_ms":91}
2026-11-13 11:01:30,555 ERROR orders-api inventory lookup failed order=BB-100239 attempt=1 duration=310ms
Traceback (most recent call last):
{"ts":"2026-11-13T11:03:10.700Z","level":"ERROR","service":"orders-api","msg":"payment gateway timeout","order":"BB-100240","attempt":1,"duration_ms":5010}
2026-11-13 11:20:00,000 ERROR orders-api payment gateway timeout order=BB-100241 attempt=2 duration=4999ms
{"ts":"2026-11-13T11:21:09.250Z","level":"INFO","service":"orders-api","msg":"order accepted","order":"BB-100242","attempt":1,
2026-11-13 12:00:01,010 INFO orders-api order accepted order=BB-100243 attempt=1 duration=77ms
2026-11-13 12:05:44,321 ERROR orders-api payment gateway timeout order=BB-100244 attempt=1 duration=5001ms
{"ts":"2026-11-13T12:06:00.000Z","level":"ERROR","service":"orders-api","msg":"inventory lookup failed","order":"BB-100245","attempt":2,"duration_ms":288}
```

1. A function `parse(line)` returns a dictionary with the keys `hour` (`"2026-11-13 10:00"` form), `level`, `msg` and `ms` (an `int`) for both formats, and `None` for anything else. Use a compiled regex with named groups for the text format and `json.loads` for the JSON format.
2. Read the file line by line with an explicit encoding and `errors="replace"`.
3. Print: the counts of lines, parsed lines and malformed lines; the number of records per level (levels sorted); the top three ERROR messages with counts (ties alphabetical); the number of ERROR records per hour (hours sorted); and the slowest record's duration and message.
4. Malformed lines (blank, a traceback fragment, a truncated JSON record) must be counted, never crash the script; exit 0. Exit 2 with a usage message on standard error if the argument count is wrong.
5. Keep the parser a separate function from the aggregation, so that `parse` can be tested alone.

**Acceptance criteria:** on the sample, the output states 14 lines, 11 parsed, 3 malformed; levels `ERROR=7 INFO=3 WARN=1`; the top error `payment gateway timeout` with 5 and `inventory lookup failed` with 2; errors per hour 2, 3 and 2 for 10:00, 11:00 and 12:00; the slowest record 5012 ms. `parse` returns `None` for the blank line, for the traceback line and for the truncated JSON line, and returns the same dictionary shape for a text and a JSON record. Adding a line that makes a pattern backtrack heavily (for example 50,000 characters of `a` after `order=`) does not hang the script.

Hints: [`../exercises/L07_hints.md`](../exercises/L07_hints.md) · Reference solution: [`../exercises/L07_solution.md`](../exercises/L07_solution.md) · Knowledge-check answers: [`../exercises/L07_answers.md`](../exercises/L07_answers.md)

## 13. Lesson summary

- A regular expression describes the shape of text; in Python write it as a raw string, compile it once, and use named groups so that `groupdict()` gives a dictionary of fields.
- `search` finds anywhere, `match` only at the start, `fullmatch` the whole string; always handle the `None` result. Captured fields are strings; convert them.
- Greedy quantifiers take as much as possible; prefer lazy (`.*?`) or, better, a negated class (`[^"]*`) for quoted fields.
- The NGINX combined format is: IP, two legacy fields, `[time]`, `"request"`, status, bytes, `"referer"`, `"user agent"` (Brewbase adds the request time).
- JSON log lines go through `json.loads` per line, catching `JSONDecodeError` and `KeyError`; never parse JSON with a regex. Mixed logs need a dispatching parser.
- Choose the simplest tool: string methods, then a real parser, then a regular expression.
- Report = parse, aggregate (`Counter`, per-minute buckets, normalised paths), render. Error rate is errors over requests with a minimum-volume rule; print counts beside percentages.
- Malformed lines are counted, sampled and reported, never fatal. Nested quantifiers cause catastrophic backtracking; use specific classes and test long near-miss inputs.

## 14. Further learning

Optional. This lesson is complete without these.

- [regex101](https://regex101.com/) (regex101, Firas Dib): paste a log line and your pattern, choose the Python flavour, and see each token explained.
- [The Python Tutorial (official)](https://docs.python.org/3/tutorial/) (Python Software Foundation): the tutorial's standard-library tour and the "Regular Expression HOWTO" in the documentation cover `re` in depth.
- [Automate the Boring Stuff with Python](https://automatetheboringstuff.com/) (Al Sweigart): the "Pattern Matching with Regular Expressions" chapter introduces regexes step by step.
- [jq Manual](https://jqlang.org/manual/) (jq project): the command-line counterpart for slicing JSON log lines when you do not need a script.
