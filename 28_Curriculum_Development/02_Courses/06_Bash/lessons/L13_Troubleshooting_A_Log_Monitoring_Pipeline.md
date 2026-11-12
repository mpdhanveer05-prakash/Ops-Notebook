---
id: C06-L13
course: C06
module: C06-M4
title: Troubleshooting a log-monitoring pipeline
level: intermediate
type: hands-on
estimated_minutes: 120
prerequisites: [C06-L12, C06-L07]
environment: local-vm
cost: "Free"
tools: ["ubu1: Ubuntu Server 24.04 LTS (C02-L02); rocky1 works the same", "GNU grep, coreutils (tail, sort, uniq, stdbuf, od)", "gawk 5.x; mawk for comparison", "util-linux logger and journalctl (systemd)", "ShellCheck"]
diagrams: []
labs: [C06-LAB13]
browser: {runtime: linux, mode: full}
deprecations: []
status: draft
last_reviewed: 2026-11-12
validated_on: null
---

# Troubleshooting a log-monitoring pipeline

## 1. Lesson introduction

On Friday evening Brewbase's orders API failed for twelve minutes. Customers noticed; the on-call engineer did not, because the alert never fired. On Monday the team looks at `bb-monitor`, a small script that follows the edge log and should log an error when more than 5% of requests in a minute fail. It has been "running" for months. It has never sent a single alert, and nobody knew, because a monitor that sees nothing looks exactly like a system with nothing wrong.

Text pipelines fail this way. A compiler would reject a broken program; a pipeline with a wrong regex, the wrong separator or a buffering problem runs happily and produces **nothing** - or a wrong number - with exit status 0. Every tool did what it was told.

This lesson is about finding those silent failures. You will meet the usual suspects - regex flavour mismatches, locale effects, field-separator errors, Windows line endings, grep's exit status under strict mode, and buffering in live pipelines - and a method for proving a fix: a regression sample that failed before and passes after.

**The problem this lesson solves:** you will diagnose text pipelines that silently produce wrong or empty results, stage by stage, and prove your fix with input that previously failed.

## 2. Prerequisites

- Regex dialects, especially why `\d` fails in ERE (C06-L09).
- grep options and exit statuses; sort, uniq, locale (C06-L10).
- awk fields and separators (C06-L12).
- Strict mode (`set -euo pipefail`) and its pitfalls (C06-L07).
- `logger` and `journalctl` for the system journal (C02-L12).

**Self-check:** what is the exit status of `grep -c x <<< 'abc'`, and what does it print? (It prints `0` and exits 1.)

## 3. Learning objectives

By the end of this lesson you can:

1. Diagnose text pipelines that silently produce wrong or empty results.
2. Identify regex flavour mismatches, locale effects, field-separator errors and line-ending problems in a pipeline.
3. Reason about grep exit codes under set -e and pipefail.
4. Prove a fix with sample input that previously failed.

## 4. Conceptual explanation

### 4.1 Why pipelines fail silently

Each stage in a pipeline sees only its input. If stage 2 discards every line because of a wrong pattern, stage 3 receives nothing, computes nothing, and exits 0. The pipeline as a whole reports success - with `pipefail`, it reports the status of the rightmost failing stage, and "found nothing" is not a failure for most tools. The symptom you see at the end (no alert, a count of 0, an empty report) says nothing about *where* the data was lost.

The method that works is the same as for a network (C04) or a service (C02): **follow the data**. Feed known input, look at the output of each stage in turn, and find the first stage whose output is not what you expect. Everything after it is innocent until proven guilty.

### 4.2 The usual suspects

**1. Regex flavour.** `\d`, `\w`, `\s`, lazy quantifiers and lookaround are PCRE. In `grep -E`, `sed -E` and awk they are not errors: `\d` becomes a plain `d` (grep 3.8+ warns `stray \ before d` on stderr; older versions and awk may say nothing). Similarly, an unescaped `.` silently matches too much, and a greedy `.*` swallows the field you wanted (`status=.* ` runs to the *last* space on the line).

