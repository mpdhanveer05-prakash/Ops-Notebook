---
id: C06-L05
course: C06
module: C06-M2
title: Functions, arguments and command-line interfaces
level: intermediate
type: hands-on
estimated_minutes: 135
prerequisites: [C06-L04]
environment: local-vm
cost: "Free"
tools: ["ubu1: Ubuntu Server 24.04 LTS (C02-L02); rocky1 works the same", "GNU Bash 5.2", "gzip 1.12", "ShellCheck (0.9.0 in the Ubuntu 24.04 archive)"]
diagrams: []
labs: [C06-LAB05]
browser: {runtime: linux, mode: full}
deprecations: []
status: draft
last_reviewed: 2026-11-12
validated_on: null
---

# Functions, arguments and command-line interfaces

## 1. Lesson introduction

The weekly error counter from C06-LAB04 became popular. Within a month the team had copies called `count-errors-orders.sh`, `count-warn.sh` and `errors-since-tuesday.sh`, each edited by hand, each slightly different, and nobody sure which one the runbook meant. What they actually needed was one tool with options: `bb-logs --level ERROR --service orders --since 2026-11-06`. With `--help` so people can discover it, `--version` so tickets can say which one ran, and exit codes so a cron job can tell "no errors" from "you typed the date wrong".

That is the difference between a script and a **command-line tool**: a defined interface. Arguments are parsed the same way every time, mistakes get a clear message and a distinct exit status, output goes to standard output and diagnostics to standard error, and the logic is split into functions that can be reused and tested.

**The problem this lesson solves:** you will write functions with local variables that return a status and output data separately; parse short options with `getopts` and long options with a `while`/`case` loop; provide usage text, `--help`, `--version` and documented exit codes; and move shared helpers into a sourced library with a guard against direct execution. In the lab you turn the C06-LAB04 counter into `bb-logs`.

## 2. Prerequisites

- C06-L03: exit statuses, `case`, the `main "$@"` layout.
- C06-L04: line loops and process substitution (the lab reuses them).
- C06-L02: `"$@"`, arrays, parameter expansion.

**Self-check:**
1. What is the difference between `"$@"` and `"$*"`?
2. Why should usage and error messages go to standard error?
3. What does `shift` do to `$1` and `$#`?

## 3. Learning objectives

After this lesson you will be able to:

1. **Write** functions with local variables that return status codes and output data separately.
2. **Parse** short options with `getopts` and long options with a `while`/`case` loop, rejecting unknown options.
3. **Provide** usage text, `--help` and `--version`, and **exit** with documented codes.
4. **Split** reusable functions into a sourced library with a guard against direct execution.

## 4. Conceptual explanation

### 4.1 Functions: syntax and what they return

```bash
name() {
  commands
}
```

(`function name { ...; }` also works in Bash but is not POSIX; use the first form.) A function is called like a command, `name arg1 arg2`, and runs **in the current shell**: it can read and change the script's variables, `cd`, and set traps. Inside it, `$1`, `$2`, `$#` and `"$@"` are the **function's** arguments; the script's own arguments are hidden while it runs (`$0` stays the script name).

A function has two separate output channels, exactly like a program:

| Channel | How | Use it for |
|---|---|---|
| **Exit status** | `return N` (0-255), or the status of the last command | Yes/no and success/failure: `if is_port "$p"; then` |
| **Standard output** | `printf`/`echo` | Data: `version=$(get_version)` |

`return` is **not** how you hand back a value; it only sets a status. A function that computes a string prints it, and the caller captures it with `$( )`. That costs a subshell (fine for most scripts). When speed matters or the function must set several values, it can assign a variable the caller names, `printf -v "$1" '%s' "$value"`, or declare a reference with `local -n` (Bash 4.3+); keep those for later.

Predicate functions read well when their last command is the test itself:

```bash
is_port() { [[ $1 =~ ^[0-9]+$ ]] && (( $1 >= 1 && $1 <= 65535 )); }
if is_port "$port"; then ...
```

### 4.2 `local` and scope

Without `local`, every variable assigned in a function is **global**: it overwrites any variable of the same name elsewhere in the script. That is how a helper named `count_lines` silently changes the `count` its caller was using. Declare every variable a function uses with `local`:

```bash
summarise() {
  local file=$1 total=0 line
  ...
}
```

Bash scoping is **dynamic**: a function sees the local variables of the function that called it. If `f` declares `local count` and calls `g`, then `g` sees and changes `f`'s `count`, not the global one. This is occasionally useful (the lab's `filter` updates the caller's `matched` counter) and occasionally surprising; name such variables clearly and document it in the function's comment.

Two traps to remember for C06-L07: `local x=$(cmd)` hides the exit status of `cmd` (the status is that of `local`, always 0), so write `local x; x=$(cmd)`; and `local` only works inside functions.

### 4.3 Positional parameters, `shift` and forwarding

| Name | Meaning |
|---|---|
| `$1` ... `$9`, `${10}` | Individual arguments |
| `$#` | Number of arguments |
| `"$@"` | All arguments, each one word (C06-L02) |
| `shift` / `shift N` | Drop the first 1 / N arguments; `$2` becomes `$1`, `$#` decreases |
| `set -- a b c` | Replace the positional parameters |

`shift` is the engine of every argument parser: look at `$1`, handle it, shift it away, repeat while `(( $# ))`. **Forwarding** arguments to another command or function is always `"$@"`: `main "$@"` passes the script's arguments into `main` unchanged, and a wrapper such as `run() { log "running: $*"; "$@"; }` runs whatever command it is given, with every argument intact.

### 4.4 Command-line conventions

Users and other programs expect tools to behave like standard Unix commands:

- **Short options** are one dash and one letter: `-v`, `-o FILE`. They can be grouped (`-vo FILE`) and the value may be attached (`-oFILE`).
- **Long options** are two dashes and a word: `--verbose`, `--output FILE` or `--output=FILE` (GNU style).
- **`--`** ends option processing: everything after it is an operand, even if it starts with `-`. `rm -- -file` removes a file called `-file`.
- **Operands** (positional arguments such as `DIR`) follow the options.
- **`-h`/`--help`** prints usage and exits 0; **`-V`/`--version`** prints the name and version and exits 0. Help that was asked for may go to standard output; usage printed because of an *error* goes to standard error.
- **Errors** name the problem and the tool: `bb-logs: invalid --level 'FATAL' (DEBUG, INFO, WARN or ERROR)`.
- **Exit codes** are documented: 0 success, 1 "no result" when that is meaningful (like `grep`), 2 usage error, higher codes for other failures.

### 4.5 Short options with `getopts`

`getopts` is a builtin (POSIX, so it also works in `sh`) that parses short options one at a time:

```bash
verbose=0 out=-
while getopts ':vo:h' opt; do
  case $opt in
    v) verbose=1 ;;
    o) out=$OPTARG ;;
    h) usage; exit 0 ;;
    :) echo "option -$OPTARG needs a value" >&2; exit 2 ;;
    ?) echo "unknown option -$OPTARG" >&2; exit 2 ;;
  esac
done
shift $((OPTIND - 1))
```

- The **optstring** `':vo:h'` lists the letters; a colon **after** a letter (`o:`) means it takes a value, delivered in **`OPTARG`**.
- A colon at the **start** turns on silent error mode: instead of printing its own messages, `getopts` sets `opt` to `?` for an unknown option and to `:` for a missing value, with the letter in `OPTARG`, so you can print your own messages.
- **`OPTIND`** is the index of the next argument to process. After the loop, `shift $((OPTIND - 1))` removes the options so `$1` is the first operand.
- `getopts` handles grouping (`-vo r.txt`), attached values (`-or.txt`) and `--`, and stops at the first operand: in `script a -v`, `-v` is an operand.

