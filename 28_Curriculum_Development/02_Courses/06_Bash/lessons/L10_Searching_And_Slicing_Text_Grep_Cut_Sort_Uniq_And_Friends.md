---
id: C06-L10
course: C06
module: C06-M4
title: Searching and slicing text - grep, cut, sort, uniq and friends
level: beginner
type: hands-on
estimated_minutes: 120
prerequisites: [C06-L09]
environment: local-vm
cost: "Free"
tools: ["ubu1: Ubuntu Server 24.04 LTS (C02-L02); rocky1 works the same", "GNU grep 3.11 / 3.6 (Rocky 9)", "GNU coreutils 9.4 (Ubuntu 24.04) / 8.32 (Rocky 9): cut, sort, uniq, tr, head, tail, wc, paste, join, comm", "util-linux column", "findutils (find, xargs), gzip (zgrep)", "python3 (lab log generator)"]
diagrams: [C06-D05]
labs: [C06-LAB10]
browser: {runtime: linux, mode: full}
deprecations: []
status: draft
last_reviewed: 2026-11-12
validated_on: null
---

# Searching and slicing text - grep, cut, sort, uniq and friends

## 1. Lesson introduction

The Brewbase front end served 200,000 requests yesterday. This morning the product lead asks four questions: which clients hit us hardest, how many requests failed, did failures cluster in one hour, and which pages are slow? There is no dashboard yet - only `/var/log/nginx/access.log` on ubu1.

You could open the file in an editor and scroll. You could copy it into a spreadsheet, if it fits. Or you could answer each question in a few seconds with a **pipeline**: a chain of small programs, each doing one job - search, cut out a column, sort, count - joined by `|`. That habit is one of the most valuable things an operations engineer has, because it works on any machine, on any text, during an incident, without installing anything.

C02-L05 introduced pipes and C02-L12 used `grep` on logs. This lesson makes you fluent: the grep options you will use weekly, grep's exit codes (which scripts get wrong constantly), the slicing and counting tools, the `sort | uniq -c | sort -rn` idiom, and searching across thousands of files safely with `find` and `xargs`.

**The problem this lesson solves:** you will turn questions about a log into reliable one-line pipelines, know why each stage is there, and use the results safely inside scripts.

## 2. Prerequisites

- Pipes, redirection, `cat`, `head`, `tail`, `less` and basic `grep` (C02-L05, C02-L12).
- Regular expressions in ERE: classes, anchors, quantifiers, `grep -E` (C06-L09).
- Exit statuses and `set -e` / `set -o pipefail` (C06-L03; strict mode in depth in C06-L07).
- File and log locations on Linux (C02-L04, C02-L12).

**Self-check:** what does `cmd1 | cmd2` connect, and what happens to `cmd1`'s error messages? (cmd1's standard output becomes cmd2's standard input; standard error still goes to the terminal.)

## 3. Learning objectives

By the end of this lesson you can:

1. Search files and trees with grep options for case, inversion, counts, context, file lists and fixed strings.
2. Use grep's exit status correctly in scripts, including the no-match case.
3. Build pipelines with cut, sort, uniq -c, tr, head, paste and column to answer questions about a log.
4. Combine find and xargs safely for searches across many files.

## 4. Conceptual explanation

### 4.1 The filter idea

Most tools in this lesson are **filters**: they read lines from standard input (or from files named as arguments), transform them, and write lines to standard output. Because they all speak "lines of text", you can join them in any order. Each stage should be simple enough that you can check it on its own - run the pipeline one stage at a time and look at the output before adding the next.

### 4.2 grep: select lines

`grep PATTERN FILE...` prints lines containing a match. The options you will use most:

| Option | Meaning |
|---|---|
| `-E` | ERE syntax (C06-L09); `-F` fixed string, no regex at all; `-P` PCRE |
| `-i` | ignore case |
| `-v` | invert: print lines that do *not* match |
| `-c` | print only the number of matching lines (per file) |
| `-n` | prefix each line with its line number |
| `-o` | print only the matched part, one per line |
| `-w` | match whole words only |
| `-x` | match whole lines only |
| `-l` / `-L` | print only the names of files that do / do not contain a match |
| `-r` / `-R` | search directories recursively (`-R` also follows symbolic links) |
| `--include='*.log'`, `--exclude-dir=.git` | restrict a recursive search |
| `-A n`, `-B n`, `-C n` | print n lines of context after, before, or around each match |
| `-H` / `-h` | always / never print the file name |
| `-q` | quiet: print nothing, only set the exit status |
| `-m n` | stop after n matching lines |

