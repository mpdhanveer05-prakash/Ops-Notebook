---
id: C06-L03
course: C06
module: C06-M1
title: Conditions, exit codes and your first robust script
level: beginner
type: hands-on
estimated_minutes: 120
prerequisites: [C06-L02]
environment: local-vm
cost: "Free"
tools: ["ubu1: Ubuntu Server 24.04 LTS (C02-L02) with brewbase-orders from C02-LAB11", "GNU Bash 5.2", "curl 8.5 (Ubuntu 24.04)", "ss (iproute2) and systemctl (systemd 255)", "ShellCheck (0.9.0 in the Ubuntu 24.04 archive)"]
diagrams: []
labs: [C06-LAB03]
browser: {runtime: linux, mode: full}
deprecations: []
status: draft
last_reviewed: 2026-11-12
validated_on: null
---

# Conditions, exit codes and your first robust script

## 1. Lesson introduction

The Brewbase monitoring server runs a small script every minute to ask "is the orders service healthy?" For a year it printed `orders OK` or `orders FAILED`, and the monitoring system showed a green tick either way, because the monitoring system does not read text. It reads one number, the **exit status**, and the script always ended with status 0. The one time the orders API hung for forty minutes, every check "passed".

Exit statuses are how programs talk to each other. `if`, `&&`, `||`, `while`, `set -e`, systemd, cron, CI pipelines, Kubernetes probes and every monitoring agent decide what to do from that one small integer. A script that gets its exit statuses right can be composed with anything; one that gets them wrong silently lies.

**The problem this lesson solves:** you will learn the exit status conventions, how `if`, `case`, `&&` and `||` use them (including the trap hidden in `a && b || c`), when to use `[[ ]]`, `[ ]` and `(( ))`, the file and numeric tests you will use daily, and a standard layout for a script: shebang, header, constants, functions, `main "$@"`, documented exit codes. You will finish with a ShellCheck-clean health check for the `brewbase-orders` service you built in C02-LAB11, which tells healthy, degraded and down apart with exit codes 0, 1 and 2.

## 2. Prerequisites

- C06-L02: variables, quoting and parameter expansion.
- C02-L11: the `brewbase-orders` systemd service from C02-LAB11 (listening on port 3000 after its drop-in) and `systemctl` basics. The lab brings its own stub service, so you can do it even without C02-LAB11.
- C02-L24: you have used `if`, `[[ -f ]]` and `exit` in a script.

**Self-check:**
1. What does `$?` hold after `ls /nonexistent`?
2. Why does `[ $x = yes ]` fail with `unary operator expected` when `x` is empty?
3. What is the difference between the output of a command and its exit status?

## 3. Learning objectives

After this lesson you will be able to:

1. **Explain** exit status conventions and **use** them to control flow with `if`, `&&`, `||` and `case`.
2. **Choose** between `[[ ]]`, `[ ]` and `(( ))` for string, file and numeric tests.
3. **Structure** a script with a shebang, header, constants, a main function and explicit exit codes.
4. **Run** ShellCheck on a script and **fix** the issues it reports.

## 4. Conceptual explanation

### 4.1 Exit status: the one number every command returns

When any process ends it returns an integer from 0 to 255 to its parent. **0 means success; anything else means failure**, and different non-zero values can say *which* failure. Bash stores the status of the last command in **`$?`**.

| Status | Conventional meaning |
|---|---|
| 0 | Success |
| 1 | General failure (also "false" for test commands, "no match" for some tools) |
| 2 | Misuse: bad options or arguments (Bash builtins, `grep` for errors, most CLIs) |
| 126 | Command found but not executable (permission denied) |
| 127 | Command not found |
| 128 + N | Killed by signal N: 130 = Ctrl+C (SIGINT, 2), 137 = SIGKILL (9), 143 = SIGTERM (15) |
| 255 | `exit -1` or out-of-range values; `ssh` uses it for connection errors |

`exit 300` gives 44, because only the low 8 bits survive (300 mod 256). Keep your own codes between 0 and 125 and document them.