`getopts` does not support long options. (The external `getopt` program from util-linux does, but behaves differently on macOS and BSD; this course does not use it.)

### 4.6 Long options with `while (( $# ))` and `case`

For long options, parse by hand. The pattern handles both forms of every option and is easy to read:

```bash
while (($#)); do
  case $1 in
    -l|--level)   need_value "$1" "${2-}"; level=$2; shift 2 ;;
    --level=*)    level=${1#*=}; shift ;;
    -h|--help)    usage; exit 0 ;;
    -V|--version) echo "bb-logs $VERSION"; exit 0 ;;
    --)           shift; break ;;
    -*)           warn "unknown option: $1"; usage; exit 2 ;;
    *)            break ;;
  esac
done
```

Points that make it robust:

- **Every option that takes a value checks that one exists** before `shift 2`. Without the check, `bb-logs --level` would fail with a confusing `shift` error, or worse, `bb-logs --level --service web` would treat `--service` as the level. A small `need_value` function keeps this to one call per option.
- **`--name=value`** is handled with `${1#*=}` (everything after the first `=`).
- **`-*)` rejects unknown options** instead of ignoring them. A silently ignored typo (`--sevrice orders`) gives wrong results with exit 0, the worst kind of failure.
- **`*) break`** stops at the first operand; the remaining `"$@"` are operands.
- **Validate values after parsing**, in one place: dates, levels and formats, each with a clear message and exit 2.

This loop does not support grouped short options (`-vf csv`); for a tool that needs both styles, either accept that limitation (most internal tools do) or run `getopts` for the short ones.

### 4.7 Usage text, logging and exit codes

**Usage** should be short enough to read in a terminal and printed by one function. A here-document (C06-L08) keeps it readable:

```bash
usage() {
  cat >&2 <<EOF
usage: $PROG [-s DATE] [-l LEVEL] [-n SERVICE] [-f text|csv] DIR
       $PROG -h | -V
EOF
}
```

**Logging** goes to standard error so it never mixes with data a caller might pipe or capture. Give messages a timestamp and the program name, and make chatty messages optional:

```bash
log()  { [[ ${BB_VERBOSE:-0} == 1 ]] || return 0
         printf '%(%Y-%m-%dT%H:%M:%S)T %s: %s\n' -1 "$PROG" "$*" >&2; }
warn() { printf '%s: %s\n' "$PROG" "$*" >&2; }
die()  { local status=$1; shift; warn "$@"; exit "$status"; }
```

`%(...)T` is Bash's built-in time formatting (`-1` means "now"), so logging does not start a `date` process each time. When the script runs under systemd, everything on stderr also lands in the journal (C06-L08 adds `logger` tags).

**Exit codes** belong in the header comment and in named constants: `readonly EXIT_OK=0 EXIT_NOMATCH=1 EXIT_USAGE=2 EXIT_INPUT=3`. A caller can then write `bb-logs -l ERROR "$dir" >/dev/null; case $? in 0) alert ;; 1) ;; *) fix_the_job ;; esac`.

### 4.8 Libraries: `source` and the `BASH_SOURCE` guard

`source FILE` (or the POSIX `. FILE`) reads FILE into the **current** shell: its functions and variables become part of your script. Put helpers that several tools share (`log`, `warn`, `die`, `read_log`) in a library such as `lib/common.sh`, and source it by a path relative to the script's own location, never relative to the current directory:

```bash
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=lib/common.sh
source "$here/lib/common.sh"
```

`BASH_SOURCE[0]` is the path of the file currently being executed or sourced. The `# shellcheck source=` directive tells ShellCheck where to find the library (run it with `shellcheck -x` to follow it).

A library should **not** be run as a program: it has no `main` and would do nothing or something unintended. The guard compares the file being read with the program that was started:

```bash
if [[ ${BASH_SOURCE[0]} == "$0" ]]; then
  echo "common.sh is a library: source it instead of running it" >&2
  exit 1
fi
```

When the file is sourced, `$0` is the *calling* script, so the test is false and nothing happens. The same test in reverse is how a script makes itself **testable**: end it with `if [[ ${BASH_SOURCE[0]} == "$0" ]]; then main "$@"; fi`, and a test file can `source` it to call individual functions without running `main`. C06-L21 builds bats tests on exactly this.

Libraries should only **define** things: no commands with side effects at the top level, no `set -e` that changes the caller's behaviour unexpectedly, and functions with clear, prefixed names if many tools share them.

### Key terms

- **Function**: a named group of commands run in the current shell, with its own positional parameters.
- **Return status vs output**: `return N` sets the exit status; data is printed and captured with `$( )`.
- **`local`**: declares a variable visible only in the function and functions it calls (dynamic scope).
- **Option / operand**: `-x`, `--name` modify behaviour; operands (`DIR`) are what the command works on.
- **`getopts`, `OPTARG`, `OPTIND`**: the builtin short-option parser and its value and position variables.
- **`--`**: end of options.
- **Library / `source`**: a file of functions read into the current shell.
- **`BASH_SOURCE`**: array of source file names; `[0]` is the current file.

## 5. Architecture and working principles

### 5.1 Anatomy of a small CLI

```text
 bb-logs --level error -n orders ~/c06-lab05/logs
   │
   ├─ header, readonly PROG / VERSION / EXIT_* constants
   ├─ source "$here/lib/common.sh"  ──▶ log  warn  die  read_log  csv_field
   ├─ usage()  need_value()  filter()
   └─ main "$@"
        1 parse:     while (($#)); case $1 ...  -> since, level, service, format, dir
        2 validate:  date regex, level list, format list, dir readable   -> exit 2 / 3
        3 collect:   glob DIR/*.log DIR/*.log.gz, sort                   -> files array
        4 work:      filter < <(read_log each file)                     -> stdout
        5 report:    log "N matching line(s)" to stderr; exit 0 or 1
```

1. Parsing only records what was asked; it does not do any work.
2. Validation happens once, after parsing, with specific messages.
3. The work functions receive clean, validated values and know nothing about options.
4. Data goes to stdout, diagnostics to stderr, and the exit status summarises the result.

### 5.2 Working principles

- **Design the interface first:** write the usage text and exit-code table before the code.
- **Every function declares its variables `local`** (unless sharing is deliberate and documented).
- **Status for decisions, stdout for data,** stderr for people.
- **Reject unknown options and missing values;** never ignore input you did not understand.
- **Source libraries by the script's own path,** guard libraries against execution.
- **Keep `main` short:** parse, validate, call work functions.

## 6. Real-world engineering examples

**The typo that returned nothing.** An internal deploy wrapper ignored unknown options. Someone ran it with `--enviroment prod` (misspelled); the wrapper used its default, staging, and reported success. The deploy to production never happened and nobody noticed until customers asked about the missing feature. The fix was one line, `-*) die 2 "unknown option: $1"`, and a rule in code review: every CLI rejects what it does not understand.

**The helper that clobbered a counter.** A backup script had `retries=3` at the top and a helper `wait_for_mount()` that used `retries` as its own loop counter without `local`. After the helper ran, the main loop's retries were 0 and failures were never retried. Adding `local retries` fixed it; adding ShellCheck to CI would not have caught it, which is why the habit of declaring locals matters.

**The library that ran itself.** A team's `lib/aws.sh` contained helper functions *and* a test call at the bottom. A new engineer ran `bash lib/aws.sh` to "see what it does" and it executed the test call against production credentials in their environment. A `BASH_SOURCE` guard and moving the test into a separate file prevented a repeat.

## 7. Technical demonstration

Commands for **ubu1** (Bash 5.2).