`-F` deserves a special mention: when the thing you search for is a literal (an order ID, an IP address, a user-agent string with dots and parentheses), `-F` removes every regex surprise and is faster. `grep -F '10.0.0.1'` cannot match `10a0b0c1`.

### 4.3 grep's exit status

grep reports through its exit status, and scripts depend on it:

| Status | Meaning |
|---|---|
| 0 | at least one line was selected |
| 1 | **no line was selected** - not an error, just "no" |
| 2 | an error occurred (missing file, bad regex, unreadable directory) |

Status 1 is the trap. Under `set -e`, a command that returns 1 stops the script, so `count=$(grep -c ERROR app.log)` *kills the script when there are no errors* - the happy path. Under `set -o pipefail`, a `grep` inside a pipeline that finds nothing makes the whole pipeline fail. Three correct patterns:

```bash
if grep -q 'ERROR' app.log; then echo "errors found"; fi      # if absorbs the status
count=$(grep -c 'ERROR' app.log || true)                     # accept 1; count is still printed ("0")
grep 'ERROR' app.log || [[ $? -eq 1 ]]                        # accept 1 but still fail on 2
```

The third form is the most precise: "no match" is fine, a real error still stops the script. `grep -c` prints `0` *and* exits 1 when nothing matches, which is why `|| true` keeps the output.

### 4.4 cut, tr and paste: slice and reshape

- **`cut -d DELIM -f LIST`** prints selected fields. `cut -d' ' -f1` is the first space-separated field; `-f2,5` and `-f3-` select several. The delimiter is a *single character*, and every occurrence counts: two spaces in a row create an empty field between them. `cut -c1-20` selects characters instead.
- **`tr SET1 SET2`** translates characters: `tr a-z A-Z`, `tr -d '\r'` (delete carriage returns), `tr -s ' '` (squeeze runs of spaces into one, which makes `cut` usable on space-aligned output), `tr ',' '\n'` (one item per line).
- **`paste`** joins files side by side, line by line: `paste -d' ' times paths` gives "time path" pairs. With `-s` it joins all lines of one file into one line: `paste -sd+ numbers | bc` adds a column.
- **`column -t`** aligns whitespace-separated output into a readable table (for humans, not for further processing).

Choosing a delimiter is about the *format*. NGINX's combined log has spaces inside quoted fields (the request and user agent), so `cut -d' '` works for fields before the first quote, and `cut -d'"'` splits the line into its quoted parts: field 2 is the request, field 3 holds the status and size, field 6 is the user agent.

### 4.5 sort and uniq: order and count

`sort` orders lines. Without options it compares text, character by character, using the current **locale**'s collation rules.

| Option | Meaning |
|---|---|
| `-n` | numeric (so 9 comes before 10) |
| `-r` | reverse |
| `-h` | human sizes: 12K < 900M < 1.5G |
| `-k 2,2` | sort by field 2 only (`-k2,2n` numeric on field 2; `-k1,1nr` numeric descending on field 1) |
| `-t ','` | field separator for `-k` (default: a run of blanks) |
| `-u` | output only the first of each run of equal lines |
| `-o FILE` | write the result to FILE (safe even when FILE is also the input) |

`-k 2` without an end means "from field 2 to the end of the line"; write `-k2,2` to mean exactly one field.

**Locale matters.** In a UTF-8 locale such as `en_US.UTF-8`, `sort` uses language collation: case and punctuation may be ignored at first, and the order differs from byte order. `LC_ALL=C sort` compares raw bytes: predictable everywhere and often several times faster on large files. Set `LC_ALL=C` for machine processing (counting, joining, `comm`); keep the user's locale only when the output is for people who expect dictionary order. C06-L13 shows a pipeline that broke because two machines had different locales.

