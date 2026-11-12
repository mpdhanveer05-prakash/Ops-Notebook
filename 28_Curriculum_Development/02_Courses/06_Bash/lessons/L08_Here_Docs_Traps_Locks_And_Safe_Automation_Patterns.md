---
id: C06-L08
course: C06
module: C06-M3
title: Here-docs, traps, locks and safe automation patterns
level: intermediate
type: hands-on
estimated_minutes: 135
prerequisites: [C06-L07]
environment: local-vm
cost: "Free"
tools: ["ubu1: Ubuntu Server 24.04 LTS (C02-L02) with the /srv/brewbase-web layout from C02-LAB05", "GNU Bash 5.2", "util-linux flock and logger (2.39)", "coreutils timeout, mktemp, mv -T (9.4)", "curl 8.5", "envsubst (gettext-base)", "Python 3.12 (lab test server only)"]
diagrams: [C06-D04]
labs: [C06-LAB08]
browser: {runtime: linux, mode: full}
deprecations: []
status: draft
last_reviewed: 2026-11-12
validated_on: null
---

# Here-docs, traps, locks and safe automation patterns

## 1. Lesson introduction

Brewbase deploys its website by switching a symbolic link: `/srv/brewbase-web/current` points to `releases/1.0.0`, and a deploy downloads `1.1.0`, unpacks it and points `current` at it (you built that layout in C02-LAB05). The first deploy script did it in the obvious way: `rm -rf current; mkdir current; curl ... | tar -x -C current`. It worked in testing. In production it was interrupted twice by a flaky network, leaving a half-unpacked site; once two engineers deployed at the same moment and each overwrote the other's files; and its temporary downloads slowly filled `/tmp`.

None of those are exotic failures. Anything that runs unattended will eventually be interrupted, run twice at once, run again after a partial failure, or meet a slow or briefly broken dependency. Bash has the building blocks to handle all of them: **here-documents** to generate configuration, **`trap`** to clean up on exit and interruption, **`mktemp`** for safe temporary files, **`flock`** to prevent overlapping runs, **`timeout`** and **retry loops with backoff** for slow and flaky dependencies, **atomic renames** to switch state in one step, **idempotent check-then-change** logic and a **dry-run** mode, and **`logger`** to record what happened in the journal.

**The problem this lesson solves:** you will learn each of those patterns and combine them into a release-switch script that, whatever happens, leaves the site serving either the old or the new release and leaves no temporary files behind.

## 2. Prerequisites

- C06-L07: strict mode, `die`, explicit checks.
- C06-L05: functions and argument parsing.
- C02-L05: the `/srv/brewbase-web` layout with `releases/` and the `current` symbolic link; `ln -s`.
- C02-L10 (processes and signals) and C02-L12 (the journal) help but are not required.

**Self-check:**
1. What does `ln -sfn new current` do, and is it a single step?
2. Which signal does Ctrl+C send, and which does `kill` send by default?
3. What does `${VAR:?}` do?

## 3. Learning objectives

After this lesson you will be able to:

1. **Generate** configuration files with here-documents, choosing quoted or unquoted delimiters deliberately.
2. **Clean up** temporary files and child processes on exit, error and interrupt with `trap` and `mktemp`.
3. **Prevent** overlapping runs with `flock`, and **bound** slow commands with `timeout` and retries with backoff.
4. **Make** a script idempotent with check-before-change logic and a dry-run mode, and **log** to the journal with `logger`.

## 4. Conceptual explanation

### 4.1 Here-documents and here-strings

A **here-document** feeds several lines of text to a command's standard input, written inline in the script:

```bash
cat >"$conf" <<EOF
BB_VERSION=$version
BB_SWITCHED_AT=$(date -u +%Y-%m-%dT%H:%M:%SZ)
EOF
```

Everything up to a line containing only the **delimiter** (`EOF` by convention, any word works) is the input. The delimiter's quoting decides what happens to the text:

| Form | Inside the body | Use for |
|---|---|---|
| `<<EOF` | `$var`, `$(cmd)`, `$((...))` and `\` escapes are expanded | Text that should contain your script's values |
| `<<'EOF'` (any quoting of the word, also `<<"EOF"` or `<<\EOF`) | Nothing is expanded: the text is literal | Text that contains `$` for *another* program: a script, an NGINX config with `$host`, a systemd unit with `$MAINPID` |
| `<<-EOF` | Leading **tab** characters (not spaces) are removed from each line and from the delimiter line | Indenting a here-doc inside a function; fragile because editors convert tabs to spaces |

Choosing wrongly is a classic bug: writing an NGINX config with `<<EOF` turns `$host` and `$remote_addr` into empty strings (they are unset shell variables), and the config silently changes meaning. Writing a script's own values with `<<'EOF'` leaves the literal text `$version` in the file. When you need both, use an unquoted delimiter and escape the `$` that must stay: `\$host`.

A **here-string** `<<< "text"` feeds one string (plus a newline) to standard input: `read -r a b <<< "$line"`, `grep -c x <<< "$output"`. It replaces `echo "$x" | cmd` without creating a pipeline subshell.

### 4.2 Templating configuration safely

For more than a few lines, keep the template in its own file and fill it in. **`envsubst`** (package `gettext-base`, installed on Ubuntu 24.04) replaces `$VAR` and `${VAR}` with environment variable values:

```bash
export SITE=brewbase.test PORT=8080
envsubst '${SITE} ${PORT}' < site.conf.tpl > site.conf
```

The argument `'${SITE} ${PORT}'` is a **list of variables to replace**; everything else (such as NGINX's `$document_root`) stays untouched. Without it, `envsubst` replaces *every* `$word` it finds, with empty text for unset variables. Only exported variables are visible to it.

Rules for generated configuration:

- **Validate inputs before writing** (a version string, a port number) so a bad value cannot produce a broken file.
- **Write to a temporary file, check it, then move it into place** (4.6), so readers never see a half-written file. Run the program's own check where one exists: `nginx -t`, `sshd -t`, `visudo -c`, `systemd-analyze verify`.
- **Mark generated files** with a header comment saying which script owns them.
- Never paste untrusted input into a template that will be executed (a shell script, a SQL file): quoting rules there are the receiving language's, not Bash's.

### 4.3 `trap`: cleaning up on exit, error and interrupt

`trap 'COMMANDS' SIGNALS...` runs COMMANDS when the shell receives one of the signals or reaches one of Bash's pseudo-signals:

| Trap | Runs when |
|---|---|
| `EXIT` | The script ends for **any** reason: end of file, `exit`, `set -e`, `die`, and after an `INT`/`TERM` handler calls `exit` |
| `ERR` | A command fails in a way that would trigger `set -e` (same exceptions as C06-L07); with `set -E` (errtrace) also inside functions |
| `INT` | Ctrl+C (SIGINT, 2) |
| `TERM` | `kill PID`, `systemctl stop`, `timeout` (SIGTERM, 15) |
| `HUP` | The terminal closed (SIGHUP, 1) |

SIGKILL (`kill -9`) cannot be trapped: nothing runs, which is why cleanup must also cope with leftovers from earlier runs (for example by putting temporary directories in a known place and removing old ones).

The standard pattern is **one cleanup function on `EXIT`**, and `INT`/`TERM` handlers that simply exit with the conventional status, which then triggers `EXIT`:

```bash
tmp=""
cleanup() {
  local status=$?                      # the status the script is exiting with
  [[ -n $tmp ]] && rm -rf -- "$tmp"
  exit "$status"
}
trap cleanup EXIT
trap 'exit 130' INT                    # 128 + 2
trap 'exit 143' TERM                   # 128 + 15
tmp=$(mktemp -d)
```

Details that matter:

- **Single-quote the trap command** so variables are expanded when the trap runs, not when it is set.
- **Set the trap before creating what it cleans up**, and make cleanup safe when that thing does not exist yet (`[[ -n $tmp ]]`).
- **Save `$?` first** in the cleanup function; any command in it changes `$?`.
- **Bash runs a trap only after the current foreground command finishes.** If the script is waiting for a 5-minute `curl` when Ctrl+C arrives, the terminal sends SIGINT to `curl` as well (same process group) and it stops; but a `kill -TERM` sent to the script's PID alone waits for `curl` to finish first. Bounding commands with `--max-time` or `timeout` keeps that wait short. (Running long commands in the background and `wait`ing for them makes traps run immediately; that is an advanced pattern.)
- **Child processes:** if the script starts background jobs, the cleanup function should stop them: `kill $(jobs -p) 2>/dev/null`.
- An `ERR` trap is useful for reporting *where* a script failed: `trap 'echo "failed at line $LINENO: $BASH_COMMAND" >&2' ERR`.

### 4.4 `mktemp`: temporary files and directories

Never build temporary names by hand (`/tmp/myscript.$$`): another process or user can predict them, and two runs can collide. `mktemp` creates a file (or with `-d` a directory) with a random name, safe permissions (0600/0700) and no race:

```bash
tmpfile=$(mktemp)                                  # /tmp/tmp.XXXXXXXXXX
tmpdir=$(mktemp -d)                                # a private directory
work=$(mktemp -d "$ROOT/.switch-tmp.XXXXXX")       # in a chosen place, with a recognisable prefix
```

Put temporary files **on the same filesystem as their final destination** whenever you will `mv` them into place: a rename within one filesystem is atomic, while a "move" across filesystems is a copy plus a delete. `/tmp` is often a separate `tmpfs`, may be mounted `noexec` (C06-L06), and is cleaned by systemd-tmpfiles; a directory beside the target avoids all three issues.

### 4.5 Locks with `flock`

Two copies of a deploy, a backup or a cron job running at the same time corrupt each other's work. **`flock`** (util-linux) takes an advisory lock on a file; a second process asking for the same lock either waits or gives up. The lock belongs to an open file descriptor and is released automatically when that descriptor closes, which includes the process exiting or being killed with SIGKILL. That is why `flock` has **no stale locks**: a crashed run cannot leave the lock held, unlike "create a lock file and delete it at the end" schemes, where a crash leaves a file that blocks every future run until someone deletes it by hand.

In a script, open a descriptor on the lock file for the whole run:

```bash
exec 9>"$ROOT/.switch.lock"                        # open (create) the lock file on fd 9
if ! flock --nonblock 9; then                      # -n: fail at once if someone else holds it
  echo "another switch is running" >&2
  exit 3