**2. Locale.** `sort`, `uniq`, `comm`, `join`, character ranges like `[a-z]` and even what counts as a "character" depend on `LC_ALL`/`LC_COLLATE`/`LANG`. A cron job (C06-L17) runs with a different environment from your terminal; a container may have `C.UTF-8` while your VM has `en_US.UTF-8`. Results: different ordering, `comm`/`join` complaining "not in sorted order" or silently missing matches, and `uniq` merging or splitting lines differently. Set `LC_ALL=C` at the top of processing scripts.

**3. Field separators.** awk's default splits on runs of spaces *and* tabs. On a tab-separated file whose fields contain spaces (a request like `GET /api/orders HTTP/1.1`), the field numbers shift: `$5` is no longer the fifth tab-separated column. `cut -d' '` with double spaces creates empty fields. The fix is to state the separator: `awk -F'\t'`, `cut -f` (tab is cut's default), `sort -t$'\t'`.

**4. CRLF line endings.** Files written on Windows - or by a Windows host shipping logs - end lines with carriage return + line feed (`\r\n`, C01-L13). Linux tools treat `\r` as part of the last field. `503\r` does not match `^5[0-9][0-9]$`; `$NF + 0` still works numerically, but string comparisons, anchored regexes and `sort -u` all break. Symptoms are invisible in a terminal, because `\r` just moves the cursor. Make it visible with `cat -A` (shows `^M$`), `od -c` (shows `\r \n`) or `file` ("with CRLF line terminators"). Fix with `tr -d '\r'`, `sed 's/\r$//'` or `sub(/\r$/, "")` in awk.

**5. grep's exit status under strict mode.** `set -e` stops a script when a command fails; `grep` "fails" with status 1 when it finds nothing. `count=$(grep -c ERROR "$log")` or `grep -q pattern file && ...` as the last command of a function ends the script on a quiet day. With `pipefail`, a `grep` in the middle of a pipeline that finds nothing makes the pipeline fail. Use `if grep -q ...`, or `|| [[ $? -eq 1 ]]` to accept "no match" while keeping real errors (status 2) fatal (C06-L10, C06-L07).

**6. Buffering in live pipelines.** C programs using standard I/O write to a terminal line by line, but to a **pipe** in blocks (typically 4-64 KiB). In `tail -F log | grep ... | awk ...`, grep may hold hundreds of lines before passing any on - fine for a file, fatal for a monitor that must react to the next line. Fixes, per tool:

| Tool | Line-buffered output |
|---|---|
| grep | `--line-buffered` |
| sed | `-u` (GNU, unbuffered) |
| awk | `fflush()` after `print` (POSIX since 2024, supported by gawk and mawk); `mawk -W interactive` |
| most other coreutils-style programs | `stdbuf -oL command` (works for programs using C stdio with default buffering) |
| Python | `python3 -u` or `flush=True` |

`tail -f` itself writes as soon as it reads. The last stage writing to a terminal is line-buffered automatically, which is why a pipeline "works when I test it by hand with output to the screen" and fails when its output goes into another pipe.

### 4.3 Diagnosing stage by stage

A practical routine:

1. **Reproduce with a file, not live input.** Capture or construct a small input that should trigger the behaviour. `tail -F` can wait; first make `cat sample | stage1 | stage2 ...` work.
2. **Cut the pipeline.** Run `stage1` alone and count its output (`| wc -l`), then `stage1 | stage2`, and so on. The first stage whose count drops to 0 (or to the wrong number) is your suspect.
3. **Look at bytes, not glyphs.** `cat -A`, `od -c | head` or `sed -n l` reveal tabs (`^I`, `\t`), CRs (`^M`, `\r`), non-breaking spaces and BOMs.
4. **Check the environment.** `locale`, `command -v awk; readlink -f "$(command -v awk)"`, `grep --version`. Compare with the machine where it works (C06-L21 automates this).
5. **Trace the script.** `bash -x` shows the exact commands and values; ShellCheck catches quoting and some status problems (it does *not* catch `\d` in a grep pattern).
6. **Check stderr.** `2>/dev/null` in a pipeline hides the one message that would have told you (`stray \ before d`, `No such file`). Remove it while debugging.