`uniq` removes or counts **adjacent** duplicate lines - so its input must be sorted. `uniq -c` prefixes each line with its count; `uniq -d` prints only duplicated lines; `uniq -u` only unique ones.

The most-used idiom in log analysis:

```bash
... | sort | uniq -c | sort -rn | head
```

"Group equal values together, count each group, put the biggest counts first, show the top ten." Learn to type it without thinking.

### 4.6 head, tail, wc, comm and join

- `head -n 5`, `tail -n 5` - first or last lines; `tail -n +2` skips a header line; `tail -f` follows a growing file (C06-L13).
- `wc -l` counts lines, `wc -w` words, `wc -c` bytes. `wc -l < file` prints just the number.
- `comm` compares two **sorted** files: column 1 = only in the first, column 2 = only in the second, column 3 = in both. `comm -12 a b` prints lines common to both; `comm -23 a b` lines only in `a` (for example, "IPs seen yesterday but not today").
- `join` merges two **sorted** files on a common field, like a database join. `join -1 2 -2 2 a b` joins on field 2 of each. By default it prints only keys present in both; `-a 1 -e 0 -o 0,1.1,2.1` keeps unmatched keys from file 1 and fills the missing value with `0`.

### 4.7 Searching many files: grep -r, find and xargs

`grep -r PATTERN DIR` is enough for most searches. When you need `find`'s selection power - by age, size, owner or name - feed the files to grep with `xargs`, which turns input lines into command arguments.

File names can contain spaces and even newlines. The safe form passes names separated by the NUL byte, the one character a path can never contain:

```bash
find /var/log -name '*.log' -mtime -2 -print0 | xargs -0 grep -H 'timeout'
```

`-print0` writes NUL-separated names; `xargs -0` reads them. Without the pair, a file named `web 1.log` becomes two arguments, `web` and `1.log`. `find ... -exec grep -H 'timeout' {} +` is an equally safe alternative.

**Compressed logs:** rotated logs are often gzipped (`access.log.2.gz`, C02-L12). `zgrep` (from gzip) runs grep on them without unpacking; `zcat file.gz | ...` feeds any pipeline.

**ripgrep (`rg`):** a newer, very fast recursive searcher that skips `.gitignore`d and binary files by default. It is in the Ubuntu archive (`apt install ripgrep`); nice on workstations, but not installed on servers by default, so scripts should use grep.

### Key terms

- **Filter / pipeline:** a program that transforms lines from stdin to stdout / filters joined with `|`.
- **Field / delimiter:** a column in a line / the character that separates columns.
- **Exit status 1 (grep):** "no lines selected" - not an error.
- **Collation / `LC_ALL=C`:** the locale's ordering rules / byte order, predictable and fast.
- **Adjacent duplicates:** what `uniq` sees; hence `sort` first.
- **NUL-separated names:** `-print0` / `xargs -0`, the safe way to pass file names.

## 5. Architecture and working principles

### 5.1 Anatomy of a pipeline

```mermaid
%% C06-D05 Anatomy of a text-processing pipeline
flowchart LR
    IN["access.log<br/>200,000 lines"] --> G["grep -E '&quot; 5[0-9]{2} '<br/><b>select</b> rows<br/>2,928 lines"]
    G --> C["cut -d: -f2<br/><b>project</b> one field<br/>13, 13, 04 ..."]
    C --> S["sort<br/><b>group</b> equal values<br/>00 00 ... 23"]
    S --> U["uniq -c<br/><b>count</b> each group<br/>639 13"]
    U --> R["sort -rn | head -n 3<br/><b>rank</b> and trim"]
    R --> OUT["639 13<br/>118 14<br/>112 04"]
    G -. "exit 1 if no line matched" .-> PF{{"set -o pipefail:<br/>pipeline status = last non-zero stage"}}
    C -. "exit 0" .-> PF
    R -. "exit 0" .-> PF
```

*Figure C06-D05: Anatomy of a text-processing pipeline. Each stage does one job - select, project, group, count, rank - and the counts show how 200,000 lines shrink to three answers. Dotted arrows show the exit statuses that `pipefail` combines.*