fi
# ... the rest of the script runs while holding the lock ...
```

`flock --timeout 30 9` waits up to 30 seconds instead. For a single command, `flock -n /run/lock/backup.lock backup.sh` wraps it without changing the script, a common idiom in crontabs. Locks are **advisory**: they only protect against other processes that also use `flock` on the same file. Put lock files somewhere that survives as long as the thing they protect and is writable by the script's user (`/run/lock`, or beside the data).

### 4.6 Atomic changes with `mv`

A **rename within one filesystem is atomic**: every other process sees either the old name or the new one, never a partial state. That makes `mv` the tool for safe changes:

- **Files:** write `config.tmp`, check it, `mv config.tmp config`. Readers never see half a file.
- **Directories:** prepare `releases/1.1.0` completely in a temporary directory beside it, then `mv` it into place.
- **Symbolic links:** `ln -sfn releases/1.1.0 current` is *not* atomic: it removes the old link and creates a new one, and a request can arrive in between and find nothing. The atomic way is to create the new link under a temporary name and rename it over the old one. `mv -T` (GNU) treats the destination as a file to replace, rather than a directory to move into:

```bash
ln -s releases/1.1.0 "$tmp/current"
mv -T -- "$tmp/current" "$ROOT/current"
```

### 4.7 `timeout`, retries, backoff and jitter

Slow and flaky dependencies need two separate defences.

**Bound the time** of every command that talks to something outside the machine. Many tools have their own limit (`curl --max-time`, `ssh -o ConnectTimeout=5`); for the rest, coreutils **`timeout`** runs a command and sends it SIGTERM after a duration: `timeout 30 rsync ...`. It exits **124** when the limit was hit; `timeout -k 5 30 cmd` also sends SIGKILL 5 seconds later if the command ignores SIGTERM.

**Retry transient failures** (a 503, a connection reset, a busy lock), but not permanent ones forever. A good retry loop has a maximum number of attempts, waits longer after each failure (**exponential backoff**: 1, 2, 4, 8 seconds), and adds a small random **jitter** so that many clients that failed together do not all retry at the same instant:

```bash
for ((attempt = 1; attempt <= retries; attempt++)); do
  curl --fail -sS --max-time 20 -o "$dest" "$url" && break
  ((attempt == retries)) && die 1 "download failed after $retries attempts"
  delay=$(awk -v b="$backoff" -v a="$attempt" -v r="$RANDOM" 'BEGIN { printf "%.2f", b * 2^(a-1) + (r % 50) / 100 }')
  echo "attempt $attempt failed; retrying in ${delay}s" >&2
  sleep "$delay"