A tool's statuses are part of its interface, so read the manual: `grep` returns 0 if a line matched, **1 if nothing matched** and 2 if an error occurred. "Nothing found" is not an error for `grep`, but it is "false", and that difference matters to everything below.

`true` and `false` are commands that do nothing except return 0 and 1. `!` before a command inverts its status (`! grep -q x file`). `$?` is overwritten by **every** command, including `echo` and `[[`, so save it immediately if you need it later: `cmd; rc=$?`.

### 4.2 `if`, `elif`, `else`

`if` does not test a "condition" in the sense of other languages. It runs a **command** (or a pipeline or list) and looks at its exit status:

```bash
if systemctl is-active --quiet brewbase-orders; then
  echo "running"
elif systemctl is-failed --quiet brewbase-orders; then
  echo "crashed"
else
  echo "stopped"
fi
```

Any command works: `if grep -q '^ERROR' app.log`, `if mkdir "$dir"`, `if curl --fail ...`. `[[ ... ]]` and `(( ... ))` are simply commands designed to be used here. Prefer testing a command directly to running it and then testing `$?`; `if cmd; then` is shorter and cannot pick up the wrong `$?`.

### 4.3 `&&`, `||` and their trap

`a && b` runs `b` only if `a` succeeded; `a || b` runs `b` only if `a` failed. They are perfect for guards:

```bash
cd "$work_dir" || exit 1
[[ -r $config ]] || { echo "cannot read $config" >&2; exit 2; }
mkdir -p "$out" && echo "output in $out"
```

Use `{ ...; }` to group several commands after `||` (with spaces and the final `;`). Do not use `( ... )` there: a subshell's `exit` only leaves the subshell.

**The trap:** `a && b || c` is *not* if-then-else. `c` runs when `a` fails **or when `b` fails**:

```bash
start_service && echo "started" || echo "failed to start"
```

If `start_service` succeeds but `echo` fails (for example because standard output is a closed pipe), you get both messages. With a `b` that can genuinely fail, such as `deploy && notify || rollback`, a failed notification triggers a rollback of a good deployment. Use a real `if` whenever the middle command can fail. ShellCheck reports this as SC2015.

### 4.4 `case`: matching a value against patterns

`case` compares one value with glob patterns, top to bottom, and runs the first match:

```bash
case $1 in
  start|stop|restart) action=$1 ;;
  -h|--help)          usage; exit 0 ;;
  *.tar.gz|*.tgz)     format=tar ;;
  "")                 echo "missing argument" >&2; exit 2 ;;
  *)                  echo "unknown: $1" >&2; exit 2 ;;
esac
```

Each branch ends with `;;`. `|` separates alternatives; `*` as the last pattern catches everything else. Patterns are globs (C06-L01), not regular expressions. `case` is the clearest way to dispatch on a sub-command, an option or a file extension, and it works in POSIX `sh` too.

### 4.5 `[[ ]]`, `[ ]` and `(( ))`

Bash has three test commands:

| | `[ ]` (= `test`) | `[[ ]]` | `(( ))` |
|---|---|---|---|
| What it is | Builtin command, POSIX | Bash keyword | Bash arithmetic command |
| Word splitting / globbing of operands | Yes: **quote everything** | No | Not applicable |
| String compare | `=` `!=` | `==` `!=`, plus glob patterns on the right | |
| Ordering | `\<` `\>` (escaped!) | `<` `>` (string order) | `<` `>` (numbers) |
| Regex | No | `=~` | |
| Numbers | `-eq -ne -lt -le -gt -ge` | same | `== != < <= > >=`, any arithmetic |
| Combine | `-a`/`-o` (avoid) or separate `[ ]` with `&&` | `&&` `\|\|` `!` `( )` inside | `&&` `\|\|` `!` |
| Use in | `#!/bin/sh` scripts | Bash string and file tests | Bash numeric tests |

**String tests with `[[ ]]`:**

- `-z $s` true if empty; `-n $s` true if not empty.
- `$a == "$b"` compares exactly; **an unquoted right side is a glob pattern**: `[[ $file == *.csv ]]` matches any `.csv`, while `[[ $file == "*.csv" ]]` matches only the literal text `*.csv`. The left side never needs quotes inside `[[ ]]`.
- `$s =~ regex` matches an extended regular expression (C06-L09 teaches the syntax) and puts captured groups in the array `BASH_REMATCH`. Keep the regex unquoted or in a variable; a quoted regex is matched as a literal string.