### 4.4 Proving the fix: regression samples

A fix you cannot demonstrate is a guess. Before changing code, save the input that exposed the problem - the CRLF lines from the Windows host, the minute with 20% errors - as a **regression sample** next to the script, with the expected result (for the monitor: exactly one alert). Run it *before* the fix to see it fail, and after to see it pass. Keep it: the next person who "simplifies" the regex runs the samples and learns immediately if they broke something. C06-L20 turns such samples into automated bats tests.

A good regression set has three kinds of input: **positive** (should trigger), **negative** (should not - normal traffic, a borderline exactly at the threshold), and **odd but valid** (CRLF lines, extra spaces, a stack trace in the middle).

### Key terms

- **Silent failure:** wrong or empty output with a success exit status.
- **Stage isolation:** running a pipeline prefix by prefix to find where data is lost.
- **CRLF:** Windows line ending `\r\n`; the `\r` sticks to the last field.
- **Block buffering / line buffering:** output collected in blocks (to pipes) vs flushed per line (to terminals).
- **Regression sample:** saved input that once exposed a bug, with its expected result.

## 5. Architecture and working principles

### 5.1 The bb-monitor pipeline

```text
edge hosts --(TAB-separated lines; the Windows host writes CRLF)--> /var/log/brewbase/edge.log
                                                                          |
   tail -n 0 -F  ->  grep -E (keep lines starting with a date)  ->  gawk (count per minute, print
   (new lines)       [buffers in blocks when writing to a pipe]      minutes over 5%, fflush)
                                                                          |
                                                    while read ... ; do logger -p user.err ...; done
                                                                          |
                                                          journal: journalctl -t bb-monitor -p err
```

Each arrow is a pipe, and each stage is a separate process started at the same time. A minute is judged when the first line of the *next* minute arrives - so the alert for 13:01 appears when the first 13:02 line is read. In the lab, a test hook (`BB_ALERT_FILE`) writes alerts to a file instead of the journal so the checker can count them; the production path uses `logger`.

### 5.2 Where each class of fault bites

| Stage | Fault | What you observe |
|---|---|---|
| startup (`grep -c`) | exit 1 under `set -e` when the log has no 5xx yet | script exits immediately, no message if stderr is discarded |
| `grep -E` | `\d` in ERE | zero lines pass; no error |
| `grep` to pipe | block buffering | lines arrive at awk minutes later, or never if traffic is low |
| `gawk` fields | default FS on TAB data with spaces in fields | wrong column tested; error count always 0 |
| `gawk` match | `\r` at end of line | anchored status match fails only for one host's lines |

### 5.3 Working principles

- Assume the data is lost somewhere; find *where* before asking *why*.
- Test with files first, live streams second.
- Make invisible characters visible.
- Fix one fault at a time and re-run the same sample after each fix - several faults can hide each other.
- A monitor must be tested for both directions: it fires on a burst, and it stays quiet on normal traffic.
- Keep the failing input as a regression sample.

## 6. Real-world engineering examples

Illustrative scenarios:

- **The midnight report with yesterday's numbers.** A cron job sorted IPs and used `comm` against a list of known clients. Run by cron, it used the C locale; run by hand, `en_US.UTF-8`. The known-client list had been sorted by hand, so under cron `comm` matched nothing and every client looked new. `LC_ALL=C` in the script, and sorting both inputs inside it, ended the confusion.
- **The disk alert that only worked in the terminal.** `tail -f syslog | grep 'No space' | while read ...; do notify; done` worked when tested with output to the screen and never when started from systemd: grep's output was now a pipe, block-buffered, and the few matching lines sat in its buffer. `--line-buffered` fixed it.
- **The Windows log shipper.** After a Windows-based payment gateway started forwarding logs, its errors never appeared in the error counts. `cat -A` showed `^M$` at every line end. The awk program now strips `\r` before matching.
- **The health check that died on success.** A script ran `grep -q 'degraded' status.txt` as the last command in a function under `set -e`. On healthy days grep returned 1, the function returned 1, and the script exited before writing its "OK" heartbeat - so monitoring reported the health check itself as dead.
- **The TSV export.** A data team switched an export from spaces to tabs because product names contained spaces. An awk report kept using the default separator and summed the wrong column for weeks; values were plausible, so nobody noticed until finance compared totals.