1. `grep -E '" 5[0-9]{2} '` **selects** rows: only lines whose status (right after the closing quote of the request) is 5xx. 200,000 lines become 2,928.
2. `cut -d: -f2` **projects** one field. The timestamp `[10/Nov/2026:13:05:41 +0000]` contains colons, so field 2 is the hour.
3. `sort` **groups** equal hours next to each other - the precondition for step 4.
4. `uniq -c` **counts** each run of equal lines and prints `count hour`.
5. `sort -rn | head -n 3` **ranks** by count, numerically and descending, and keeps the top three: hour 13 had 639 errors, far above the ~100 of a normal hour.
6. Every stage also returns an exit status. With `set -o pipefail` the pipeline's status is that of the rightmost stage that failed, so a grep that matched nothing (status 1) is visible to the script instead of being hidden behind `head`'s 0.

*Alt text: A left-to-right flow of five stages. 200,000 access-log lines enter grep, which selects 2,928 lines with a 5xx status; cut extracts the hour field; sort groups equal hours; uniq -c turns each group into one "count hour" line; sort -rn and head put the busiest hours first. Below the stages, the exit status of each stage feeds pipefail, which makes the whole pipeline report the status of the rightmost stage that failed.*

### 5.2 How the stages run

All stages of a pipeline start **at the same time** as separate processes. The kernel connects them with pipes - small in-memory buffers (64 KiB by default on Linux). A stage blocks when its input pipe is empty or its output pipe is full, so data flows through in chunks and the whole file never has to fit in memory - except in `sort`, which must read everything before it can print the first line (GNU sort spills to temporary files for very large input).

Two consequences:

- **Put the cheapest, most selective stage first.** `grep` discarding 98% of lines early means later stages, especially `sort`, handle little data.
- **`head` can end a pipeline early.** When `head -n 5` exits, the stage before it gets `SIGPIPE` on its next write and stops. That is normal; under `pipefail` it can, rarely, make the pipeline status non-zero (141) - something C06-L07 discusses.

### 5.3 Working principles

- **Build left to right and look at every stage.** Add `| head` while developing.
- **Know your format before you cut.** Count the delimiters in a real line; quoted fields with spaces change the plan.
- **Use `LC_ALL=C`** for sorting and counting in scripts.
- **`sort` before `uniq`, and `sort` before `comm`/`join`.**
- **Treat grep status 1 as data, not as failure,** and keep status 2 fatal.
- **Pass file names with NUL separators.**

## 6. Real-world engineering examples

Illustrative scenarios:

- **Credential stuffing.** Security asks whether one client is hammering the login page. `grep -F '"POST /login ' access.log | cut -d' ' -f1 | sort | uniq -c | sort -rn | head` shows one address with thousands of attempts in an hour; the team rate-limits it at the proxy (C04).
- **Release comparison.** After a deploy at 14:00, an engineer counts 5xx per hour for the last day with the pipeline in Figure C06-D05 and shows that errors rose from about 100 to 600 per hour in the deploy hour. The rollback decision takes five minutes instead of an argument.
- **"Which servers still use the old endpoint?"** On a log host with one directory per server, `grep -rl --include='*.log' 'api-v1.brewbase' /srv/logs` lists the files; `cut -d/ -f4 | sort -u` turns them into a list of servers to migrate.
- **New clients today.** `comm -13 <(cut -d' ' -f1 yesterday.log | sort -u) <(cut -d' ' -f1 today.log | sort -u)` prints addresses seen today but not yesterday - a quick signal during a suspected attack.
- **The cron report that died silently.** A nightly script did `errors=$(grep -c ERROR app.log)` under `set -e`. On the first night with *no* errors the script exited at that line and the report was never sent. Section 4.3's patterns fix it.

## 7. Technical demonstration

Run on ubu1 (Ubuntu 24.04) or rocky1. The log comes from the lab's generator, so your numbers match these exactly: `bash ~/C06/labs/LAB10_Questions_For_The_Access_Log/setup.sh` (adjust the path to where you cloned the course) creates `~/c06-lab10/access.log`. Outputs below were produced with GNU grep and coreutils on that file. Set the locale once:

```bash
cd ~/c06-lab10
export LC_ALL=C
head -n 1 access.log
```