> **About the outputs:** produced with GNU Bash 5.3 and ShellCheck 0.11.0 in Git Bash on the author's workstation, not yet on ubu1; Bash 5.2 gives the same results. Log timestamps and paths will differ.

### 7.1 Scope, status and output

```bash
count=global
f() { local count=local; g; }
g() { echo "g sees: $count"; }
f; echo "after f: $count"
h() { result="set by h"; }; h; echo "$result"
is_port() { [[ $1 =~ ^[0-9]+$ ]] && (( $1 >= 1 && $1 <= 65535 )); }
is_port 8080 && echo "8080 ok"; is_port 99999 || echo "99999 rejected (status $?)"
get_version() { printf '%s\n' "1.4.2"; }
v=$(get_version); echo "version=$v"
args() { echo "$# args: $*"; shift; echo "after shift: $1"; }; args "a b" c d
```

```text
g sees: local
after f: global
set by h
8080 ok
99999 rejected (status 1)
version=1.4.2
3 args: a b c d
after shift: c
```

`g` saw `f`'s local (dynamic scope); the global was untouched. `h` had no `local`, so `result` leaked into the script.

### 7.2 `getopts`

Save as `go.sh`:

```bash
#!/usr/bin/env bash
verbose=0 out=-
while getopts ':vo:h' opt; do
  case $opt in
    v) verbose=1 ;;
    o) out=$OPTARG ;;
    h) echo "usage: ${0##*/} [-v] [-o FILE] ARG..."; exit 0 ;;
    :) echo "option -$OPTARG needs a value" >&2; exit 2 ;;
    ?) echo "unknown option -$OPTARG" >&2; exit 2 ;;
  esac
done
shift $((OPTIND - 1))
echo "verbose=$verbose out=$out remaining=$# first=${1-none}"
```

```bash
bash go.sh -v -o report.txt a b
bash go.sh -vo r.txt -- -x
bash go.sh -o; echo "rc=$?"
bash go.sh -z; echo "rc=$?"
bash go.sh a -v
```

```text
verbose=1 out=report.txt remaining=2 first=a
verbose=1 out=r.txt remaining=1 first=-x
option -o needs a value
rc=2
unknown option -z
rc=2
verbose=0 out=- remaining=2 first=a
```

Grouping and `--` worked; the last run shows that `getopts` stops at the first operand.

### 7.3 The finished `bb-logs` in use

After the lab's `solution.sh` (or your own work), on the lab's generated logs:

```bash
cd ~/c06-lab05
./bb-logs -l error -n orders -s 2026-11-07 logs; echo "rc=$?"
./bb-logs --since 2026-11-08 --level=ERROR -f csv logs | head -3
./bb-logs -n nosuch logs; echo "rc=$?"
./bb-logs -l FATAL logs; echo "rc=$?"
./bb-logs --bogus logs; echo "rc=$?"
./bb-logs -V
BB_VERBOSE=1 ./bb-logs -l warn logs > /dev/null
bash lib/common.sh; echo "rc=$?"
```

```text
2026-11-07T17:59:41Z ERROR orders order queued id=7017
2026-11-08T08:44:56Z ERROR orders cache refreshed id=8032
rc=0
timestamp,level,service,message
2026-11-08T10:10:10Z,ERROR,inventory,"request completed id=8010"
2026-11-08T21:27:33Z,ERROR,web,"stock level low id=8021"
rc=1
bb-logs: invalid --level 'FATAL' (DEBUG, INFO, WARN or ERROR)
rc=2
bb-logs: unknown option: --bogus
usage: bb-logs [-s DATE] [-l LEVEL] [-n SERVICE] [-f text|csv] DIR
       bb-logs -h | -V
rc=2
bb-logs 1.0.0
2026-11-12T20:05:51 bb-logs: reading 7 file(s) from logs
2026-11-12T20:05:53 bb-logs: 50 matching line(s)
common.sh is a library: source it from a script instead of running it
rc=1
```