done
```

`$RANDOM` is a Bash variable giving a new number from 0 to 32767 each time; `awk` does the fractional arithmetic Bash cannot. Do not retry errors that cannot improve, such as a 404 for a version that does not exist; with `curl --fail` both give exit 22, so check `%{http_code}` if the difference matters. (The lab's script retries both, which only costs a few seconds.)

### 4.8 Idempotency, `--dry-run` and `--verbose`

An **idempotent** script can run again after success, or after a failure halfway, and end in the same correct state. The recipe is **check, then change**: before each action, test whether its result already exists.

| Action | Check first |
|---|---|
| Create a directory | `mkdir -p` (already idempotent) |
| Download and unpack release X | `[[ -f releases/X/index.html ]]` (complete, not just present) |
| Switch `current` to X | `[[ $(readlink current) == releases/X ]]` |
| Add a line to a config file | `grep -qxF "$line" "$file" \|\| echo "$line" >> "$file"` |
| Create a user | `id "$user" >/dev/null 2>&1 \|\| useradd ...` |

Combined with atomic steps, idempotency means a failed run can always be fixed by running the script again.

Two conventions make scripts safer to operate:

- **`--dry-run`** (also `-n` in many tools): do all validation and print what *would* change, but change nothing. Implement it at the decision points (`if $dry_run; then say "would ..."; return; fi`), not by sprinkling `echo` in front of commands.
- **`--verbose`** (`-v`): print progress details to stderr; quiet by default, so cron mail and CI logs stay readable.

### 4.9 Logging to the journal with `logger`

A script run by cron or a systemd timer has no one watching its terminal. **`logger`** (util-linux) writes a message to the system log, which on Ubuntu 24.04 is the systemd journal:

```bash
logger -t switch-release "switched current to releases/1.1.0"
logger -t switch-release -p user.err "download failed after 4 attempts"
journalctl -t switch-release --since today
```

`-t` sets the **tag** (the `SYSLOG_IDENTIFIER` field) you filter by with `journalctl -t`; `-p` sets the priority (`user.info` by default; `user.warning`, `user.err`). Log one line per significant event (start, change made, failure with reason), not every step. Scripts run *as* systemd services do not need `logger` for their stderr, which the journal already captures, but tagging still helps when several scripts write to one unit's log.

### Key terms

- **Here-document / here-string**: inline multi-line input (`<<EOF`) / one-string input (`<<<`).
- **Quoted delimiter**: `<<'EOF'`, a here-doc with no expansion.
- **`envsubst`**: fills `$VAR` placeholders from environment variables.
- **`trap`**: commands run on a signal or on `EXIT`/`ERR`.
- **`mktemp`**: creates uniquely named temporary files and directories safely.
- **`flock`**: advisory lock held through an open file descriptor; released when it closes.
- **Atomic rename**: `mv` within one filesystem; readers see old or new, never partial.
- **Exponential backoff with jitter**: retry delays that double, plus randomness.
- **Idempotent**: running again changes nothing more; check, then change.
- **`logger`**: writes tagged messages to the system journal.

## 5. Architecture and working principles

### 5.1 The atomic release switch

```mermaid
%% C06-D04 Atomic release switch with traps and locks
%% Used in: C06-L08. Alt text: A sequence diagram. The operator runs switch-release.sh. The script takes an exclusive flock on the lock file or exits 3 if another run holds it, creates a temporary directory with mktemp next to releases and sets an EXIT trap. It downloads the archive from the release server with retries and backoff, extracts it into the temporary directory, writes config.env from a here-document, moves the finished release into releases with mv, creates a new symlink in the temporary directory and renames it over current with mv -T. The web server sees either the old or the new release at every moment. On exit, normal or interrupted, the trap removes the temporary directory and the lock is released.
sequenceDiagram
    actor Op as Operator or deploy job
    participant S as switch-release.sh
    participant L as .switch.lock (flock)
    participant T as tmp dir (mktemp -d)
    participant R as release server
    participant FS as releases/ and current
    participant W as web server
    Op->>S: switch-release.sh 1.1.0
    S->>L: exec 9>lock; flock --nonblock 9
    alt lock held by another run
        L-->>S: busy
        S-->>Op: exit 3 "another switch is running"
    else lock acquired
        S->>T: mktemp -d beside releases/; trap cleanup EXIT
        loop up to BB_RETRIES attempts
            S->>R: curl --fail --max-time T
            R-->>S: 503 (retry after backoff 2^n + jitter) or 200 archive
        end
        S->>T: tar -xzf; check index.html; config.env from here-doc
        S->>FS: mv tmp/release releases/1.1.0
        S->>T: ln -s releases/1.1.0 tmp/current
        S->>FS: mv -T tmp/current current (atomic rename)
        W->>FS: every request resolves current: old OR new, never half
        S->>T: EXIT trap: rm -rf tmp dir (also on error, INT, TERM)
        S->>L: fd 9 closed on exit: lock released
        S-->>Op: exit 0 "switched current to releases/1.1.0"
    end