```text
198.51.100.229 - - [10/Nov/2026:00:00:00 +0000] "GET /api/menu HTTP/1.1" 200 1843 "-" "curl/8.5.0" 0.082
```

Fields, separated by spaces: client IP, two dashes, `[date:time`, `+0000]`, then the quoted request, status, size, quoted referrer, quoted user agent and the request time in seconds (a Brewbase addition to the standard format).

### 7.1 Top clients

```bash
cut -d' ' -f1 access.log | sort | uniq -c | sort -rn | head -n 3
```

```text
  39127 203.0.113.31
  19647 203.0.113.82
  14731 203.0.113.244
```

### 7.2 Status distribution, using the quotes as delimiter

`cut -d'"' -f3` is the text between the request's closing quote and the referrer's opening quote: ` 200 1843 `. Its second space-separated field is the status:

```bash
cut -d'"' -f3 access.log | cut -d' ' -f2 | sort | uniq -c | sort -rn
```

```text
 179536 200
   8004 304
   4985 404
   3975 201
   1351 502
   1183 500
    572 499
    394 503
```

The 5xx lines add up to 1351 + 1183 + 394 = 2928, which `grep -cE '" 5[0-9]{2} ' access.log` confirms.

### 7.3 Context, line numbers and fixed strings

```bash
head -n 1000 access.log > small.log
grep -n -B1 -A1 '" 503 ' small.log | head -n 3 | cut -c1-90
grep -cF 'curl/8.5.0' access.log
```

```text
416-203.0.113.31 - - [10/Nov/2026:00:02:59 +0000] "GET / HTTP/1.1" 200 32861 "-" "Mozilla/
417:203.0.113.82 - - [10/Nov/2026:00:02:59 +0000] "GET /api/orders HTTP/1.1" 503 21138 "-"
418-203.0.113.126 - - [10/Nov/2026:00:03:00 +0000] "GET /api/orders/1429 HTTP/1.1" 200 348
```

```text
12085
```

With `-n`, matching lines use `:` after the number and context lines use `-`. `-F` searches for the dots and slash literally.

### 7.4 Errors per hour, with totals, using join

```bash
join -1 2 -2 2 -a 1 -e 0 -o 0,1.1,2.1 \
  <(cut -d: -f2 access.log | sort | uniq -c) \
  <(grep -E '" 5[0-9]{2} ' access.log | cut -d: -f2 | sort | uniq -c) | sed -n '12,16p'
```

```text
11 8333 96
12 8334 105
13 8333 639
14 8333 118
15 8334 87
```

Each `<( )` is a process substitution: Bash runs the pipeline and passes its output as a file name. Both inputs are `count hour` lines sorted by hour; `join -1 2 -2 2` matches them on the hour, `-o 0,1.1,2.1` prints the hour, the total and the error count, and `-a 1 -e 0` would print `0` for an hour without errors. (The `sed -n` only trims the output for this page; sed is C06-L11.) Hour 13 stands out: 639 of 8,333 requests, about 7.7%.

### 7.5 The slowest requests with paste

The request time is the last field, but the user agent has a variable number of spaces, so `cut -d' '` cannot find it. `grep -o` with an end anchor can:

```bash
paste -d' ' <(grep -oE '[0-9]+\.[0-9]{3}$' access.log) <(cut -d'"' -f2 access.log | cut -d' ' -f2) \
  | sort -k1,1nr | head -n 3
```

```text
10.310 /api/inventory
9.997 /api/inventory
8.565 /api/inventory
```

`paste` glues line N of each input together, which is only correct because both inputs have exactly one line per log line. awk (C06-L12) does this more directly.

### 7.6 Sorting traps

```bash
printf '10\n9\n100\n' | sort | tr '\n' ' '; echo
printf '10\n9\n100\n' | sort -n | tr '\n' ' '; echo
printf 'disk 1.5G\nlogs 900M\ncache 12K\n' | sort -k2,2h
```

```text
10 100 9
9 10 100
cache 12K
logs 900M
disk 1.5G
```

Text order puts `100` before `9`; `-n` compares numbers; `-h` understands size suffixes.

### 7.7 Set comparisons with comm

```bash
printf 'a\nb\nc\n' > x; printf 'b\nc\nd\n' > y
comm -12 x y
comm -3 x y
```