**File tests** (same in `[ ]` and `[[ ]]`):

| Test | True if |
|---|---|
| `-e path` | Exists (anything) |
| `-f path` | Is a regular file (after following symlinks) |
| `-d path` | Is a directory |
| `-L path` | Is a symbolic link |
| `-r` / `-w` / `-x path` | The current user can read / write / execute it |
| `-s path` | Exists and is not empty |
| `a -nt b` / `a -ot b` | `a` is newer / older than `b` (modification time) |

**Numeric tests.** `-lt`, `-gt` and friends compare integers. Do **not** use `<` and `>` inside `[[ ]]` for numbers: they compare strings, so `[[ 10 < 9 ]]` is *true* because the character `1` sorts before `9`. Prefer `(( ))` for numbers in Bash: `(( used > 90 ))`, `(( retries >= max ))`. It is shorter, reads naturally, and accepts expressions: `(( elapsed_ms > timeout * 1000 ))`.

Both `-lt` and `(( ))` fail with an error such as `integer expression expected` or a syntax error if a value is empty or not a number. Validate first: `[[ $n =~ ^[0-9]+$ ]]`.

### 4.6 `#!/usr/bin/env bash` or `#!/bin/bash`?

The shebang tells the kernel which interpreter to run.

- `#!/bin/bash` names an exact file. It exists on every mainstream Linux distribution, and it is what the kernel will use even if someone puts a different `bash` earlier in `PATH`. Some teams prefer it for system scripts run by root for exactly that reason.
- `#!/usr/bin/env bash` asks `env` to find `bash` in `PATH`. It also works where Bash is installed elsewhere: `/usr/local/bin/bash` on FreeBSD, a Homebrew Bash 5 on macOS (`/opt/homebrew/bin/bash`), NixOS. You cannot reliably pass options after it on Linux (`#!/usr/bin/env bash -e` does not work); set options inside the script instead.

This course uses `#!/usr/bin/env bash` for portability, and either is acceptable in the labs. What is never acceptable is `#!/bin/sh` on a script that uses Bash features (C06-L01).

### 4.7 A standard script layout

A script that other people will run, schedule or call from CI deserves a predictable shape:

```text
#!/usr/bin/env bash
#
# backup-menu.sh - copy the Brewbase menu database to the backup share.     <- what
#
# Usage:   backup-menu.sh [-h] DEST_DIR                                    <- how
# Config:  MENU_DB (default /srv/brewbase/menu.db)                         <- inputs
# Exit status: 0 copied, 1 copy failed, 2 usage error, 3 source missing   <- contract

readonly MENU_DB=${MENU_DB:-/srv/brewbase/menu.db}                         <- constants
readonly EXIT_OK=0 EXIT_COPY=1 EXIT_USAGE=2 EXIT_NOSRC=3

usage() { echo "usage: ${0##*/} [-h] DEST_DIR" >&2; }                     <- functions
die()   { echo "${0##*/}: $2" >&2; exit "$1"; }

main() {                                                                    <- the logic
  [[ $# -eq 1 ]] || { usage; exit "$EXIT_USAGE"; }
  [[ -f $MENU_DB ]] || die "$EXIT_NOSRC" "no database at $MENU_DB"
  cp -- "$MENU_DB" "$1/" || die "$EXIT_COPY" "copy to $1 failed"
  echo "copied $MENU_DB to $1"
}

main "$@"                                                                   <- one entry point
```

Why each part earns its place:

- **Header comment:** purpose, usage, configuration and the exit-status table. The table is the contract with whoever calls the script; write it before the code.
- **Constants** at the top, named, `readonly`, with defaults from the environment where configuration makes sense.
- **Functions** before use, because Bash reads and runs the file top to bottom.
- **`main "$@"` as the last line.** All logic lives in functions, so nothing runs until the whole file has been read: an editor saving the file while it runs, or a download cut in half, cannot execute a partial script. It also lets tests `source` the file and call functions individually (C06-L21) and keeps variables local to `main`.
- **Messages:** results to standard output, errors and usage to standard error (`>&2`), so `script > report.txt` still shows errors.
- **An explicit `exit`** with a named code on every path, never "whatever the last command returned".