## 7. Technical demonstration

On ubu1 or rocky1, after `bash setup.sh` from LAB13 (which installs the broken monitor in `~/c06-lab13` and a sample `samples/edge-sample.log`: 30 lines for 13:00 with one 503, a stack-trace line, 30 CRLF lines from the Windows host for 13:01 with six 503s, and one 13:02 line). The diagnosis below follows section 4.3. Line counts were run with GNU grep and gawk; the CR-related outputs in 7.4 were computed by hand for Linux, because the Windows test machine's tools strip CRs on input (a reminder that environment matters).

```bash
cd ~/c06-lab13
export LC_ALL=C
wc -l samples/edge-sample.log
```

```text
62 samples/edge-sample.log
```

### 7.1 Stage 0: does the script even start?

```bash
: > test.log
BB_ALERT_FILE=alerts.txt bash monitor.sh test.log; echo "exit=$?"
```

```text
exit=1
```

No message at all: the startup line `existing=$(grep -c $'\t5[0-9][0-9]$' "$LOG")` found no 5xx in the empty log, grep exited 1, and `set -e` ended the script before the `echo`. Trace it to be sure:

```bash
bash -x monitor.sh test.log 2>&1 | tail -n 3
```

```text
+ THRESHOLD=5
++ grep -c $'\t5[0-9][0-9]$' test.log
+ existing=0
```

The trace stops after the assignment whose status was 1. Fix: `existing=$(grep -c ... "$LOG" || [[ $? -eq 1 ]])`.

### 7.2 Stage 1: the filter

```bash
grep -E '^\d{4}-\d{2}-\d{2}T' samples/edge-sample.log | wc -l
grep -E '^[0-9]{4}-[0-9]{2}-[0-9]{2}T' samples/edge-sample.log | wc -l
```

```text
grep: warning: stray \ before d
grep: warning: stray \ before d
grep: warning: stray \ before d
0
61
```

Zero lines left the filter. In the script the warnings went to the terminal where the monitor was started months ago - or, with `2>/dev/null` on the pipeline, nowhere. The POSIX-class version keeps the 61 request lines and drops the stack trace, as intended.

### 7.3 Stage 2: the fields

```bash
grep -E '^[0-9]{4}' samples/edge-sample.log | awk '{ print NF, $5 }' | sort | uniq -c
grep -E '^[0-9]{4}' samples/edge-sample.log | awk -F'\t' '{ print NF }' | sort | uniq -c
```

```text
     61 7 HTTP/1.1
```

```text
     61 5
```

With the default separator the request `GET /api/orders HTTP/1.1` became three fields, so `$5` was `HTTP/1.1` on every line and no status ever matched. With `-F'\t'` every line has five fields and `$5` is the status column.
### 7.4 Stage 3: invisible characters

```bash
sed -n '40p' samples/edge-sample.log | od -c | tail -n 3
grep -E '^[0-9]{4}' samples/edge-sample.log | awk -F'\t' '{ print $5 }' | sort | uniq -c | cat -A
```

```text
0000040   E   T       /   a   p   i   /   o   r   d   e   r   s       H
0000060   T   T   P   /   1   .   1  \t   2   8  \t   2   0   0  \r  \n
0000100
```

```text
     30 200$
     24 200^M$
      1 503$
      6 503^M$
```

Line 40 comes from the Windows host and ends in `\r \n`. All six 13:01 errors are `503\r`, which `/^5[0-9][0-9]$/` does not match: the burst minute counts 0 errors. Adding `{ sub(/\r$/, "") }` as the first awk rule removes the CR before fields are tested (changing `$0` re-splits the fields).

### 7.5 Stage 4: buffering, seen live

With fixes 1, 2, 4 and 5 applied but not the buffering fix, start the monitor and feed the sample into the log from a second terminal:

```bash
# terminal 1
: > test.log; rm -f alerts.txt
BB_ALERT_FILE=alerts.txt bash monitor.sh test.log
# terminal 2
cat samples/edge-sample.log >> test.log; sleep 3; cat alerts.txt
```

`alerts.txt` stays empty: the 61 matching lines (about 3 KB) sit in grep's output buffer, which is flushed only when it fills or grep exits. Stop the monitor, add `--line-buffered` to grep, repeat, and the alert appears within a second:

```text
5xx rate 6/30 in minute 2026-11-10T13:01 exceeds 5%
```

(6 of 30 is 20%; minute 13:00 had 1 of 30, 3.3%, and does not alert.)

### 7.6 The production alert

Without `BB_ALERT_FILE`, the same alert goes to the journal:

```bash
journalctl -t bb-monitor -p err --since '-10 min' -o short-iso
```

The line appears with the tag `bb-monitor` at priority `err`, where C02-L12's tools - and later a log shipper (C17) - can pick it up.

## 8. Hands-on lab

The full lab is in [`../labs/LAB13_The_Alert_That_Never_Fires/README.md`](../labs/LAB13_The_Alert_That_Never_Fires/README.md). Summary:

- **Objective:** a provided monitor script tails a Brewbase log and should raise an alert (a `logger` entry at priority `err`) when the 5xx rate exceeds 5% in a minute, but no alert ever fires. Find the five planted causes - regex flavour, tab separator, CRLF lines, buffering, grep exit status under `set -e` - fix them and add a regression sample.
- **Environment and cost:** ubu1 or rocky1 (tier `local-vm`); free; about 60 minutes. This is a **broken-start** lab: `check.sh` fails right after `setup.sh`.
- **You will:** reproduce the silence, follow the data stage by stage as in section 7, fix one fault at a time, and save `samples/regression.log` (tab-separated CRLF lines with a burst, plus one line of the next minute).
- **Validation:** `check.sh` starts your monitor on a fresh log and writes traffic into it while it runs: two error bursts (one from the Windows host), normal minutes and a borderline minute at exactly 5%. Each burst must produce exactly one alert, normal traffic none; it also replays your regression sample, checks that `\d` is gone and that real alerts still use `logger -p user.err -t bb-monitor`.

## 9. Common mistakes and troubleshooting

| Symptom | Cause | Fix |
|---|---|---|
| Script exits at once with status 1 and no message | `grep -c`/`grep -q` returned 1 under `set -e` | `\|\| [[ $? -eq 1 ]]` or `if grep -q` |
| Filter passes 0 lines; maybe `stray \ before d` | PCRE token in ERE | `[0-9]`, `[[:digit:]]` |
| Pattern matches everything | Unescaped `.` or greedy `.*` across fields | Escape dots; negated classes |
| Counts or order differ between cron and terminal | Locale | `export LC_ALL=C` at the top |
| Column numbers wrong, values plausible | Default FS on TAB data | `-F'\t'`; check `NF` |
| Only one host's lines are never counted | CRLF from that host | `cat -A`; strip `\r` |
| Works in the terminal, not in a pipe or service | Block buffering | `--line-buffered`, `fflush()`, `stdbuf -oL`, `sed -u` |
| Alert for a minute appears only when the next minute starts | By design: a minute is judged when it ends | Document it; or add a timer-based flush |
| Fixing one fault changes nothing | Several faults hide each other | Keep fixing stage by stage, rerun the same sample |
| Errors disappear | `2>/dev/null` on the pipeline | Remove it while debugging; log stderr in production |

## 10. Best practices

- Start text-processing scripts with `set -euo pipefail` *and* `export LC_ALL=C`, and handle grep's status 1 deliberately.
- Write POSIX regex for POSIX tools; test patterns against samples (C06-L09).
- Name the separator for every tool that splits fields.
- Normalise input at the edge: strip `\r`, reject or report malformed lines.
- In live pipelines, make every intermediate stage line-buffered.
- Do not throw away stderr; send it to the journal (`systemd` does this for services, C02-L11).
- Keep regression samples (trigger, no-trigger, odd-but-valid) next to the script and run them after each change (automate with bats, C06-L20).
- Test monitors end to end, including "stays quiet", and alert on the monitor's own absence (a heartbeat).