```text
b
c
a
	d
```

`-12` hides columns 1 and 2, leaving lines in both files; `-3` hides the common column, leaving "only in x" (no indent) and "only in y" (indented by a tab).

### 7.8 grep exit statuses

```bash
grep -q 'zzz' access.log; echo "status $?"
grep 'zzz' no-such-file; echo "status $?"
n=$(grep -c 'zzz' access.log || true); echo "count=$n"
```

```text
status 1
grep: no-such-file: No such file or directory
status 2
count=0
```

### 7.9 Many files, awkward names

```bash
mkdir -p tree/'a b'
cp small.log tree/'a b'/'web 1.log'
gzip -c small.log > tree/old.log.gz
find tree -name '*.log' -print0 | xargs -0 grep -cH '" 502 '
zgrep -c '" 502 ' tree/old.log.gz
grep -rl --include='*.log' '" 502 ' tree
```

```text
tree/a b/web 1.log:5
5
tree/a b/web 1.log
```

The file name with two spaces survives because of `-print0` / `-0`. Try `find tree -name '*.log' | xargs grep -c '" 502 '` to see grep complain about `tree/a`, `b/web` and `1.log`.

## 8. Hands-on lab

The full lab is in [`../labs/LAB10_Questions_For_The_Access_Log/README.md`](../labs/LAB10_Questions_For_The_Access_Log/README.md). Summary:

- **Objective:** answer ten questions about a 200,000-line Brewbase access log with one-line pipelines - top client IPs, status distribution, total 5xx, errors and totals per hour, slowest requests, curl clients, distinct IPs, top 404 paths, POSTs to the orders API and top user agents.
- **Environment and cost:** ubu1 or rocky1 (tier `local-vm`); free; about 60 minutes.
- **You will:** run `setup.sh` (generates the log with a fixed seed and a starter `answers.sh` with one empty function per question), fill in each function using only grep, cut, sort, uniq, tr, head, tail, wc, paste, join, comm and column, and test as you go.
- **Validation:** `check.sh` runs each function with a five-second limit and compares its output (blanks normalised) with answers computed independently in Python.

**Browser practice:** the lab also runs in this lesson's in-browser Linux terminal, with the same check.

## 9. Common mistakes and troubleshooting

| Symptom | Cause | Fix |
|---|---|---|
| `uniq -c` shows the same value several times with small counts | Input not sorted; `uniq` only merges adjacent lines | `sort \| uniq -c` |
| Top list puts `9` above `10000` | Text sort | `sort -rn`, or `-k1,1nr` |
| `cut -d' ' -f5` gives an empty or wrong field | Multiple spaces (empty fields) or spaces inside quoted fields | `tr -s ' '` first, or cut on `"`; awk in C06-L12 |
| Counts differ between your laptop and the server | Locale collation in `sort`, `uniq`, `comm` | `export LC_ALL=C` in scripts |
| Script stops silently at `x=$(grep -c ...)` | grep exit status 1 under `set -e` | `\|\| true`, `if grep -q`, or `\|\| [[ $? -eq 1 ]]` |
| `xargs: unmatched single quote` or "No such file" for parts of names | Names with spaces or quotes split by xargs | `find -print0 \| xargs -0`, or `find -exec ... {} +` |
| `grep: Binary file app.log matches` | A NUL byte or invalid text in the file | `grep -a` to treat as text; check the encoding (C01-L13) |
| `comm` or `join` warns "file is not in sorted order" | Inputs sorted with a different locale or not at all | Sort both with `LC_ALL=C sort`, and run `comm`/`join` with the same locale |
| Pipeline is slow on a big file | `sort` on all lines before filtering; UTF-8 collation | Filter first; `LC_ALL=C`; `grep -F` for literals |
| `grep -r` searches `.git` or huge binaries | No exclusions | `--exclude-dir=.git --include='*.log'` |

## 10. Best practices