### 4.8 Health checks with curl

`curl` is the standard tool for HTTP checks from scripts, but its defaults suit humans, not scripts: it shows a progress meter, and it **exits 0 even for an HTTP 500**, because from its point of view the transfer worked. The options that make it script-friendly:

| Option | Effect |
|---|---|
| `--fail` (`-f`) | Exit with status 22 when the server answers 400 or above, instead of 0 |
| `--silent` (`-s`) | No progress meter and no error messages |
| `--show-error` (`-S`) | With `-s`: still print error messages to stderr |
| `--max-time N` (`-m`) | Give up after N seconds in total, with exit status 28 |
| `--connect-timeout N` | Limit only the connection phase |
| `--output /dev/null` (`-o`) | Discard the body |
| `--write-out '%{http_code}'` (`-w`) | Print the HTTP status code (and other timings, such as `%{time_total}`) after the transfer |

Useful curl exit statuses: 0 success, 6 could not resolve host, 7 could not connect (nothing listening), 22 HTTP error with `--fail`, 28 timeout. A health check maps them to *its own* codes: "the service answered 500" and "the service took 3 seconds" are both "degraded", while "nothing is listening" is "down".

**Never** run a health check without `--max-time`: a hung server would hang the check, and the monitoring system's own timeout would report a confusing error instead of your clear message.

### 4.9 A first ShellCheck run

ShellCheck (introduced in C02-L24) reads a script without running it and reports bugs by code number, each with a wiki page. A first run on an old script usually shows these:

| Code | Problem |
|---|---|
| SC2086 | Unquoted variable: word splitting and globbing (C06-L01) |
| SC2164 | `cd` without `\|\| exit`: the rest runs in the wrong directory |
| SC2045 | Looping over `ls` output |
| SC2035 | A glob such as `*.csv` passed to a command: a file named `-rf.csv` becomes an option; use `./*.csv` |
| SC2015 | `a && b \|\| c` is not if-then-else |
| SC2155 | `local x=$(cmd)` hides the exit status (C06-L07) |
| SC2034 | Variable assigned but never used (often a typo elsewhere) |

Fix the cause, not the message. When a warning is a false positive, disable it on the line above with a comment that says why: `# shellcheck disable=SC2034  # used by sourcing scripts`. C06-L20 covers configuration, severity levels and CI.

### Key terms

- **Exit status**: the integer 0-255 a process returns; 0 is success.
- **`$?`**: the exit status of the most recent command.
- **Guard**: a `||` or `&&` that stops or skips work when a precondition fails.
- **Test command**: `[ ]`, `[[ ]]` or `(( ))`, whose only output is an exit status.
- **Glob pattern match**: `[[ $s == pattern ]]` and `case` patterns.
- **`BASH_REMATCH`**: the array holding regex capture groups after `=~`.
- **Shebang**: the `#!` first line naming the interpreter.
- **Health check**: a small program whose exit status reports a service's state to automation.

## 5. Architecture and working principles

### 5.1 How a health check's exit status travels

```text
 cron / systemd timer / monitoring agent / CI step
        │  runs
        ▼
 check-orders.sh ── systemctl is-active ──▶ status 0 / 3   (unit active?)
        │        ── ss -ltnH "sport = :3000" ──▶ output empty?  (port listening?)
        │        ── curl --fail -sS --max-time 2 ──▶ 0 / 22 / 28 / 7  (/healthz answer?)
        │  maps them to its own contract
        ▼
 one line on stdout:  "DEGRADED: /healthz did not answer within 2s"
 exit status:          1
        │
        ▼
 the caller acts on the NUMBER (alert, restart, fail the pipeline); people read the LINE
```

