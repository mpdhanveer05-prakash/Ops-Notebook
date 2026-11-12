---
id: C06-L12
course: C06
module: C06-M4
title: Reports with awk
level: intermediate
type: hands-on
estimated_minutes: 135
prerequisites: [C06-L11]
environment: local-vm
cost: "Free"
tools: ["ubu1: Ubuntu Server 24.04 LTS (C02-L02); rocky1 works the same", "mawk 1.3.4 (default awk on Ubuntu 24.04)", "GNU awk (gawk) 5.2 on Ubuntu 24.04 (package gawk) / 5.1 on Rocky 9 (default awk)", "python3 (lab data generator)"]
diagrams: []
labs: [C06-LAB12]
browser: {runtime: linux, mode: full}
deprecations: []
status: draft
last_reviewed: 2026-11-12
validated_on: null
---

# Reports with awk

## 1. Lesson introduction

The Brewbase team lead wants a Monday report: for each orders-api endpoint, how many requests, the average and worst latency, and what share took longer than 500 ms - plus last week's revenue per menu item, from the orders export and the price list. In C06-L10 you could count with `sort | uniq -c`, but you could not *add up* latencies, divide, or combine two files by a key without contortions.

**awk** is a small programming language built for exactly this: it reads text as records (lines) split into fields, runs a `pattern { action }` program on each record, keeps variables and associative arrays between lines, and prints formatted results at the end. A ten-line awk program replaces a spreadsheet, and it runs in a pipeline on a server with a 3 GB log.

**The problem this lesson solves:** you will read awk programs fluently, write aggregations with arrays and `printf`, join two files, pass shell values in safely, and know which awk you are running - because Ubuntu and Rocky ship different ones.

## 2. Prerequisites

- Regular expressions in ERE (C06-L09) - awk uses them in patterns.
- Pipelines, `sort`, `cut` and their limits (C06-L10).
- Quoting and variables in Bash (C06-L02).
- Basic programming ideas: variables, `if`, loops (C06-L03).

**Self-check:** why can `cut -d' ' -f5` not reliably extract the last field of an access-log line? (The user agent contains a varying number of spaces, so the field number of the last field changes.)

## 3. Learning objectives

By the end of this lesson you can:

1. Process records and fields with awk patterns, actions, BEGIN and END blocks.
2. Aggregate data with associative arrays and format reports with printf.
3. Join two files with NR and FNR and pass shell variables safely with -v.
4. Explain mawk vs gawk differences and choose the implementation a script needs.

## 4. Conceptual explanation

### 4.1 Records and fields

awk reads its input one **record** at a time - by default one line. It splits each record into **fields** using the **field separator** `FS`:

| Name | Meaning |
|---|---|
| `$0` | the whole record |
| `$1`, `$2`, ... | fields; `$NF` is the last field, `$(NF-1)` the one before |
| `NF` | number of fields in the current record |
| `NR` | number of records read so far (across all files) |
| `FNR` | record number within the current file |
| `FS` | input field separator (default: runs of spaces and tabs; leading blanks ignored) |
| `OFS` | output field separator used by `print a, b` (default one space) |
| `FILENAME` | the current input file |

The default `FS` is special: *any run* of spaces and tabs separates fields, which is why awk handles column-aligned output (`ps`, `df`, `ls -l`) that defeats `cut`. Set another separator with `-F`: `-F,` for CSV-like files, `-F'\t'` for tab-separated values, `-F:` for `/etc/passwd`. A separator longer than one character is a regular expression: `-F' *, *'` splits on commas with optional spaces.

**The quoted-CSV limit.** `-F,` splits at *every* comma, including commas inside quoted values: `BB-1,"Latte, large",2` has four fields to awk, not three. awk (and cut) are fine for simple CSV that you generate yourself; for real-world CSV with quotes use a CSV-aware tool (Python's `csv` module, C05, or gawk's `--csv` option in gawk 5.3+).

### 4.2 Programs: `pattern { action }`

An awk program is a list of rules. For each record, awk tests each rule's **pattern**; if it is true, it runs the **action**:

```text
pattern { action }        run action on records where pattern is true
pattern                   no action: print the record
{ action }                no pattern: run on every record
```

Patterns can be:

- an expression: `$9 >= 500`, `NF > 3`, `$2 == "ERROR"` (non-zero/non-empty is true);
- a regex match on the whole record: `/timeout/`;
- a match on one field: `$2 ~ /^(WARN|ERROR)$/`, or a non-match with `!~`;
- a range: `/start/, /end/` or `NR==3, NR==4` (like sed);
- `BEGIN` - runs once before any input; `END` - runs once after all input.

Actions are statements in a C-like language: assignments, `if`/`else`, `for`, `while`, `next` (skip to the next record), `exit`, `print` and `printf`. Variables need no declaration; an unset variable is `0` in numeric context and `""` in string context, which is why `count++` just works.

Always put the program in **single quotes** so the shell does not touch `$1` or `$0`.

### 4.3 Counters, sums and the END block

Most reports follow one shape: accumulate per record, print at the end.

```awk
$2 == "ERROR" { errors++ }
              { total++ }
END           { printf "%d of %d (%.1f%%)\n", errors, total, 100 * errors / total }
```

Two traps: `END` runs even when the input was empty (guard divisions: `if (total > 0)`), and `print errors` prints an empty line when no error was ever counted - write `errors + 0` to force a number.

### 4.4 Associative arrays

awk arrays are **associative**: indexed by strings, created on first use. They are the tool for "per something" questions:

```awk
{ n[$2]++ }                                  # count per log level
END { for (level in n) print level, n[level] }
```

- `a[key]++`, `sum[key] += value`, `if (v > max[key]) max[key] = v`.
- `key in a` tests whether a key exists *without creating it*; `if (a[key] == "")` creates an empty element as a side effect.
- `delete a[key]` removes one element.
- `for (k in a)` visits keys in an **unspecified order** - it differs between mawk and gawk and can change between runs. For stable output, pipe into `sort`, or (gawk only) use `asort`/`asorti` or `PROCINFO["sorted_in"]`.

### 4.5 Formatting with printf

`printf format, values...` works like the shell's and C's `printf`: `%s` string, `%d` integer, `%.1f` fixed-point with one decimal, `%5d` right-aligned in 5 columns, `%-20s` left-aligned in 20, `%%` a literal percent sign. Unlike `print`, `printf` adds no newline - end the format with `\n`. Use `printf` for reports: column widths and decimal places stay the same in every implementation, while `print` of a computed number uses `OFMT` (default `%.6g`) and may print `470.635` or `4.7e+02` depending on the value.

### 4.6 Passing shell values: `-v`, never interpolation

You will want thresholds and names from the shell in awk programs. The safe way is `-v`:

```bash
limit=500
awk -v limit="$limit" '$NF > limit' file
```

The tempting way - `awk "\$NF > $limit" file` - splices shell text into awk *code*. It breaks on quotes and special characters, makes every `$` need escaping, and with untrusted input lets someone inject awk statements (awk can run commands with `system()`). The rule matches C06-L15's for jq: **values go in as variables, never as code.** (`-v` does process backslash escapes such as `\t` in the value; for raw strings pass them through the environment and read `ENVIRON["NAME"]`.)

### 4.7 Joining two files: `NR == FNR`

`NR` counts records across all files; `FNR` restarts at 1 for each file. So `NR == FNR` is true only while awk reads the **first** file. That gives a compact join:

```awk
NR == FNR { price[$1] = $2; next }       # file 1: build a lookup table
$2 in price { print $0, price[$2] }      # file 2: look up each record's key
```

`next` stops processing the current record, so file-1 records never reach the second rule. This is a hash join: the first file (the smaller one, ideally) is held in memory; the second is streamed. Two cautions: if the first file is *empty*, `NR == FNR` stays true for the second file too; and both files must use the same `FS` (set `-F` once, or use `FS=","` per file as an assignment argument between file names).

### 4.8 mawk, gawk and the awk you have

"awk" is a POSIX standard with several implementations:

| | Ubuntu 24.04 | Rocky 9 |
|---|---|---|
| `awk` is | **mawk** 1.3.4 (default package) | **gawk** 5.1 |
| other | `gawk` package available | mawk in EPEL |

Check with `readlink -f "$(command -v awk)"` or `awk --version` (gawk) / `awk -W version` (mawk). Differences that matter:

- **gawk extensions:** `asort`/`asorti`, `PROCINFO["sorted_in"]`, `strftime`/`systime`, `gensub`, `--csv`, `length(array)` in older mawk, `IGNORECASE`, bit operations. Scripts that use them must call `gawk` explicitly - and say so.
- **Interval expressions** `{n,m}` in regexes: supported by gawk and by mawk 1.3.4 versions from 2020 onwards (Ubuntu 24.04's is new enough); very old mawk versions lacked them.
- **Output buffering:** mawk buffers input and output more aggressively, which matters with `tail -f` (C06-L13): `mawk -W interactive` or `fflush()` fixes it.
- **`for (k in a)` order** differs - always sort.
- **Speed:** mawk is often faster on simple programs; gawk has better diagnostics (`--lint`).

The practical rule: write POSIX awk, sort `for-in` output, test with both implementations if the script will run on both distribution families - exactly what this lesson's lab checks.

### Key terms

- **Record / field:** a line / a part of it, split by `FS`.
- **`NR` / `FNR` / `NF`:** record number overall / per file / number of fields.
- **Pattern-action rule:** `pattern { action }`.
- **`BEGIN` / `END`:** blocks that run before / after all input.
- **Associative array:** string-indexed map, `a[key]`.
- **`-v`:** assigns an awk variable from the command line.
- **mawk / gawk:** two awk implementations; Ubuntu's default / Rocky's default.

## 5. Architecture and working principles

### 5.1 The awk main loop

```text
run BEGIN blocks
for each input file (or stdin):
    for each record (split by RS, default newline):
        set $0, split into $1..$NF using FS, update NR, FNR, NF
        for each rule, in program order:
            if pattern is true: run action        (next -> jump to the next record)
run END blocks                                     (exit in a rule jumps here)
```

Three consequences:

1. **Rule order matters.** A rule that ends with `next` hides later rules from those records; put "skip header" and "first-file lookup" rules first.
2. **State lives between records.** Variables and arrays persist, so running totals, previous values (`prev = $1`) and "seen before" checks (`!seen[$0]++` prints only the first occurrence of each line, a common de-duplication idiom that keeps order) are natural.
3. **Memory is your arrays.** Streaming a 3 GB file is fine; an array with one entry per unique request ID is not. Aggregate by small keys (endpoint, hour, item).

### 5.2 Changing a field rebuilds the record

Assigning to a field, even `$1 = $1`, makes awk rebuild `$0` by joining the fields with `OFS`. That is how you convert separators: `awk 'BEGIN { OFS = "," } { $1 = $1; print }'` turns `a b  c` into `a,b,c`. Without the assignment, `print` outputs the original line unchanged.

### 5.3 Working principles

- **Choose the separator from the format,** and check `NF` on a sample line before you trust field numbers.
- **Prefer key=value parsing over fixed positions** when logs have optional fields: loop over the fields and match prefixes.
- **Guard divisions and empty input** in `END`.
- **Use `printf` for reports, sort for order.**
- **Values in with `-v`, never spliced into code.**
- **Write POSIX awk** unless you name `gawk` explicitly.
- **Keep programs over ~5 lines in a file** (`awk -f report.awk`) or a quoted block in a script, with comments.

## 6. Real-world engineering examples

Illustrative scenarios:

- **Latency percentiles during an incident.** An SRE pipes the last 10,000 access-log lines into `awk '{print $NF}' | sort -n | awk '{a[NR]=$1} END {print "p50", a[int(NR*0.5)], "p99", a[int(NR*0.99)]}'` to see whether slowness is general or a long tail - before the metrics dashboard has caught up.
- **Disk usage alerts.** A cron job runs `df -P | awk -v limit=90 'NR > 1 { use = $5; sub(/%/, "", use); if (use + 0 > limit) print $6, use "%" }'`. `-P` gives one line per filesystem, and awk's whitespace splitting handles the aligned columns.
- **Billing reconciliation.** Finance exports invoices as CSV; the platform team exports usage. `awk -F, 'NR==FNR {billed[$1]=$3; next} !($1 in billed) {print "unbilled:", $1}' invoices.csv usage.csv` lists customers using the service but never billed.
- **The script that worked on Rocky only.** A report used `asorti` to sort output. On a new Ubuntu host, where awk is mawk, it failed with `function asorti never defined`. The fix was a `| sort` (or an explicit `#!/usr/bin/gawk -f` and a dependency on the gawk package).
- **The injected threshold.** A wrapper script built `awk "\$3 > $LIMIT"` from a web form value. A value like `0) system("id") (` would run a command. Rewritten with `-v limit="$LIMIT"`, the value is only ever data.

## 7. Technical demonstration

Run on ubu1 or rocky1 after `bash setup.sh` from LAB12, which generates the same data for everyone in `~/c06-lab12` (5,000 orders-api lines plus a two-line stack trace, 3,000 orders plus one unknown item, and a price list). Outputs below were produced with GNU awk and checked with gawk in POSIX mode as a stand-in for mawk; the lab's checker runs both real implementations.

```bash
cd ~/c06-lab12
head -n 1 app.log
```

```text
2026-11-10T08:00:00.485Z ERROR orders-api req=a4b66f8c method=GET path=/api/menu status=503 latency_ms=24 order=BB-287361
```

### 7.1 Fields and built-in variables

```bash
awk '{ print NR, NF, $2, $NF }' app.log | head -n 3
```

```text
1 9 ERROR order=BB-287361
2 9 INFO order=BB-001747
3 9 INFO order=BB-858596
```

### 7.2 A counter, a total and END

```bash
awk '$2 == "ERROR" { c++ } END { printf "%d of %d lines are ERROR (%.2f%%)\n", c, NR, 100 * c / NR }' app.log
```

```text
173 of 5002 lines are ERROR (3.46%)
```

(5,002 lines: the 5,000 generated ones plus the two stack-trace lines the setup appends; the first of those also has ERROR in field 2, so it is counted - a reminder that a pattern on one field does not validate the whole line.)

### 7.3 Counting per key with an array

```bash
awk '$2 ~ /^(WARN|ERROR)$/ { n[$2]++ } END { for (k in n) print k, n[k] }' app.log | sort
```

```text
ERROR 173
WARN 346
```

`sort` makes the order independent of the awk implementation.

### 7.4 Separators: spaces, tabs and quoted CSV

```bash
printf 'a\tb c\td\n' | awk '{ print NF ": " $2 }'
printf 'a\tb c\td\n' | awk -F'\t' '{ print NF ": " $2 }'
echo 'BB-1,"Latte, large",2,paid' | awk -F, '{ print NF, $2 }'
awk 'BEGIN { OFS = "," } { $1 = $1; print }' <<< 'a b  c'
```

```text
4: b
3: b c
5 "Latte
a,b,c
```

With the default separator, the space inside `b c` splits a field; with `-F'\t'` it does not. The quoted CSV value is cut at its inner comma - the limit described in section 4.1.

### 7.5 printf formatting

```bash
awk 'BEGIN { printf "%-8s|%6.2f|%5d|%s\n", "ab", 3.14159, 42, "end" }'
```

```text
ab      |  3.14|   42|end
```

### 7.6 Latency per endpoint

Optional fields make fixed positions fragile, so the program finds `method=`, `path=` and `latency_ms=` by prefix. Save as `latency.awk`:

```awk
# latency.awk - requests, average and maximum latency, and share over a limit, per endpoint
# Usage: awk -v limit=500 -f latency.awk app.log | sort
{
  method = ""; path = ""; ms = ""
  for (i = 4; i <= NF; i++) {
    if ($i ~ /^method=/)          method = substr($i, 8)
    else if ($i ~ /^path=/)       path = substr($i, 6)
    else if ($i ~ /^latency_ms=/) ms = substr($i, 12) + 0
  }
  if (method == "" || path == "" || ms == "") next      # skip stack traces and junk
  ep = method " " path
  n[ep]++; sum[ep] += ms
  if (ms > max[ep]) max[ep] = ms
  if (ms > limit) slow[ep]++
}
END {
  for (ep in n)
    printf "%-20s %6d %8.1f %6d %5.1f%%\n", ep, n[ep], sum[ep] / n[ep], max[ep], 100 * slow[ep] / n[ep]
}
```

```bash
awk -v limit=500 -f latency.awk app.log | sort
```

```text
GET /api/inventory      729    470.6   2956  32.0%
GET /api/menu          2034     38.6    260   0.0%
GET /api/orders         983     86.3    584   0.2%
POST /api/orders       1254    181.0   1400   3.6%
```

`substr($i, 8)` returns the text after the 7-character prefix `method=`. Adding `+ 0` turns the latency into a number, so `ms > max[ep]` compares numerically. `slow[ep]` is never set for endpoints without slow requests; in the `END` arithmetic it counts as 0. The inventory endpoint is the problem: a third of its requests exceed 500 ms.

### 7.7 Revenue per item: a two-file join

```bash
awk -F, '
  FNR == 1 { next }                          # skip the header of each file
  NR == FNR { price[$1] = $2; next }         # prices.csv: item -> cents
  $4 == "paid" {
    if (!($2 in price)) { print "unknown item " $2 " in orders line " FNR > "/dev/stderr"; next }
    qty[$2] += $3; cents[$2] += $3 * price[$2]
  }
  END { for (i in qty) printf "%-12s %5d %9.2f\n", i, qty[i], cents[i] / 100 }
' prices.csv orders.csv | sort -k3,3nr | head -n 3
```

```text
unknown item matcha in orders line 3002
mocha          527   2002.60
cold-brew      522   1879.20
flat-white     532   1808.80
```

Notes: `FNR == 1` comes first so neither header reaches the other rules - including the "first file" rule; money is summed in integer cents and divided only for printing, which avoids floating-point drift; the unknown item goes to standard error, so it is visible but does not pollute the report; `in` tests membership without creating an empty `price["matcha"]`.

### 7.8 Values from the shell

```bash
t=500
awk -v t="$t" 'BEGIN { print "limit", t }'
```

```text
limit 500
```

## 8. Hands-on lab

The full lab is in [`../labs/LAB12_Latency_And_Revenue_Report/README.md`](../labs/LAB12_Latency_And_Revenue_Report/README.md). Summary:

- **Objective:** with awk only (plus `sort`), produce from Brewbase logs and an orders CSV a report of request count, average and maximum latency per endpoint, the share of requests over 500 ms, and revenue per menu item joined from a prices file.
- **Environment and cost:** ubu1 or rocky1 (tier `local-vm`); free; about 60 minutes.
- **You will:** run `setup.sh` (installs mawk and gawk, generates the data with one stack trace and one unknown item mixed in), write `report.sh` that prints the two sections in the exact format the README specifies, and test it with both awks.
- **Validation:** `check.sh` runs `report.sh` with `awk` pointing first to mawk and then to gawk, compares each output with a report computed independently in Python, requires the unknown item to be reported on standard error, and requires both outputs to be byte-identical.

**Browser practice:** the lab also runs in this lesson's in-browser Linux terminal.

## 9. Common mistakes and troubleshooting

| Symptom | Cause | Fix |
|---|---|---|
| `awk: line 1: syntax error` near `$1` | Program in double quotes; the shell expanded `$1` | Single quotes around the program |
| Field numbers are off by some lines | Spaces inside a field, or tab-separated data split on spaces | `-F'\t'`, or parse `key=value` fields by prefix |
| Sum is 0 or wrong | Field contains `512ms` or a trailing `\r` | Strip units/CR first (`sub(/\r$/, "")`), or `substr` |
| `END` prints `-nan` or "division by zero" | Empty input or no matching lines | `if (n > 0)` before dividing |
| Output order changes between machines | `for (k in a)` order is unspecified | Pipe to `sort` |
| `function asorti never defined` / `strftime` unknown | gawk-only function under mawk | Use `sort`, or call `gawk` explicitly and depend on it |
| Join prints nothing | Files in the wrong order (`NR==FNR` must be the lookup file), different separators, or keys with spaces/CR | Lookup file first; same `-F`; clean keys |
| Join treats every line as the first file | First file is empty | Check it is non-empty, or use `FILENAME == ARGV[1]` |
| Number prints as `4.7e+02` | `print` uses `OFMT` | `printf "%.1f"` |
| Nothing appears when used with `tail -f` | mawk buffering | `mawk -W interactive`, or `fflush()` after `print` (C06-L13) |

## 10. Best practices

- Quote awk programs with single quotes; move anything longer than a few lines to a commented `.awk` file or a clearly delimited block.
- Pass every external value with `-v` (or `ENVIRON`); never build awk code from shell strings.
- Set the separator explicitly when the format has one; check `NF` on real data.
- Aggregate money in integer cents and other quantities in their smallest unit; format only at the end.
- Use `printf` with explicit widths and decimals for reports, and `sort` for order.
- Write POSIX awk; if you need gawk features, call `gawk` by name and document the dependency.
- Test reports against an independent calculation (a spreadsheet, Python, or hand-counted small sample).
- Reach for Python (C05) when you need real CSV parsing, dates, JSON, or more than one screen of logic.

## 11. Knowledge check

1. What does `awk -F: '$3 >= 1000 { print $1 }' /etc/passwd` print?
2. Explain the difference between `NR` and `FNR`, and why `NR == FNR` identifies the first file.
3. Write an awk command that prints the average of the last field of `access.log` (request time in seconds) with three decimals, and prints `no data` for an empty file.
4. Why can `awk "{ if (\$3 > $limit) print }" file` be dangerous, and what is the safe form?
5. A report script works on rocky1 but on ubu1 prints `function asort never defined`. Explain and give two fixes.
6. What is printed by `printf 'x 5\ny 7\nx 3\n' | awk '{ s[$1] += $2 } END { for (k in s) print k, s[k] }' | sort`?
7. Your join `awk -F, 'NR==FNR {p[$1]=$2; next} {print $1, p[$1]}' orders.csv prices.csv` prints prices as empty. What is wrong?
8. Why does `awk '{ print $1 }' data.csv` print whole lines of a comma-separated file, and what do you change?

## 12. Practical assignment

**Task: per-hour error report.** Write `hourly.sh LOGFILE` that, using awk, prints one line per hour present in an orders-api log (format as in LAB12's `app.log`):

```text
hour   requests  errors  error_pct   slow  p_max_ms
08         2628      81       3.1%    137      2956
```

1. `hour` comes from the timestamp (characters 12-13); `errors` counts lines whose `status=` is 5xx (not the level field); `p_max_ms` is the maximum latency that hour.
2. Lines that are not request lines (no `status=` field) are skipped and counted; their count is printed on standard error at the end as `skipped N lines`.
3. Hours appear in ascending order; columns are aligned with `printf`.
4. The script takes the 5xx threshold as an option `-t 500` (default 500 ms) for an extra column `slow` (requests over the threshold), passed into awk with `-v`.
5. Output is identical under mawk and gawk; the script passes ShellCheck and exits 2 on usage errors.

**Acceptance criteria:** on the LAB12 data, totals over all hours equal 5,000 requests and the skipped count is 2; error counts match `grep -cE 'status=5[0-9]{2} '` on the same file.

Hints: [`../exercises/L12_hints.md`](../exercises/L12_hints.md) · Reference solution: [`../exercises/L12_solution.md`](../exercises/L12_solution.md) · Knowledge-check answers: [`../exercises/L12_answers.md`](../exercises/L12_answers.md)

## 13. Lesson summary

- awk splits records into fields (`$1..$NF`) by `FS` - by default runs of blanks - and runs `pattern { action }` rules on each record.
- `BEGIN` and `END` run before and after the input; counters and sums need no declaration.
- Associative arrays aggregate per key; `for (k in a)` order is unspecified, so sort the output.
- `printf` gives stable, aligned output; avoid `print` for computed numbers in reports.
- `-v name="$value"` passes shell values safely; never splice shell strings into awk code.
- `NR == FNR { ...; next }` builds a lookup from the first file for a two-file join.
- Ubuntu's awk is mawk, Rocky's is gawk; write POSIX awk or call `gawk` explicitly.
- `-F,` does not understand quoted CSV.

## 14. Further learning

Optional. This lesson is complete without these.

- [The Linux Command Line (William Shotts)](https://linuxcommand.org/) (William Shotts, LinuxCommand.org): further text-processing examples that combine awk with the tools from C06-L10.
- [The Missing Semester of Your CS Education](https://missing.csail.mit.edu/) (MIT CSAIL): the data-wrangling lecture uses awk for quick statistics on a real log.
- [Learn X in Y Minutes (YAML, JSON, Bash, Python, Go, HCL and more)](https://learnxinyminutes.com/) (community): its awk page is a compact syntax tour to keep beside you.