- Start every analysis script with `export LC_ALL=C`; say so in a comment.
- Prefer `grep -F` for literal strings and `grep -E` for patterns; anchor patterns to the field you mean.
- Build pipelines stage by stage, checking each with `head`.
- Filter early, sort late, and sort only once if you can.
- Handle grep's status 1 deliberately; never `|| true` a command whose status 2 you care about.
- Use `-print0`/`-0` or `-exec {} +` for file lists - always, not just when you think names are clean.
- Keep `column -t` and human sort orders for output meant for people.
- When a pipeline grows past one screen line or needs arithmetic, move it to awk (C06-L12) or a script.

## 11. Knowledge check

1. Which command prints the *names* of `.conf` files under `/etc/nginx` that contain `proxy_pass`?
   a) `grep -c proxy_pass /etc/nginx` b) `grep -rl --include='*.conf' proxy_pass /etc/nginx` c) `grep -rv proxy_pass /etc/nginx` d) `find /etc/nginx -name proxy_pass`
2. A script has `set -euo pipefail` and the line `n=$(grep -c 'ERROR' "$log")`. Describe what happens on a day with no errors, and give a fix that still stops the script if `$log` does not exist.
3. Explain why `cut -d' ' -f1 access.log | uniq -c | sort -rn | head` gives a wrong "top clients" list.
4. Write a pipeline that prints the five most requested paths in `access.log` with their counts.
5. Two machines run the same `sort | uniq -c` pipeline on the same file and get differently ordered output. What is the most likely cause and the fix?
6. What does `sort -t, -k3,3n orders.csv` do, and how does it differ from `sort -t, -k3n orders.csv`?
7. Why is `find /srv/logs -name '*.log' | xargs grep -l timeout` unsafe, and what is the safe version?
8. You have `ips-yesterday.txt` and `ips-today.txt`, one IP per line, unsorted. Print the IPs seen today but not yesterday.

## 12. Practical assignment

**Task: a daily traffic summary.** Write `traffic-summary.sh LOGFILE` for the Brewbase access log format that prints a short plain-text report:

1. Total requests and total 5xx responses, and the 5xx share as a percentage with one decimal (use `$(( ))` on scaled integers, or `bc` if installed).
2. The three busiest client IPs with counts, as an aligned table (`column -t`).
3. The hour with the most 5xx responses and its count.
4. The number of distinct paths requested (ignore query strings: `/menu?x=1` counts as `/menu`).
5. Works with `set -euo pipefail` even on a log with no 5xx at all, exits 2 with a usage message when the argument is missing or unreadable, and passes ShellCheck.

**Acceptance criteria:** on the lab's generated log the report shows 200000 requests, 2928 5xx (1.5%), top IP `203.0.113.31` with 39127 requests, and hour 13 with 639 errors; on a log with no errors it prints 0 and does not crash.

Hints: [`../exercises/L10_hints.md`](../exercises/L10_hints.md) · Reference solution: [`../exercises/L10_solution.md`](../exercises/L10_solution.md) · Knowledge-check answers: [`../exercises/L10_answers.md`](../exercises/L10_answers.md)

## 13. Lesson summary

- Text tools are filters; pipelines join them into answers. Check every stage.
- grep selects lines: `-E -F -i -v -c -n -o -l -r -w -A/-B/-C --include`. Its exit status is 0 (match), 1 (no match - not an error) and 2 (error); handle 1 deliberately under `set -e` and `pipefail`.
- `cut` projects fields by a single-character delimiter; `tr` translates, deletes and squeezes characters; `paste` glues files side by side; `column -t` aligns for humans.
- `sort` orders (`-n -r -h -k -t -u`); `uniq` needs sorted input; `sort | uniq -c | sort -rn | head` is the counting idiom.
- `LC_ALL=C` makes sorting predictable and fast.
- `comm` and `join` combine sorted files.
- Search many files with `grep -r --include`, or `find -print0 | xargs -0 grep`; use `zgrep` for compressed logs.

## 14. Further learning

Optional. This lesson is complete without these.

- [The Art of Command Line](https://github.com/jlevy/the-art-of-command-line) (Joshua Levy and community): its "Processing files and data" section lists many more pipeline idioms.
- [The Missing Semester of Your CS Education](https://missing.csail.mit.edu/) (MIT CSAIL): the "Data Wrangling" lecture builds pipelines on a real log step by step.
- [explainshell](https://explainshell.com/) (Idan Kamara): paste a long pipeline to see each option matched to its manual entry.