1. The caller runs the script and waits.
2. The script runs cheap checks first and stops at the first decisive failure: no unit means "down" without trying HTTP.
3. Each tool's own exit status is translated into the script's documented codes; the caller never needs to know curl's code 28.
4. The text line is for humans; the exit status is for machines. Both must agree.

### 5.2 Working principles

- **Decide the exit-status contract first** and write it in the header.
- **Fail closed:** if the script cannot decide (missing tool, bad argument), return a distinct "unknown" code, never 0.
- **Bound every external call** in time (`curl --max-time`, `timeout` from C06-L08).
- **Test commands directly** in `if`; save `$?` at once when you need the number.
- **Use `if` rather than `a && b || c`** when `b` can fail.
- **`[[ ]]` for strings and files, `(( ))` for numbers** in Bash; `[ ]` with quotes in `sh`.
- **ShellCheck clean** before anyone else runs it.

## 6. Real-world engineering examples

**The probe that reported "healthy" while the database was down.** A team's readiness check ran `curl -s http://localhost:8080/health`. The application answered `500 database unavailable` and curl exited 0, so the load balancer kept sending traffic. Adding `--fail` made curl exit 22 on any 4xx/5xx and the probe started telling the truth. The same team added `--max-time 2` after a later incident in which a hung application caused the probe itself to hang.

**The deployment rolled back by a notification.** A pipeline step ran `./deploy.sh && ./notify-chat.sh || ./rollback.sh`. When the chat service had an outage, the notification failed, and the `||` branch rolled back a perfectly good deployment. The step was rewritten as an `if ./deploy.sh; then ./notify-chat.sh || true; else ./rollback.sh; fi`, making the notification explicitly non-critical.

**The disk check that compared strings.** A cron job warned when `[[ $used > 90 ]]`. It warned at 100% (correct) but also at 9% ("9" sorts after "90" as text) and stayed silent at 100% on another host where the value had a leading space. Rewriting it as `(( used > 90 ))` after stripping the `%` made the comparison numeric and the alerts sensible.

## 7. Technical demonstration

Commands for **ubu1** (Bash 5.2, curl 8.5).

> **About the outputs:** produced with GNU Bash 5.3, curl 8.x and ShellCheck 0.11.0 in Git Bash on the author's workstation, with the lab's stub server running locally; not yet on ubu1. curl's error wording varies slightly between versions (the codes do not). `systemctl` and `ss` outputs are not shown because the workstation has no systemd; run them on ubu1.

### 7.1 Exit statuses

```bash
true; echo "true=$?"
false; echo "false=$?"
grep -q root /nonexistent; echo "grep=$?"
nosuchcmd 2>/dev/null; echo "missing=$?"
bash -c 'exit 300'; echo "exit300=$?"
sleep 5 & kill $!; wait $!; echo "killed=$?"
```

```text
true=0
false=1
grep: /nonexistent: No such file or directory
grep=2
missing=127
exit300=44
killed=143
```

`wait` returns the status of the background job: 128 + 15 (SIGTERM).

### 7.2 Test commands compared

```bash
x=""
[ $x = yes ] && echo y; echo "[=$?"
[[ $x == yes ]]; echo "[[=$?"
f="report 1.txt"
[[ $f == *.txt ]] && echo "glob match"
[[ $f == "*.txt" ]] || echo "quoted: literal"
[[ 10 -lt 9 ]]; echo "-lt=$?"
[[ 10 < 9 ]];   echo "<=$?"
(( 10 < 9 ));   echo "(( ))=$?"
[[ v2.10 =~ ^v([0-9]+)\.([0-9]+)$ ]] && echo "major=${BASH_REMATCH[1]} minor=${BASH_REMATCH[2]}"
```

```text
bash: [: =: unary operator expected
[=2
[[=1
glob match
quoted: literal
-lt=1
<=0
(( ))=1
major=2 minor=10
```

`[ ]` broke on the empty variable (status 2, an error, not "false"); `[[ ]]` simply said "not equal". `[[ 10 < 9 ]]` is *true* because it compares text.

### 7.3 File tests

```bash
cd "$(mktemp -d)"
touch old; sleep 1; touch new
[[ new -nt old ]] && echo newer
: > empty
[[ -s empty ]] || echo "empty is empty"
[[ -d /etc && -r /etc/hostname ]] && echo "etc is a readable dir"
```