## 11. Knowledge check

1. A pipeline `grep -E 'latency=\d+' app.log | awk ...` prints nothing and exits 0. What is the first thing you check, and what is the fix?
2. Why might `sort | uniq -c` give different results when run by cron than in your terminal? How do you make it deterministic?
3. An awk script on tab-separated data uses `$4` for the status and always counts 0 errors, although `grep -c` finds hundreds. Name the likely cause and two ways to confirm it.
4. How do you make CR characters visible, and give two ways to remove them in a pipeline.
5. Given `set -euo pipefail`, which of these lines can end the script when there is no match? a) `if grep -q x f; then ...; fi` b) `n=$(grep -c x f)` c) `grep x f | wc -l` d) `grep -q x f || true`
6. Explain why `tail -f app.log | grep ERROR | while read -r l; do notify "$l"; done` may never call `notify` for a quiet service, and fix it.
7. What makes a good regression sample for a monitor, and why keep it after the bug is fixed?
8. Scenario: after fixing the regex in a monitor, still no alerts. Describe your next three diagnostic steps.

## 12. Practical assignment

**Task: harden a daily error digest.** You inherit `digest.sh`, which should email nothing and simply print the top five error messages of the day:

```bash
#!/usr/bin/env bash
set -euo pipefail
log=/var/log/brewbase/app.log
grep -E '\sERROR\s' "$log" | cut -d' ' -f4- | sort | uniq -c | sort -rn | head -5
```

It runs from cron, the log contains lines from a Windows service (CRLF), messages sometimes contain tabs, and on quiet days the cron job reports a failure.

1. Find every fault (there are at least four) and explain each in one sentence.
2. Write a fixed `digest.sh LOGFILE` that prints `no errors today` on a day without errors and exits 0, exits 2 when the file is missing, gives the same result in any locale, and treats `msg` and `msg\r` as the same message.
3. Create `samples/` with at least three files (errors with CRLF, a day without errors, messages differing only in case or trailing CR) and the expected output for each, plus a loop that compares actual and expected output.
4. ShellCheck-clean.

**Acceptance criteria:** all samples produce the expected output; a missing file exits 2 with a message on stderr; `LC_ALL=en_US.UTF-8` and `LC_ALL=C` runs print identical output.

Hints: [`../exercises/L13_hints.md`](../exercises/L13_hints.md) · Reference solution: [`../exercises/L13_solution.md`](../exercises/L13_solution.md) · Knowledge-check answers: [`../exercises/L13_answers.md`](../exercises/L13_answers.md)

## 13. Lesson summary

- Pipelines fail silently: each stage succeeds on whatever it receives. Find where data is lost by running the pipeline prefix by prefix with known input.
- Usual suspects: PCRE tokens in POSIX regex, unescaped dots and greedy `.*`; locale-dependent sorting; wrong field separators; CRLF line endings; grep's status 1 under `set -e`/`pipefail`; block buffering in live pipelines.
- Make bytes visible with `cat -A`, `od -c`, `sed -n l`; check `locale` and tool versions.
- Fix one fault at a time and rerun the same input.
- Prove the fix with a regression sample that failed before and passes after, and keep it.

## 14. Further learning

Optional. This lesson is complete without these.

- [Greg's Wiki BashGuide (with Bash FAQ & Pitfalls)](https://mywiki.wooledge.org/BashGuide) (Greg Wooledge and the #bash community): the Bash Pitfalls and FAQ pages cover `set -e` surprises and buffering in pipelines in depth.
- [explainshell](https://explainshell.com/) (Idan Kamara): useful to check exactly which options a long inherited pipeline uses.
- [The Art of Command Line](https://github.com/jlevy/the-art-of-command-line) (Joshua Levy and community): its "System debugging" and "Processing files and data" sections include locale and line-ending tips.