```

*Figure C06-D04: Atomic release switch with traps and locks.*

How to read it:

1. The script first takes an exclusive, non-blocking `flock`; a second run exits 3 at once instead of waiting or interfering.
2. It creates its temporary directory with `mktemp -d` *beside* `releases/` and registers the `EXIT` trap before doing any work.
3. The download is retried with exponential backoff and jitter, each attempt bounded by `--max-time`.
4. The release is unpacked, checked and given its generated `config.env` inside the temporary directory; only a complete release is moved into `releases/`.
5. The switch itself is one atomic rename of a prepared symlink over `current`; the web server resolves `current` to the old or the new release at every instant.
6. On any exit, success, failure, Ctrl+C or `kill`, the trap removes the temporary directory, and closing file descriptor 9 releases the lock.

*Alt text: A sequence diagram. The operator runs switch-release.sh. The script takes an exclusive flock on the lock file or exits 3 if another run holds it, creates a temporary directory with mktemp next to releases and sets an EXIT trap. It downloads the archive from the release server with retries and backoff, extracts it into the temporary directory, writes config.env from a here-document, moves the finished release into releases with mv, creates a new symlink in the temporary directory and renames it over current with mv -T. The web server sees either the old or the new release at every moment. On exit, normal or interrupted, the trap removes the temporary directory and the lock is released.*

### 5.2 Working principles

- **Prepare everything aside, then switch in one atomic step.**
- **Register cleanup before creating anything that needs cleaning up;** one `EXIT` trap; `INT`/`TERM` just exit.
- **One run at a time:** `flock` on a file descriptor, non-blocking for interactive tools, with a timeout for queued jobs.
- **Every external call bounded in time and retried sensibly.**
- **Check, then change:** a second run is harmless; a failed run is fixed by running again.
- **Quote the here-doc delimiter unless you want expansion;** validate before generating.
- **Tell the journal what changed.**

## 6. Real-world engineering examples

**Capistrano-style releases.** The `releases/` directory plus a `current` symlink is a long-established deployment layout (popularised by the Ruby tool Capistrano and copied by many others). Its main benefit is exactly the atomic switch and the instant rollback: pointing `current` back at the previous release is one rename. Replacing `ln -sfn` with the rename-over pattern removes the brief moment between unlink and create in which a request can find no `current` at all.

**The overlapping cron job.** A five-minute cron job that synchronised product images usually took two minutes. During a slow storage day it took seven, so the next run started while the first was still copying, and the two deleted each other's partial files. Wrapping the cron line in `flock -n /run/lock/image-sync.lock` made the late run skip instead of overlapping; `timeout 280` made sure no run could exceed its slot.

**The thundering herd.** When a package mirror briefly failed, hundreds of build agents retried every second in lockstep, keeping it overloaded. Exponential backoff with jitter spread the retries out and let the mirror recover. Jitter is a few characters of code and is the difference between a polite client and an accidental denial-of-service tool.

## 7. Technical demonstration

Commands for **ubu1** (Bash 5.2, util-linux 2.39).

> **About the outputs:** 7.1-7.4 were run with GNU Bash 5.3, coreutils and gettext `envsubst` in Git Bash on the author's workstation. `flock`, `logger` and symbolic links are not available there, so 7.5 and most of 7.6 show the **expected** Ubuntu output, marked as such. The lab's reference script was checked with `bash -n` and ShellCheck, and its download-with-retries function was run against the lab's test server; the whole script has not yet been run on Linux. Temporary names, dates and jitter values will differ.

### 7.1 Here-doc delimiters

```bash
ver=1.4.2
cat <<EOF
unquoted: version=$ver home=\$HOME year=$(date -u +%Y)
EOF
cat <<'EOF'
quoted: version=$ver $(date)
EOF
read -r a b <<< "first second"; echo "a=$a b=$b"
```

```text
unquoted: version=1.4.2 home=$HOME year=2026
quoted: version=$ver $(date)
a=first b=second
```

### 7.2 `envsubst` with an explicit variable list

```bash
printf 'server_name ${SITE};\nlisten ${PORT};\nroot $document_root;\n' > site.conf.tpl
SITE=brewbase.test PORT=8080 envsubst '${SITE} ${PORT}' < site.conf.tpl
```

```text
server_name brewbase.test;
listen 8080;
root $document_root;
```

NGINX's own `$document_root` was left alone because it was not in the list.

### 7.3 Traps

```bash
bash -c 'tmp=$(mktemp -d); trap "rm -rf \"$tmp\"; echo cleaned $tmp >&2" EXIT; touch "$tmp/x"; echo working; exit 3'; echo "rc=$?"
bash -c 'trap "echo EXIT trap ran, status \$?" EXIT; trap "echo got INT; exit 130" INT; kill -INT $$; echo not reached'; echo "rc=$?"
```

```text
working
cleaned /tmp/tmp.xn2ixr7a22
rc=3
got INT
EXIT trap ran, status 130
rc=130
```

The script's exit status survived the cleanup. (The first trap uses double quotes, so `$tmp` was expanded when the trap was set; that works because `tmp` was already assigned, but single quotes are the safer habit.) An `ERR` trap reports where a failure happened:

```bash
bash -c 'set -E; trap '"'"'echo "ERR at line $LINENO: status $?" >&2'"'"' ERR; false; echo after'
```

```text
ERR at line 1: status 1
after
```

Without `set -e` the script continued after reporting.

### 7.4 `timeout` and backoff delays

```bash
timeout 1 sleep 5; echo "timeout rc=$?"
for a in 1 2 3 4; do awk -v b=1 -v a="$a" -v r="$RANDOM" 'BEGIN { printf "attempt %d delay %.2f\n", a, b * 2^(a-1) + (r % 50) / 100 }'; done
```

```text
timeout rc=124
attempt 1 delay 1.24
attempt 2 delay 2.46
attempt 3 delay 4.00
attempt 4 delay 8.29
```

### 7.5 `flock` (expected output on ubu1)

```bash
exec 9>/tmp/demo.lock; flock -n 9 && echo "got the lock"
bash -c 'exec 8>/tmp/demo.lock; flock -n 8 || echo "another process: refused, status $?"'
exec 9>&-
bash -c 'exec 8>/tmp/demo.lock; flock -n 8 && echo "after closing fd 9: got it"'
```

```text
got the lock
another process: refused, status 1
after closing fd 9: got it
```

The lock disappeared the moment the descriptor was closed; there is no file to delete.

### 7.6 The release switch in action

With the lab's test server running in another terminal (`python3 ~/c06-lab08/release_server.py ~/c06-lab08/dist 18088 --fail-first 2`):

```bash
export BB_WEB_ROOT=~/c06-lab08/srv/brewbase-web
~/c06-lab08/switch-release.sh -v 1.1.0; echo "rc=$?"
readlink "$BB_WEB_ROOT/current"; cat "$BB_WEB_ROOT/current/config.env"
~/c06-lab08/switch-release.sh 1.1.0; echo "rc=$?"
journalctl -t switch-release -n 1 --no-pager
```

```text
switch-release: download attempt 1/4: http://127.0.0.1:18088/brewbase-web-1.1.0.tar.gz
curl: (22) The requested URL returned error: 503
switch-release: download failed, retrying in 1.31s
switch-release: download attempt 2/4: http://127.0.0.1:18088/brewbase-web-1.1.0.tar.gz
curl: (22) The requested URL returned error: 503
switch-release: download failed, retrying in 2.07s
switch-release: download attempt 3/4: http://127.0.0.1:18088/brewbase-web-1.1.0.tar.gz
switch-release: switched current to releases/1.1.0 (was 'releases/1.0.0')
rc=0
releases/1.1.0
# generated by switch-release - do not edit
BB_VERSION=1.1.0
BB_SWITCHED_AT=2026-11-12T20:41:07Z
switch-release: 1.1.0 is already current; nothing to do
rc=0
```

The retry lines match what the `download` function printed against the real test server on the author's workstation; the remaining lines are the expected output on ubu1. `journalctl` then shows the tagged `switched current to releases/1.1.0` line.

## 8. Hands-on lab

The full lab is in [`../labs/LAB08_A_Safe_Release_Switch_Script/README.md`](../labs/LAB08_A_Safe_Release_Switch_Script/README.md). Summary:

- **Objective:** write `switch-release.sh` for the `/srv/brewbase-web` layout from C02-LAB05: download a release archive from a local test server with retries, unpack it into a temporary directory, generate `config.env` from a here-doc, switch the `current` symlink atomically, and clean up on any failure.
- **Environment and cost:** ubu1 (tier `local-vm`); free; about 90 minutes; no `sudo` (the lab uses `~/c06-lab08/srv/brewbase-web`).
- **You will:** run `setup.sh` (release archives, a layout with `current -> releases/1.0.0`, the test server), build the script pattern by pattern, and run `check.sh`.
- **Validation:** the harness makes the download fail twice, runs two copies at once, kills one mid-download, asks for a version that does not exist, repeats a version and uses `--dry-run`; after each case `current` must point to a complete release and no temporary files may remain.

**Browser practice:** the lab also runs in this lesson's in-browser Linux terminal if it provides Python 3 and `flock`.

## 9. Common mistakes and troubleshooting

| Symptom | Cause | Fix |
|---|---|---|
| Generated NGINX config lost `$host`, `$uri` | Unquoted here-doc expanded them | `<<'EOF'`, or escape: `\$uri` |
| Generated file contains `$version` literally | Quoted delimiter | `<<EOF` |
| `<<-EOF` "does not find" the end | Indented with spaces, not tabs | Do not indent the delimiter, or use tabs |
| Temporary files pile up in `/tmp` | No `EXIT` trap, or trap set after an early `exit` | Set the trap right after creating the temp directory, before any other step |
| Trap uses an old value | Double-quoted trap command expanded at set time | Single quotes |
| Script killed with `kill`, cleanup ran only after a long wait | Trap waits for the foreground command | Bound commands with `--max-time` / `timeout` |
| Second run blocks forever | `flock` without `-n` or `--timeout` | `flock --nonblock` or `--timeout N` |
| "Stale lock" after a crash | Lock-file-exists scheme | Use `flock`; it is released with the descriptor |
| Site briefly 404s during a deploy | `ln -sfn` or `rm` + `ln` | Rename a prepared link with `mv -T` |
| `mv` of the release is slow and not atomic | Temp directory on another filesystem (`/tmp`) | `mktemp -d` beside the destination |
| Retries hammer a broken server | No backoff or jitter, or retrying permanent errors | Exponential backoff with jitter, a maximum, and no retry on 4xx where it matters |
| `logger: command not found` in a container | util-linux not installed | Make journal logging optional (`command -v logger`) |

**Debugging:** run the script with `bash -x` and `-v`; list leftovers with `find "$BB_WEB_ROOT" -maxdepth 1 -name '.*'`; check who holds a lock with `lslocks` (util-linux) or `fuser -v FILE`.

## 10. Best practices

- Here-docs: quote the delimiter unless you mean to expand; escape the odd `$` that must stay.
- One `EXIT` trap with a cleanup function that preserves the exit status; `INT`/`TERM` handlers call `exit 130`/`exit 143`.
- `mktemp` (with `-d` when you need several files), next to the destination for atomic moves.
- `flock` on a dedicated descriptor for the whole run; non-blocking with a distinct exit code.
- Bound every external command; retry transient failures with capped exponential backoff and jitter.
- Prepare aside, validate, then rename into place; check, then change; `--dry-run` at decision points.
- Log changes and failures with `logger -t NAME`.

## 11. Knowledge check

1. **(Multiple choice)** A script writes an NGINX config with `cat > site.conf <<EOF` containing `proxy_set_header Host $host;`. What ends up in the file? a) `$host` b) `Host ;` with an empty value c) an error d) the machine's hostname
2. **(Practical)** Write the trap setup that removes `$tmp` when the script exits for any reason, keeps the original exit status, and exits 130 on Ctrl+C.
3. **(Conceptual)** Why does `flock` not leave stale locks after a crash, when a "lock file that exists while running" scheme does?
4. **(Scenario)** A deploy uses `ln -sfn releases/1.2.0 current`. Users occasionally get errors during deploys. Explain why and show the atomic replacement.
5. **(Practical)** Write a retry loop that tries `curl --fail -sS --max-time 10 -o out "$url"` at most 5 times with delays of about 1, 2, 4 and 8 seconds plus jitter.
6. **(Multiple choice)** `timeout 30 ./sync.sh` exits with 124. What happened? a) `sync.sh` failed with 124 b) `sync.sh` ran longer than 30 seconds and was sent SIGTERM c) `timeout` was not found d) `sync.sh` was killed with SIGKILL
7. **(Scenario)** Your script creates its temporary directory with `mktemp -d` (in `/tmp`) and then `mv`s the prepared release into `/srv/brewbase-web/releases/`. What two problems can this cause, and what is the fix?
8. **(Practical)** Give the commands to log "backup finished" with the tag `brewbase-backup` and to show today's lines with that tag.
9. **(Conceptual)** What makes a script idempotent? Give two check-then-change examples.

Answers with explanations: [`../exercises/L08_answers.md`](../exercises/L08_answers.md)

## 12. Practical assignment

**Write `render-site-conf.sh`, a safe generator for the Brewbase NGINX site configuration.**

**Requirements.**

1. Usage `render-site-conf.sh [--dry-run] SERVER_NAME PORT OUTFILE`. Validate the server name (lower-case letters, digits, dots and dashes) and the port (1-65535); usage errors exit 2. The directory of `OUTFILE` must exist and be writable (else exit 1).
2. Generate the config from a **here-document** containing your script's values (`listen PORT;`, `server_name NAME;`, `root /srv/brewbase-web/current;`) **and** NGINX's own variables kept literal (`try_files $uri $uri/ =404;`), with a "generated by" header.
3. Hold a non-blocking `flock` on `OUTFILE.lock` for the whole run; if it is taken, exit 3.
4. Write to a `mktemp` file **in the same directory**, then `mv` it over `OUTFILE`; the temporary file must be removed on every exit path (trap).
5. **Idempotent:** if the generated content equals the existing file, print that it is up to date and change nothing (not even the modification time).
6. `--dry-run` shows the new content (or a diff against the existing file) and writes nothing.
7. Log each real write with `logger -t render-site-conf` when `logger` exists. ShellCheck clean.

**Acceptance criteria.**

- First run writes the file; the file contains `listen 8080;` and the literal `try_files $uri $uri/ =404;`.
- Second run with the same arguments prints "already up to date" and leaves the modification time unchanged.
- `--dry-run` writes nothing; an invalid port exits 2.
- No `.brewbase.conf.*` temporary files remain after any run, including one interrupted with Ctrl+C.

Hints (open only after a real attempt): [`../exercises/L08_hints.md`](../exercises/L08_hints.md) · Reference solution (open last): [`../exercises/L08_solution.md`](../exercises/L08_solution.md)

## 13. Lesson summary

- `<<EOF` expands, `<<'EOF'` does not, `<<-EOF` strips leading tabs; `<<<` feeds one string. `envsubst 'list'` fills templates without touching other `$` signs.
- `trap cleanup EXIT` plus `trap 'exit 130' INT` and `trap 'exit 143' TERM`; save `$?` first; SIGKILL cannot be trapped.
- `mktemp` / `mktemp -d` for safe temporary names, placed beside their destination.
- `flock -n` on an open descriptor prevents overlapping runs and cannot go stale.
- `timeout` bounds commands (124 on timeout); retries use capped exponential backoff with jitter.
- `mv` within a filesystem is atomic: write aside, then rename; switch symlinks with `ln -s` + `mv -T`.
- Idempotent scripts check, then change; `--dry-run` and `--verbose` make them safe to operate; `logger -t` records what they did.

## 14. Further learning

Optional. Our lesson is complete without these.

- [GNU Bash Reference Manual](https://www.gnu.org/software/bash/manual/) (GNU Project): "Here Documents", "Here Strings" and the `trap` builtin.
- [Greg's Wiki BashGuide (with Bash FAQ & Pitfalls)](https://mywiki.wooledge.org/BashGuide) (Greg Wooledge and the #bash community): the FAQ entries on locking and on safe temporary files.
- [The Art of Command Line](https://github.com/jlevy/the-art-of-command-line) (Joshua Levy and community): includes tips on `flock`, `timeout` and robust one-liners.