```text
newer
empty is empty
etc is a readable dir
```

### 7.4 The `&&`/`||` trap and `case`

```bash
up() { return 1; }
up && echo started || echo "failed-or-echo-failed"
true && false || echo "ran because false failed (not because true failed)"
case "release-2026.tar.gz" in *.tar.gz|*.tgz) echo tarball ;; *.zip) echo zip ;; *) echo other ;; esac
```

```text
failed-or-echo-failed
ran because false failed (not because true failed)
tarball
```

The second line is the trap in miniature: the first command succeeded and the `||` branch still ran.

### 7.5 curl, the honest way

Start the lab's stub (or use your C02 `brewbase-orders` on port 3000) and try:

```bash
U=http://127.0.0.1:13080/healthz           # the lab stub; mode file says "error"
curl -s "$U"; echo "rc=$?"
curl -fsS "$U"; echo "rc=$?"
curl -fsS -o /dev/null -w '%{http_code}\n' "$U"; echo "rc=$?"
# mode "slow" (answers after 3 s):
curl -fsS -m 2 "$U"; echo "rc=$?"
curl -fsS -m 2 http://127.0.0.1:13999/healthz; echo "rc=$?"   # nothing listening
```

```text
database unavailable
rc=0
curl: (22) The requested URL returned error: 500
rc=22
curl: (22) The requested URL returned error: 500
500
rc=22
curl: (28) Operation timed out after 2008 milliseconds with 0 bytes received
rc=28
curl: (7) Failed to connect to 127.0.0.1:13999 after 1 ms: Could not connect to server
rc=7
```

Without `--fail`, a 500 is "success". With `--write-out`, you get the code for your message even when curl fails.

### 7.6 ShellCheck on an inherited script

```bash
cat > sc-demo.sh <<'EOF'
#!/bin/bash
cd /srv/reports
for f in $(ls *.csv); do
  if [ $f == "" ]; then echo empty; fi
  cat $f | wc -l
done
EOF
shellcheck sc-demo.sh
```

```text
In sc-demo.sh line 2:
cd /srv/reports
^-------------^ SC2164 (warning): Use 'cd ... || exit' or 'cd ... || return' in case cd fails.

In sc-demo.sh line 3:
for f in $(ls *.csv); do
         ^---------^ SC2045 (error): Iterating over ls output is fragile. Use globs.
              ^-- SC2035 (info): Use ./*glob* or -- *glob* so names with dashes won't become options.

In sc-demo.sh line 4:
  if [ $f == "" ]; then echo empty; fi
       ^-- SC2086 (info): Double quote to prevent globbing and word splitting.

In sc-demo.sh line 5:
  cat $f | wc -l
      ^-- SC2086 (info): Double quote to prevent globbing and word splitting.
```

(The "Did you mean" suggestions and wiki links are trimmed here.) The fixed version:

```bash
#!/usr/bin/env bash
cd /srv/reports || exit 1
for f in ./*.csv; do
  [[ -e $f ]] || continue
  wc -l < "$f"
done
```

### 7.7 Building the health check, step by step

The lab's reference design, in pieces you can try on ubu1 against C02's service (port 3000) by setting `ORDERS_PORT=3000`, or against the lab stub:

```bash
unit=${ORDERS_UNIT:-brewbase-orders}; port=${ORDERS_PORT:-3000}
systemctl is-active --quiet "$unit"; echo "active? $?"           # 0 active, 3 inactive
systemctl is-active "$unit"                                       # prints active / inactive / failed
ss -ltnH "sport = :$port"                                         # one line if listening, nothing if not
[[ -z $(ss -ltnH "sport = :$port") ]] && echo "nothing listening"
code=$(curl -fsS -m 2 -o /dev/null -w '%{http_code}' "http://127.0.0.1:$port/healthz" 2>/dev/null); rc=$?
echo "curl rc=$rc code=$code"
```

`ss -l` lists listening sockets, `-t` TCP only, `-n` numeric ports, `-H` no header line; the filter `sport = :3000` selects the source port. An empty result means nothing listens. The lab's `check-orders.sh` combines these three checks with a `case` on curl's status.