Every outcome has its own exit status and a message that says what to do. The verbose lines went to stderr, so they appeared even though stdout went to `/dev/null`.

The full reference source is in the lab folder (`files/ref/bb-logs` and `files/ref/lib/common.sh`); read it *after* you have built your own.

## 8. Hands-on lab

The full lab is in [`../labs/LAB05_Build_Bb_Logs_A_Log_Query_CLI/README.md`](../labs/LAB05_Build_Bb_Logs_A_Log_Query_CLI/README.md). Summary:

- **Objective:** turn the C06-LAB04 counter into `bb-logs` with `--since DATE`, `--level LEVEL`, `--service NAME`, `--format text|csv`, `-h` and `-V`, with shared helpers in `lib/common.sh`.
- **Environment and cost:** ubu1 (tier `local-vm`); free; about 75 minutes; no `sudo`.
- **You will:** run `setup.sh` (sample logs and starter files in `~/c06-lab05`), write the library with its guard, then the parser, validation and filter, and run `check.sh`.
- **Validation:** the harness runs 15 invocations, valid and invalid, and checks stdout, stderr and exit codes, then the library guard, the `source` line and ShellCheck.

**Browser practice:** the lab also runs in this lesson's in-browser Linux terminal.

## 9. Common mistakes and troubleshooting

| Symptom | Cause | Fix |
|---|---|---|
| A variable changes "by itself" after calling a function | Function assigned it without `local` | Declare function variables `local` |
| `x=$(myfunc)` is empty although the function "returns" a value | Used `return value` | Print the value; `return` is only a status |
| `return: abc: numeric argument required` | Same mistake with a string | Same fix |
| Option value swallowed the next option (`--level --service web`) | No check that a value exists | `need_value` before `shift 2` |
| `shift count out of range` or the loop never ends | `shift 2` with one argument left, or no `shift` in a branch | Check values; every branch shifts or exits |
| Typos in options are silently ignored | No `-*)` branch | Reject unknown options with exit 2 |
| `lib/common.sh: No such file or directory` when run from another directory | Sourced relative to the current directory | Use `"$(dirname "${BASH_SOURCE[0]}")"` |
| ShellCheck SC1091 "not following" | It cannot find the sourced file | `# shellcheck source=lib/common.sh` and `shellcheck -x` |
| Errors appear inside captured or piped data | Messages written to stdout | `>&2` in `warn`, `log`, `usage` on error |
| `getopts` ignores options after a file name | It stops at the first operand | Put options first, or parse by hand |

**Debugging:** run the tool with `bash -x ./bb-logs ...` and watch `$1` and `shift`; add `declare -p since level service format` after parsing to see what the parser produced.

## 10. Best practices

- Write the usage text and the exit-code table before the code.
- One function per job; `local` everything; data on stdout, status for decisions, messages on stderr.
- Parse, then validate, then work; never mix them.
- Support `-h/--help`, `-V/--version` and `--`; reject unknown options and missing values with exit 2.
- Shared helpers in a library sourced by the script's own path, with a `BASH_SOURCE` guard.
- End with `main "$@"` (or the guarded form when you want the file to be testable).

## 11. Knowledge check

