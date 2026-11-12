# C06-LAB04 Batch-process a week of logs

> Lesson: [C06-L04 Loops and reading input safely](../../lessons/L04_Loops_And_Reading_Input_Safely.md) · Tier: `local-vm` · Cost: free · About 45 minutes · Status: draft (scripts run in Git Bash on the author's workstation; not yet run on the course VMs or in CI)

## Objective

A generator creates a week of daily Brewbase log files: two gzip-compressed, two with spaces in their names, one without a trailing newline, and some INFO messages that mention the word "ERROR". Write `count-errors.sh DIR`, which counts the lines whose **level field** is `ERROR` per file and in total, keeping the total in a variable outside the loop. Success: your output matches the provided expected report exactly.

## Environment and cost

ubu1 (Ubuntu Server 24.04 LTS, Bash 5.2). Free. Files only in `~/c06-lab04` and in temporary directories the checker removes. No `sudo`.

## Prerequisites

- C06-L04, sections 4.3-4.7 and 7.6.
- ShellCheck installed.

## Tools and versions

| Tool | Version written against | Notes |
|---|---|---|
| GNU Bash | 5.2 | `mapfile`, process substitution |
| gzip | 1.12 | `gzip -dc` decompresses to stdout |
| GNU coreutils `sort` | 9.4 | used with `LC_ALL=C` |
| ShellCheck | 0.9.0 | |

## The specification

1. `count-errors.sh DIR` reads every `*.log` and `*.log.gz` file directly in `DIR`.
2. A line counts if its **second whitespace-separated field** is exactly `ERROR` (format: `2026-11-02T08:15:03Z ERROR orders message ...`).
3. Output, one line per file in byte order of the file name (`LC_ALL=C`): `NAME<TAB>COUNT`, then `TOTAL<TAB>N`. Nothing else on standard output.
4. The total is computed in the script's own shell, not in a subshell.
5. No argument, or `DIR` not a directory: usage on stderr and a non-zero exit. ShellCheck clean; no `ls` parsing.

## What you will build (sketch)

```text
~/c06-lab04/logs/                                  count-errors.sh ~/c06-lab04/logs
  brewbase 2026-11-04 (rotated).log                brewbase 2026-11-04 (rotated).log   3
  brewbase-2026-11-02.log                          brewbase-2026-11-02.log             3
  brewbase-2026-11-03.log.gz         ──────▶       brewbase-2026-11-03.log.gz          5
  brewbase-2026-11-05.log  (no final newline)      brewbase-2026-11-05.log             3
  brewbase-2026-11-06.log.gz                       brewbase-2026-11-06.log.gz          6
  brewbase-2026-11-07 old.log                      brewbase-2026-11-07 old.log         2
  brewbase-2026-11-08.log                          brewbase-2026-11-08.log             4
                                                   TOTAL                              26
```

## Steps

1. **Prepare:** `bash setup.sh`. Look at the data: `head -3 ~/c06-lab04/logs/brewbase-2026-11-02.log`, `gzip -dc ~/c06-lab04/logs/brewbase-2026-11-03.log.gz | head -3`, and `tail -c 40 ~/c06-lab04/logs/brewbase-2026-11-05.log | od -c` (no `\n` at the end).
2. **See the traps:** `grep -c ERROR ~/c06-lab04/logs/*.log` gives 6 for `brewbase-2026-11-02.log`, but the expected report says 3. Find the three lines that mention ERROR without being errors: `grep ERROR ~/c06-lab04/logs/brewbase-2026-11-02.log | grep -v 'Z ERROR '`.
3. **Write a function** `count_file FILE` that reads the file (or `gzip -dc` output for `.gz`) with `while IFS=' ' read -r ts level rest || [[ -n $ts ]]` and prints the count.
4. **Loop over the files** with a glob (`"$dir"/*.log "$dir"/*.log.gz`), sorted by name in byte order, print each count, and add it to `total`.
5. **Compare:** `diff <(~/c06-lab04/count-errors.sh ~/c06-lab04/logs) ~/c06-lab04/expected-report.txt && echo SAME`.
6. **Check:** `bash check.sh`.

## Validation

`check.sh` regenerates the logs in a temporary directory, runs your script and compares the output byte for byte with `files/expected-report.txt`. On a mismatch it shows the `diff` and a hint (for example about the unterminated last line or a lost total). It also runs the script from `/` on a directory whose path contains a space, checks the usage error, checks that `ls` is not parsed, and runs ShellCheck. A full pass ends with `All checks passed.`

## Troubleshooting

| Symptom | Cause | Fix |
|---|---|---|
| `brewbase-2026-11-05.log 2` instead of 3 | Last line has no newline | `\|\| [[ -n $ts ]]` after `read` |
| Counts too high (6 for 11-02) | Counted the word ERROR anywhere | Compare the level field only |
| `TOTAL 0` | Total updated in a piped loop | Process substitution or a plain `for` loop |
| Files with spaces missing or `No such file` | Unquoted expansion or `ls` | Glob loop and `"$f"` |
| Order differs from expected | Locale sorting | `LC_ALL=C` for globbing/sort |
| Binary garbage counted for `.gz` | Read the compressed bytes | `gzip -dc -- "$file"` |

## Cleanup

```bash
bash cleanup.sh
bash check.sh --cleaned
```

## Stretch goals

- Add a `--level LEVEL` option (C06-L05 builds a full CLI from this script).
- Count per service as well, using an associative array keyed by `service`.
- Time your script and `zgrep -c ' ERROR '` on a 100 MB log; which would you use for big files?