## 8. Hands-on lab

The full lab is in [`../labs/LAB03_A_Health_Check_Script_For_Brewbase_Orders/README.md`](../labs/LAB03_A_Health_Check_Script_For_Brewbase_Orders/README.md). Summary:

- **Objective:** write `check-orders.sh`, which checks the orders service (systemd state, listening port, `/healthz` within 2 seconds) and exits 0, 1 or 2 for healthy, degraded or down with a one-line message.
- **Environment and cost:** ubu1 (tier `local-vm`); free; about 60 minutes; `sudo` for the test stub.
- **You will:** run `setup.sh` (installs a stub service `c06-lab03-orders` on port 13080 whose behaviour you switch with a mode file), write the script with the layout from section 4.7, test each state by hand, and run `check.sh`.
- **Validation:** the harness makes the stub healthy, slow, broken (HTTP 500) and stopped, and checks the exit status, the one-line message and the run time for each; it also checks an unknown option and ShellCheck.

**Browser practice:** the in-browser terminal has no systemd; there you can practise everything except the `systemctl` check.

## 9. Common mistakes and troubleshooting

| Symptom | Cause | Fix |
|---|---|---|
| Monitoring never alerts although the script prints `FAILED` | Script ends with status 0 | `exit` with a non-zero code on every failure path |
| `[: =: unary operator expected` | Empty unquoted operand in `[ ]` | Quote, or use `[[ ]]` |
| `integer expression expected` / arithmetic syntax error | Empty or non-numeric value in `-lt` or `(( ))` | Validate with `[[ $n =~ ^[0-9]+$ ]]` first |
| Numbers compared wrongly (`9 > 10`) | `<`/`>` inside `[[ ]]` compare strings | `(( a > b ))` or `-gt` |
| `[[ $f == "*.log" ]]` never matches | Quoted right side is literal | Leave the pattern unquoted |
| `[[: not found` | Script run by dash | Bash shebang; run as `./script` |
| Both "OK" and "FAILED" printed | `a && b \|\| c` trap | Use `if` |
| Health check hangs | No timeout on curl | `--max-time 2` |
| curl reports success for an HTTP 500 | No `--fail` | `curl --fail -sS` |
| `exit` inside `( ... )` does not stop the script | Subshell | Use `{ ...; }` |
| `$?` is always 0 when checked | Another command (often `echo`) ran in between | Save it at once: `rc=$?` |

**Debugging:** run with `bash -x`, print `rc=$?` after the command in question, and run each check by hand (`systemctl is-active`, `ss -ltn`, `curl -v`).

**Security note:** health endpoints should not need credentials; if one does, never put the token in the script or on the command line (other users can read process arguments with `ps`). Read it from a file with restricted permissions.

## 10. Best practices

- Write the exit-status table in the header first, then the code.
- One entry point: functions plus `main "$@"` on the last line.
- Errors and usage to stderr, results to stdout.
- Test commands directly in `if`; reserve `&&`/`||` for one-line guards.
- `[[ ]]` for strings and files, `(( ))` for numbers, `case` for dispatching on values.
- Bound every network call with a timeout; use `curl --fail --silent --show-error`.
- Distinct codes for distinct states, including "unknown".
- ShellCheck clean before merging.

## 11. Knowledge check

1. **(Multiple choice)** A health-check script prints `CRITICAL` and then runs `echo "done"` as its last line. What exit status does the monitoring system see? a) 2 b) 1 c) 0 d) it depends on the message
2. **(Practical)** Write one line that leaves the script with status 3 and the message `config missing` on standard error if `/etc/brewbase/check.conf` is not a readable file.
3. **(Conceptual)** Why is `[[ $used > 90 ]]` wrong for a percentage, and what should you write?
4. **(Scenario)** `curl -s http://127.0.0.1:3000/healthz && echo healthy` prints `healthy` while the service answers HTTP 503. Explain and fix.
5. **(Multiple choice)** Which test is true for `f="backup 2026.tar.gz"`? a) `[[ $f == "*.tar.gz" ]]` b) `[[ $f == *.tar.gz ]]` c) `[ $f == *.tar.gz ]` d) `(( $f == *.tar.gz ))`
6. **(Scenario)** A pipeline step is `./migrate.sh && ./notify.sh || ./restore-db.sh`. What can go wrong, and how do you rewrite it?
7. **(Practical)** Write a `case` statement that sets `level` to `ok` for `200`, `degraded` for any `5xx` code and `unknown` otherwise, for a variable `code`.
8. **(Conceptual)** Give two reasons for putting all logic in functions and calling `main "$@"` on the last line.
9. **(Practical)** ShellCheck reports SC2164 for `cd /var/backups`. What is the risk, and what is the fix?