1. **(Multiple choice)** A function must give its caller the name of the newest backup file. How should it do that? a) `return "$name"` b) `printf '%s\n' "$name"`, captured with `$( )` c) `exit "$name"` d) `export name` inside the function
2. **(Practical)** Write `is_level` that succeeds only for `DEBUG`, `INFO`, `WARN` or `ERROR` and use it in an `if`.
3. **(Conceptual)** Explain dynamic scope with an example in which a function changes a variable you did not expect.
4. **(Practical)** Write a `getopts` loop for options `-q` (flag) and `-t SECONDS` (value), with your own error messages, followed by the line that removes the options from `"$@"`.
5. **(Scenario)** A colleague's parser has `--service) service=$2; shift 2 ;;` and no other check. What happens with `bb-logs --service` and with `bb-logs --service --level ERROR logs`?
6. **(Multiple choice)** Inside a sourced library, which test is true when the library is being run directly with `bash lib/common.sh`? a) `[[ $0 == bash ]]` b) `[[ ${BASH_SOURCE[0]} == "$0" ]]` c) `[[ -n $BASH_SOURCE ]]` d) `[[ $# -eq 0 ]]`
7. **(Conceptual)** Why should a tool exit with different statuses for "no matching lines" and "invalid option"? Give an example of a caller that depends on it.
8. **(Practical)** Write a `run` wrapper function that logs the full command to stderr and then runs it with every argument preserved.

Answers with explanations: [`../exercises/L05_answers.md`](../exercises/L05_answers.md)

## 12. Practical assignment

**Write `bb-du`, a small disk-usage CLI for the operations team.**

**Requirements.**

1. Usage `bb-du [-n N] [--sort size|name] DIR...`; options: `-n/--top N` (default 5), `-s/--sort KEY` (`size`, largest first, default; or `name`), `--top=N` and `--sort=KEY` forms, `-h/--help`, `-V/--version`, and `--`.
2. For each DIR, print the sizes of its immediate subdirectories as `SIZE_KIB<TAB>PATH` (use `du -sk`), sorted and limited as requested. Names with spaces must work.
3. Reject unknown options, missing values, a non-positive `N` and an unknown sort key: message on stderr naming the problem, usage, exit 2. No DIR at all: exit 2.
4. An unreadable or missing DIR prints a message on stderr, the other DIRs are still reported, and the final exit status is 3.
5. Functions with `local` variables, a header with the exit-code table, `main "$@"`. ShellCheck clean.

**Acceptance criteria.**

- In a test directory with subdirectories `web` (about 300 KB), `old logs` (120 KB) and `cache` (empty), `bb-du -n 2 dt` prints `web` then `old logs`, exit 0.
- `bb-du --sort=name dt /nope` lists all three by name, reports `/nope` on stderr, exit 3.
- `bb-du -n 0 dt` and `bb-du` exit 2 with messages.
- `bb-du -V` prints `bb-du` and a version.

Hints (open only after a real attempt): [`../exercises/L05_hints.md`](../exercises/L05_hints.md) · Reference solution (open last): [`../exercises/L05_solution.md`](../exercises/L05_solution.md)

## 13. Lesson summary

- Functions run in the current shell; they **return a status** and **print data**.
- `local` limits a variable to the function (and the functions it calls; scope is dynamic).
- `$#`, `shift`, `"$@"` are the tools of argument handling; forward with `"$@"`.
- `getopts ':ab:'` parses short options (`OPTARG`, `OPTIND`, silent mode); `while (($#)); case $1` parses long ones.
- Reject unknown options and missing values; validate after parsing; exit 2 for usage errors.
- `-h/--help`, `-V/--version`, `--`, messages on stderr with the tool's name, a documented exit-code table.
- `source "$here/lib/common.sh"` shares helpers; the `BASH_SOURCE[0] == $0` guard stops a library from being run and lets a script be sourced by tests.

## 14. Further learning

Optional. Our lesson is complete without these.

- [Greg's Wiki BashGuide (with Bash FAQ & Pitfalls)](https://mywiki.wooledge.org/BashGuide) (Greg Wooledge and the #bash community): the FAQ entry on handling command-line options compares `getopts` with manual loops.
- [GNU Bash Reference Manual](https://www.gnu.org/software/bash/manual/) (GNU Project): "Shell Functions" and the `getopts` builtin.
- [The Missing Semester of Your CS Education](https://missing.csail.mit.edu/) (MIT CSAIL): the shell tools lecture builds small command-line tools in the same spirit.
