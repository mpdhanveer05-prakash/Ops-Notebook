# C06-LAB05 Build bb-logs, a log query CLI

> Lesson: [C06-L05 Functions, arguments and command-line interfaces](../../lessons/L05_Functions_Arguments_And_Command_Line_Interfaces.md) · Tier: `local-vm` · Cost: free · About 75 minutes · Status: draft (scripts run in Git Bash on the author's workstation; not yet run on the course VMs or in CI)

## Objective

Turn the C06-LAB04 error counter into **`bb-logs`**, a real command-line tool with options `--since DATE`, `--level LEVEL`, `--service NAME`, `--format text|csv`, `-h` and `-V`, and put shared helpers in `lib/common.sh`. Success: the harness runs 15 invocations, including invalid ones, and every output, stderr message and exit code is right.

## Environment and cost

ubu1 (Ubuntu Server 24.04 LTS, Bash 5.2). Free. Work in `~/c06-lab05`. No `sudo`.

## Prerequisites

- C06-L05; C06-LAB04 (or at least its `count_file` idea).

## Tools and versions

| Tool | Version written against | Notes |
|---|---|---|
| GNU Bash | 5.2 | `%(...)T` in printf, `mapfile`, `${v^^}` |
| gzip | 1.12 | |
| ShellCheck | 0.9.0 | run with `-x` to follow `source` |

## The specification

```text
usage: bb-logs [-s DATE] [-l LEVEL] [-n SERVICE] [-f text|csv] DIR
       bb-logs -h | -V
```

| Option | Meaning |
|---|---|
| `-s DATE`, `--since DATE`, `--since=DATE` | Only lines whose date (first 10 characters of the timestamp) is on or after `DATE` (`YYYY-MM-DD`) |
| `-l LEVEL`, `--level LEVEL`, `--level=LEVEL` | Only lines with this level; `DEBUG`, `INFO`, `WARN` or `ERROR`, accepted in any letter case |
| `-n NAME`, `--service NAME`, `--service=NAME` | Only lines from this service (third field) |
| `-f FMT`, `--format FMT`, `--format=FMT` | `text` (default): the line as `ts level service message`; `csv`: a header `timestamp,level,service,message`, then rows with the message in double quotes (inner quotes doubled) |
| `-h`, `--help` | Usage, exit 0 |
| `-V`, `--version` | `bb-logs VERSION`, exit 0 |
| `--` | End of options |

- `DIR` is required: reads `DIR/*.log` and `DIR/*.log.gz` in byte order of the name.
- **Exit codes:** 0 at least one line printed; 1 no matching lines (and no output except a CSV header); 2 usage error (unknown option, missing value, invalid date/level/format, wrong number of operands); 3 `DIR` missing/unreadable or contains no logs.
- All messages go to **stderr**, prefixed `bb-logs:`; an unknown option message names the option.
- `lib/common.sh` holds at least `warn`, `die` and `read_log`, is sourced by `bb-logs` relative to the script's own location, and refuses to run when executed directly (non-zero exit).
- `shellcheck -x bb-logs lib/common.sh` reports nothing.

## What you will build (sketch)

```text
~/c06-lab05/
├── bb-logs            parse -> validate -> collect files -> filter < <(read_log ...) -> exit 0/1
├── lib/common.sh      log  warn  die  read_log  csv_field   (+ BASH_SOURCE guard)
└── logs/              the same generated week of logs as C06-LAB04
```

## Steps

1. **Prepare:** `bash setup.sh`.
2. **Library first.** Write `lib/common.sh` with the guard (lesson 4.8), `warn`, `die STATUS MESSAGE`, `read_log FILE` and optionally `log` and `csv_field`. Test: `bash lib/common.sh; echo $?` must print the guard message and a non-zero status.
3. **Header and constants** in `bb-logs`: usage, options, the exit-code table; `readonly PROG VERSION EXIT_*`.
4. **Source the library** by the script's path: `here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"` and `source "$here/lib/common.sh"`.
5. **Parser:** the `while (($#)); case $1` loop with every form of each option, `need_value`, `--`, `-*)` and `*)`.
6. **Validation** in one block after the loop: date regex, level list (upper-case the value with `${level^^}`), format list, readable directory.
7. **Filter:** a function that reads lines from stdin with `while IFS=' ' read -r ts level service message || [[ -n $ts ]]`, applies the three filters, prints in the chosen format and counts matches. Feed it with `filter < <(for f in "${files[@]}"; do read_log "$f"; done)` so the count survives.
8. **Try it:** `./bb-logs -l error -n orders -s 2026-11-07 logs; echo $?` should print two lines and `0` (lesson section 7.3 shows the expected output).
9. **Check:** `bash check.sh`.

## Validation

`check.sh` generates fresh logs in a temporary directory and runs these invocations (expected line counts are computed independently with `awk`):

| # | Invocation | Expected |
|---|---|---|
| 1-3 | `-V`, `-h`, `--help` | exit 0; version line; usage text |
| 4 | no arguments | exit 2, message on stderr only |
| 5 | `--bogus DIR` | exit 2, stderr names `--bogus` |
| 6-8 | `-l FATAL`, `--since 2026-13`, `--format xml` | exit 2 |
| 9 | missing directory | exit 3 with a message |
| 10 | `-l ERROR DIR` | exit 0, 26 lines |
| 11 | `--level=error --service orders DIR` | exit 0, 9 lines |
| 12 | `--since 2026-11-07 -l WARN DIR` | exit 0, correct count |
| 13 | `-f csv -l ERROR DIR` | header + 26 well-formed rows |
| 14 | `-n nosuchservice DIR` | exit 1, no output |
| 15 | `-s` (no value) | exit 2 |

Then it checks the library guard, the `source` line and ShellCheck. A full pass ends with `All checks passed.` Test another copy with `LAB05_DIR=/path/to/folder bash check.sh`.

## Troubleshooting

| Symptom | Cause | Fix |
|---|---|---|
| Case 14 exits 0 | Exit status not based on the match count, or the count was lost in a piped loop | Count in the current shell; `exit 1` when 0 |
| Case 15 hangs or loops | `shift 2` with one argument fails and the loop repeats | `need_value` before shifting |
| Case 11 prints 0 lines | Level compared without upper-casing | `want_level=${2^^}` |
| `lib/common.sh: No such file` from the harness | Sourced relative to the current directory | Source via `BASH_SOURCE[0]` |
| ShellCheck SC1091 | ShellCheck cannot find the library | `# shellcheck source=lib/common.sh` above `source` |
| CSV check fails | Message not quoted, or quotes not doubled | `csv_field` helper |

## Cleanup

```bash
bash cleanup.sh
bash check.sh --cleaned
```

## Stretch goals

- Add `--until DATE` and `--count` (print only the number of matches).
- Add grouped short options with `getopts` for the one-letter forms.
- Install it for your user: `ln -s ~/c06-lab05/bb-logs ~/.local/bin/bb-logs` and check that sourcing still works through the symlink (hint: `readlink -f`).