Answers with explanations: [`../exercises/L03_answers.md`](../exercises/L03_answers.md)

## 12. Practical assignment

**Write `check-backup-age.sh`, a monitoring check for the nightly menu backups.**

**Context.** Brewbase writes a backup archive into `/srv/backups/menu` every night. Monitoring should warn when the newest one is old or empty and go critical when there is none or it is very old.

**Requirements.**

1. Usage `check-backup-age.sh [-h] DIR`; `-h` prints usage and exits 0; any other wrong usage exits 3.
2. `WARN_HOURS` (default 26) and `CRIT_HOURS` (default 50) come from the environment; if either is not a whole number or `WARN_HOURS >= CRIT_HOURS`, print an `UNKNOWN:` line and exit 3. If `DIR` is not a readable directory, `UNKNOWN`, exit 3.
3. Find the newest regular file in `DIR` using a glob loop and `-nt` (no `ls`).
4. Print exactly one line and exit: `CRITICAL:` (2) if there is no file or the newest is at least `CRIT_HOURS` old; `WARNING:` (1) if it is empty (`-s`) or at least `WARN_HOURS` old; otherwise `OK:` (0). Include the file name and age in hours.
5. Use the layout from section 4.7 (header with exit table, `readonly` constants, `main "$@"`). `shellcheck` reports nothing.

**Acceptance criteria** (create test files with `touch -d '30 hours ago' FILE`):

- Empty directory: `CRITICAL`, status 2.
- One non-empty file 30 hours old: `WARNING ... 30h old`, status 1.
- Newest file empty: `WARNING ... empty`, status 1.
- Newest file fresh and non-empty: `OK`, status 0.
- `WARN_HOURS=x`: `UNKNOWN`, status 3. No argument: usage on stderr, status 3.

Hints (open only after a real attempt): [`../exercises/L03_hints.md`](../exercises/L03_hints.md) · Reference solution (open last): [`../exercises/L03_solution.md`](../exercises/L03_solution.md)

## 13. Lesson summary

- Every command returns an exit status: 0 success, non-zero failure; `$?` holds the last one; 126/127/128+N have fixed meanings.
- `if` runs a command and tests its status; `case` matches glob patterns; `&&`/`||` are guards, and `a && b || c` is not if-then-else.
- `[[ ]]` for strings (patterns, `=~`) and files in Bash; `[ ]` with quotes for `sh`; `(( ))` for numbers.
- File tests: `-e -f -d -L -r -w -x -s -nt -ot`.
- Script layout: shebang, header with exit-status table, `readonly` constants, functions, `main "$@"`.
- curl for scripts: `--fail --silent --show-error --max-time`, and map its codes (22, 28, 7) to your own.
- ShellCheck catches the classic bugs; fix causes, disable only with a reason.

## 14. Further learning

Optional. Our lesson is complete without these.

- [ShellCheck (shell script linter)](https://www.shellcheck.net/) (Vidar Holen): each code in section 4.9 has a wiki page with the reasoning and fixes.
- [Greg's Wiki BashGuide (with Bash FAQ & Pitfalls)](https://mywiki.wooledge.org/BashGuide) (Greg Wooledge and the #bash community): "Tests and Conditionals" and the Pitfalls entries on `[` and `&&`/`||`.
- [GNU Bash Reference Manual](https://www.gnu.org/software/bash/manual/) (GNU Project): "Bash Conditional Expressions" lists every test operator.
