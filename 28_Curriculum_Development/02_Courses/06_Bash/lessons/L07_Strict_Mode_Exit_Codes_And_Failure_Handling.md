---
id: C06-L07
course: C06
module: C06-M3
title: Strict mode, exit codes and failure handling
level: intermediate
type: hands-on
estimated_minutes: 135
prerequisites: [C06-L06]
environment: local-vm
cost: "Free"
tools: ["ubu1: Ubuntu Server 24.04 LTS (C02-L02); rocky1 works the same", "GNU Bash 5.2", "GNU tar 1.35 and gzip 1.12", "ShellCheck (0.9.0 in the Ubuntu 24.04 archive)"]
diagrams: [C06-D03]
labs: [C06-LAB07]
browser: {runtime: linux, mode: full}
deprecations: []
status: draft
last_reviewed: 2026-11-12
validated_on: null
---

# Strict mode, exit codes and failure handling

## 1. Lesson introduction

For six weeks the Brewbase nightly backup e-mailed "backup OK". Then someone needed to restore the menu database, opened last night's archive and found it empty. So was every archive since the source directory was renamed. The script had `set -e` at the top, so everyone assumed any failure would stop it. But `tar` failed *inside a pipeline* (`tar ... | gzip > archive`), and a pipeline's status is that of its last command, `gzip`, which happily compressed nothing. The verification step was written `local files=$(tar -tzf ...)`, which can never fail. And the week before, when a config line was deleted, the clean-up step `rm -rf "$DEST_DIR/$PRUNE_DIR"` removed the whole backup folder.

`set -euo pipefail`, often called **strict mode**, is a good default for scripts. It is also widely misunderstood. `set -e` has a list of situations in which it deliberately does nothing, and the bugs above live exactly in that list. A script is robust not because of one line at the top but because every failure that matters is either caught automatically *or* checked explicitly, and because destructive commands refuse to run with empty values.

**The problem this lesson solves:** you will learn what `set -e`, `set -u` and `set -o pipefail` each do, at least six situations in which `set -e` does not stop a script, how to detect failures explicitly with `|| die`, `PIPESTATUS` and checked command substitutions, how to diagnose a script that reports success while doing the wrong thing, and how to guard destructive commands against empty variables. In the lab you fix the backup that always succeeded.

## 2. Prerequisites

- C06-L03 (exit statuses, `if`, `&&`/`||`), C06-L05 (functions, `local`), C06-L06 (tracing).
- C02-L05: `tar` and `gzip`.

**Self-check:**
1. What is the exit status of the pipeline `false | true`?
2. What does `${var:?message}` do when `var` is empty?
3. Why is `a && b || c` not the same as if-then-else?

## 3. Learning objectives

After this lesson you will be able to:

1. **Explain** what `set -e`, `set -u` and `set -o pipefail` each do and **demonstrate** at least four cases where `set -e` does not stop a script.
2. **Detect** and **handle** failures explicitly with `|| die`, `PIPESTATUS` and checked command substitutions.
3. **Diagnose** a script that reports success while doing the wrong thing.
4. **Prevent** destructive commands from running with empty or unset variables.

## 4. Conceptual explanation

### 4.1 The three options

| Option | Long form | Effect |
|---|---|---|
| `set -e` | `set -o errexit` | Exit the script when a command fails (non-zero status), **except in the contexts listed in 4.2** |
| `set -u` | `set -o nounset` | Treat expanding an unset variable as an error: print `name: unbound variable` and exit (non-interactive shells) |
| `set -o pipefail` | (no short form) | A pipeline's status is that of the **last command that failed** (rightmost non-zero), not just the last command |

`set -euo pipefail` sets all three. Put it on the second line of the script, not in the shebang (options after `#!/usr/bin/env bash` do not work on Linux) and not only in a sourced library (it would change every script that sources it).

Without `pipefail`, `tar ... | gzip > out` succeeds whenever `gzip` succeeds, whatever `tar` did. With it, the pipeline returns `tar`'s non-zero status, and `set -e` (or your `if`) sees the failure.

### 4.2 Where `set -e` does not stop the script

`set -e` is ignored for a command whose status is being **tested** or **combined**, because the shell cannot know whether you expected it to fail. The full list, with the cases that hide real bugs:

| # | Situation | Example | Why it continues |
|---|---|---|---|
| 1 | Condition of `if`, `elif`, `while`, `until` | `if grep -q x f; then` | A failing condition is normal |
| 2 | Any command in a `&&` or `\|\|` list except the last | `false && echo x` | The list is a decision |
| 3 | A command negated with `!` | `! true` | Same |
| 4 | **Every command inside a function called in one of those contexts** | `if deploy; then` where `deploy` has a failing line in the middle | `set -e` is switched off for the whole call, and the function continues past its failing line |
| 5 | **A failing pipeline stage other than the last** (without `pipefail`) | `false \| true` | Only the last status counts |
| 6 | **A command substitution used in an argument**, not a plain assignment | `echo "[$(false)]"` | The argument's command (`echo`) succeeded |
| 7 | **`local`, `export`, `readonly`, `declare` with a substitution** | `local v=$(false)` | The status is that of `local`, which succeeded (ShellCheck SC2155) |
| 8 | **Inside a command substitution, earlier commands** (without `inherit_errexit`) | `v=$(false; echo out)` | Subshells do not inherit `-e` in Bash's default mode; only the last command's status returns |

Case 4 is the most surprising: writing `if backup; then notify; fi` turns off `set -e` inside `backup` entirely. A function that relies on `set -e` must be called as a plain command, and its result tested afterwards, or it must check its own steps explicitly.

**`shopt -s inherit_errexit`** (Bash 4.4+) makes command substitutions inherit `set -e`, fixing case 8: `v=$(false; echo out)` then stops at `false`. It does not fix cases 6 and 7.

What `set -e` **does** catch: a failing simple command on its own line, a plain assignment `v=$(cmd)` whose substitution fails, the last command of a pipeline (or any stage with `pipefail`), and a failing function called as a plain command.

### 4.3 `set -u` in practice

`set -u` turns typos (`$DEST_DRI`) and missing configuration into immediate errors instead of empty strings. Three idioms keep it practical:

- **Optional variables** use a default: `${VERBOSE-}`, `${1-}`, `${BB_ENV:-staging}`. `${var-}` expands to empty without error when unset.
- **Arrays:** since Bash 4.4, `"${arr[@]}"` of an *empty* array is fine under `set -u`. (Bash 4.3 and older, such as on CentOS 7, treated it as unbound; you may meet `${arr[@]+"${arr[@]}"}` in old scripts for that reason.) Indexing a missing element of an associative array, `${map[nokey]}`, is an unbound-variable error; use `${map[nokey]-}`.
- **Positional parameters:** `$1` when no argument was given is unbound; check `$#` first or use `${1-}`.

`set -u` does not detect *empty* values, only unset ones. A config line `PRUNE_DIR=` passes `set -u` and still produces `rm -rf "$DEST_DIR/"`. Required settings need `${VAR:?}` or an explicit `[[ -n $VAR ]]` check.

### 4.4 `pipefail` and `PIPESTATUS`

With `pipefail` you know *that* a pipeline failed; **`PIPESTATUS`** tells you *which* stage. It is an array of the exit statuses of the most recent foreground pipeline: after `tar ... | gzip`, `${PIPESTATUS[0]}` is tar's status and `${PIPESTATUS[1]}` gzip's. It is overwritten by the next command, even `[[ ]]` or `echo`, so copy it immediately: `codes=("${PIPESTATUS[@]}")`.

Some commands fail *normally* in pipelines under `pipefail`. `grep` exits 1 when nothing matches, so `grep ERROR log | wc -l` "fails" when there are no errors. And a producer such as `yes` or a long `cat` killed by **SIGPIPE** when `head` stops reading exits 141 (128 + 13). Handle them deliberately: `{ grep ERROR log || true; } | wc -l`, or use `grep -c`.

### 4.5 Explicit checks: `die`, `|| die` and checked substitutions

Strict mode is a safety net, not error handling. It stops the script with the failing command's own message (often cryptic) and its own status. For every failure that matters, check explicitly and say what went wrong:

```bash
die() { local status=$1; shift; printf '%s: ERROR: %s\n' "${0##*/}" "$*" >&2; exit "$status"; }

cd "$work" || die 3 "cannot cd to $work"
cp -- "$src" "$dest/" || die 1 "copy of $src to $dest failed"

local files
files=$(tar -tzf "$archive" | wc -l) || die 1 "cannot list $archive"

if ! tar -cf - "$dir" | gzip >"$out"; then
  codes=("${PIPESTATUS[@]}")
  rm -f -- "$out"
  die 1 "archive failed (tar ${codes[0]}, gzip ${codes[1]})"
fi
```

Rules that make this reliable:

- **Declare and assign separately:** `local v; v=$(cmd) || die ...`. Then the assignment's status is the substitution's status.
- **Use `cmd || die`** for single commands; it works whether or not `set -e` is on, and inside functions called from `if`.
- **Check the result, not only the status,** when a command can "succeed" wrongly: an archive with 0 entries, a download of 0 bytes, an HTTP 200 with an error page. `(( files > 0 )) || die ...`, `[[ -s $file ]] || die ...`.
- **Consistent exit codes:** 0 success, 1 the operation failed, 2 usage or configuration error, others documented in the header. Monitoring and callers depend on them (C06-L03).
- **Clean up partial results** before exiting, so a failed run never leaves an empty archive that looks like a good one (C06-L08 does this with `trap`).

### 4.6 Guarding destructive commands

The most dangerous pattern in shell scripting is a path built from variables passed to `rm -rf`, `mv`, `chmod -R` or `find -delete`. If a variable is empty or unset, the path silently becomes a parent directory, or `/`:

```bash
rm -rf "$DEST_DIR/$PRUNE_DIR"      # PRUNE_DIR empty  -> removes DEST_DIR/ (all backups)
rm -rf "$STAGING/"*                # STAGING empty    -> rm -rf /*
```

Guards, from simplest to strongest:

- **`${var:?}` in the path:** `rm -rf -- "${DEST_DIR:?}/${PRUNE_DIR:?}"`. If either is unset or empty, Bash prints `PRUNE_DIR: parameter null or not set` and the command never runs (the script exits). ShellCheck suggests exactly this for `rm -rf "$var/"` (SC2115).
- **Validate configuration once, at the top:** `for name in SRC_DIR DEST_DIR PRUNE_DIR; do [[ -n ${!name-} ]] || die 2 "$name is not set"; done` (`${!name}` is indirect expansion: the value of the variable whose name is in `name`).
- **Check the target is what you expect:** `[[ -d $dir && $dir == /srv/backups/* ]] || die ...`; refuse `/` and `$HOME` explicitly for scripts that take a directory argument.
- **`--`** before paths, so a name starting with `-` is never an option.
- **Prefer narrow operations:** delete specific files (`find "$dir" -maxdepth 1 -name 'menu-*.tar.gz' -mtime +14 -delete`) rather than whole directories.
- **`set -u`** catches unset (not empty) variables as a last line of defence.

### 4.7 When explicit checks beat strict mode

Strict mode has critics, and they have a point: because of the exceptions in 4.2, `set -e` gives a feeling of safety that it does not deliver, and its behaviour changes when someone later wraps a function call in an `if`. A practical position for this course:

- Use `set -euo pipefail` (plus `shopt -s inherit_errexit`) in scripts as a **net**.
- **Do not rely on it** for any failure you care about: check those explicitly with `|| die` and result checks.
- Turn it off locally where failure is expected and handled: `set +e; output=$(cmd); rc=$?; set -e`, or simply `if output=$(cmd); then ...`.
- In **libraries** and in very long-lived or complex scripts, some teams prefer no `set -e` at all and explicit checks everywhere; that is a legitimate choice if it is consistent.
- Always test failure paths deliberately (the lab's harness does that by injecting each failure). A failure path that was never executed is not known to work.

### Key terms

- **Strict mode**: `set -euo pipefail`, usually with `shopt -s inherit_errexit`.
- **errexit / nounset / pipefail**: exit on failure; error on unset variables; pipeline fails if any stage fails.
- **`PIPESTATUS`**: array of the exit statuses of the last pipeline's stages.
- **`inherit_errexit`**: command substitutions inherit `set -e`.
- **SC2155**: ShellCheck's warning that `local v=$(cmd)` masks the status.
- **`die`**: a helper that prints an error to stderr and exits with a given status.
- **Indirect expansion**: `${!name}`, the value of the variable named by `name`.
- **SIGPIPE (141)**: status of a producer killed because its reader exited.


## 5. Architecture and working principles

### 5.1 Where `set -e` does and does not stop a script

```mermaid
%% C06-D03 Where set -e does and does not stop a script
%% Used in: C06-L07. Alt text: A decision flowchart for a failing command under set -e. If the command is tested by if, while, until, a && or || list or !, or runs inside a function called from such a test, the script continues. If it is a non-last pipeline stage, it continues unless pipefail is set. If it is inside a command substitution, earlier commands are ignored unless inherit_errexit is set; a substitution used inside an argument or with local, export or declare is masked. Otherwise the script exits with the command's status.
flowchart TD
    A["A command returns non-zero<br/>while set -e is on"] --> B{"Is its status being tested?<br/>if / elif / while / until condition,<br/>not-last part of && or ||, or after !"}
    B -->|"yes"| K["Script CONTINUES<br/>(you must handle the result)"]
    B -->|"no"| C{"Inside a function that was<br/>called from such a test?"}
    C -->|"yes"| K2["Script CONTINUES<br/>set -e is off for the whole call"]
    C -->|"no"| D{"A pipeline stage<br/>other than the last?"}
    D -->|"yes"| E{"set -o pipefail?"}
    E -->|"no"| K3["Script CONTINUES<br/>only the last status counts"]
    E -->|"yes"| X
    D -->|"no"| F{"Inside $( )?"}
    F -->|"yes, not the last command<br/>in the substitution"| G{"shopt -s inherit_errexit?"}
    G -->|"no"| K4["Substitution CONTINUES"]
    G -->|"yes"| H
    F -->|"yes, the substitution's status"| H{"How is $( ) used?"}
    H -->|"plain assignment v=$(cmd)"| X
    H -->|"local / export / declare v=$(cmd)"| K5["MASKED: status of local (SC2155)"]
    H -->|"inside an argument: echo $(cmd)"| K6["MASKED: status of echo"]
    F -->|"no"| X["Script EXITS<br/>with the command's status"]
```

*Figure C06-D03: Where set -e does and does not stop a script.*

How to read it:

1. Start with a command that failed while `set -e` is on.
2. If its status is being tested (condition, `&&`/`||` list, `!`), or it runs anywhere inside a function called from such a test, the script continues: Bash assumes you are handling it.
3. A failing pipeline stage other than the last only counts with `pipefail`.
4. Inside a command substitution, earlier commands are ignored unless `inherit_errexit` is set; the substitution's own status reaches `set -e` only through a plain assignment, never through `local`/`export`/`declare` or an argument.
5. Everything else exits the script with the failing command's status.

*Alt text: A decision flowchart for a failing command under set -e. If the command is tested by if, while, until, a && or || list or !, or runs inside a function called from such a test, the script continues. If it is a non-last pipeline stage, it continues unless pipefail is set. If it is inside a command substitution, earlier commands are ignored unless inherit_errexit is set; a substitution used inside an argument or with local, export or declare is masked. Otherwise the script exits with the command's status.*

### 5.2 Working principles

- **Strict mode as a net, explicit checks for what matters.**
- **Every pipeline that produces data is checked:** `pipefail` plus `PIPESTATUS` when you need to know which stage failed.
- **Declare, then assign:** `local v; v=$(cmd) || die ...`.
- **Validate configuration before acting;** destructive paths use `${var:?}` and `--`.
- **Check results, not only statuses** (sizes, counts, contents).
- **Inject failures on purpose** to prove the failure paths work.

## 6. Real-world engineering examples

**The empty archives.** The scenario of this lesson's introduction is common enough to have a name among operators: "the backup that always succeeded". A `tar | gzip` pipeline without `pipefail`, a status masked by `local`, and a notification that only reports the script's last line. The lasting fix is not only `pipefail`: it is a verification step that restores a file from the archive and compares it, run every night, plus a monitor on the archive's age and size (C06-L03's assignment) that does not trust the script at all.

**The clean-up that emptied a disk.** A widely reported class of incident: an installer or clean-up script runs `rm -rf "$PREFIX/"*` or `rm -rf "$STEAMROOT/"*` with a variable that is empty in some unexpected situation (a failed `cd`, a renamed directory, a missing config line), and deletes far more than intended. `${VAR:?}` in the path, a check that the directory is the expected one, and refusing `/` would each have prevented it.

**The `set -e` that stopped working after a refactor.** A deploy script relied on `set -e`: a failing `migrate` step inside `deploy()` stopped everything. A later refactor changed the call to `if deploy; then notify_success; fi`. From then on a failing migration was ignored inside `deploy`, the rest of the function ran, and the success notification went out. Explicit `|| return 1` after each step inside `deploy` made the function correct regardless of how it is called.

## 7. Technical demonstration

Commands for **ubu1** (Bash 5.2).

> **About the outputs:** produced with GNU Bash 5.3, GNU tar and gzip in Git Bash on the author's workstation, not yet on ubu1. Bash 5.2 behaves the same for all cases shown. The exit status after `unbound variable` and `parameter null or not set` is non-zero but differs between Bash versions (5.3 printed 127 here), so it is not shown.

### 7.1 Eight cases in which `set -e` keeps going

Each line runs in its own `bash -e -c '...'`:

```bash
for t in \
  'if false; then :; fi; echo "1 condition: still running"' \
  'false && echo x; echo "2 && list: still running"' \
  '! true; echo "3 negated: still running"' \
  'f() { false; echo "4 inside f called from if: still running"; }; if f; then :; fi' \
  'false | true; echo "5 pipeline without pipefail: still running"' \
  'echo "6 subst inside an argument: [$(false)] still running"' \
  'f() { local v=$(false); echo "7 local masks: still running"; }; f' \
  'v=$(false; echo out); echo "8 v=$v (false inside the substitution ignored)"'
do bash -e -c "$t"; done
```

```text
1 condition: still running
2 && list: still running
3 negated: still running
4 inside f called from if: still running
5 pipeline without pipefail: still running
6 subst inside an argument: [] still running
7 local masks: still running
8 v=out (false inside the substitution ignored)
```

### 7.2 What it does catch, and the fixes

```bash
bash -e -c 'false; echo "never printed"'; echo "rc=$?"
bash -e -c 'v=$(false); echo "never printed"'; echo "rc=$?"
bash -e -c 'set -o pipefail; false | true; echo "never printed"'; echo "rc=$?"
bash -e -c 'shopt -s inherit_errexit; v=$(false; echo out); echo "never printed"'; echo "rc=$?"
```

```text
rc=1
rc=1
rc=1
rc=1
```

### 7.3 `PIPESTATUS`

```bash
bash -c 'set -o pipefail; false | true | (exit 3); echo "rc=$? PIPESTATUS=${PIPESTATUS[*]}"'
bash -c 'set -o pipefail; tar -cf - /nonexistent-dir 2>/dev/null | gzip >/dev/null; echo "rc=$? PIPESTATUS=${PIPESTATUS[*]}"'
```

```text
rc=3 PIPESTATUS=1 0 3
rc=2 PIPESTATUS=2 0
```

With `pipefail` the pipeline's status is the rightmost failure (3); `PIPESTATUS` shows every stage. In the second line tar failed (2) and gzip succeeded (0): exactly the empty-archive bug, now visible.

### 7.4 `set -u` and the `:?` guard

```bash
bash -u -c 'arr=(); echo "n=${#arr[@]}"; for x in "${arr[@]}"; do :; done; echo ok; echo "${maybe-}default-safe"; echo "$maybe"'
bash -c 'd=""; echo rm -rf "${d:?}/"'
```

```text
n=0
ok
default-safe
bash: line 1: maybe: unbound variable
bash: line 1: d: parameter null or not set
```

An empty array is fine under `set -u` in Bash 5; `${maybe-}` is the safe form for optional variables. The `echo rm` never ran: the guard stopped the command before it was built.

### 7.5 The lab's backup script, before and after

After `bash setup.sh` in the lab folder, the faulty script reports success, and the harness shows the hidden failures:

```text
archive holds 5 entries
backup OK: /home/learner/c06-lab07/backups/menu-20261112-202039.tar.gz
...
PASS normal run: exit 0 and a real archive
FAIL A missing source: exit 0; the failure was hidden (tar | gzip without pipefail?)
PASS B gzip fails: exit 1, no 'backup OK'
FAIL C verify fails: exit 0; the failing check was masked (local x=$(...)?)
FAIL D PRUNE_DIR unset: exit 0, older archives kept: no, stderr:
FAIL shellcheck: findings; run shellcheck /home/learner/c06-lab07/backup.sh
4 check(s) failed.
```

Case B passed even with the faulty script: `gzip` is the *last* stage, so plain `set -e` sees its failure. Case D is the worst: exit 0 *and* the older archives were deleted. ShellCheck flags two of the three bugs before anything runs: SC2155 (`local files=$(...)`) and SC2115 (`rm -rf "$DEST_DIR/$PRUNE_DIR"`). Your fixed script must make all five cases pass.

## 8. Hands-on lab

The full lab is in [`../labs/LAB07_The_Backup_That_Always_Succeeded/README.md`](../labs/LAB07_The_Backup_That_Always_Succeeded/README.md). Summary:

- **Objective:** a nightly backup script has reported success for weeks while writing empty archives, and once deleted the whole backups folder. Find why each failure was hidden, fix the script, and make every failure surface with a non-zero exit and a clear message.
- **Environment and cost:** ubu1 (tier `local-vm`); free; about 60 minutes; no `sudo`.
- **You will:** run `setup.sh` (installs the script "as found" in `~/c06-lab07`), run `check.sh` to see the injected failures pass silently, diagnose each with the tools of this lesson, fix the script, and optionally write your own failure tests.
- **Validation:** broken start. The harness runs the script normally and with four injected failures (missing source, failing gzip, unreadable archive, `PRUNE_DIR` missing from the config) in separate sandboxes; every failure must give a non-zero exit, no "backup OK", a message, and no deleted archives. ShellCheck must be clean.

**Browser practice:** the lab also runs in this lesson's in-browser Linux terminal.

## 9. Common mistakes and troubleshooting

| Symptom | Cause | Fix |
|---|---|---|
| Script reports success, output is empty | Failure in a non-last pipeline stage | `set -o pipefail`; check `PIPESTATUS` |
| A check inside a function never stops the script | Function called from `if`, `&&` or `\|\|` | Explicit `\|\| return 1` / `\|\| die` inside the function |
| `local v=$(cmd)` never fails | Status of `local` (SC2155) | `local v; v=$(cmd) \|\| die ...` |
| `x: unbound variable` for an optional setting | `set -u` and no default | `${x-}` or `${x:-default}` |
| `rm -rf "$a/$b"` deleted too much | Empty or unset variable | `"${a:?}/${b:?}"`, validate config first |
| Script stops at `(( count++ ))` | Arithmetic command returned 1 because the value was 0 | `count=$((count + 1))` |
| `grep ... \| wc -l` makes the script exit when there are no matches | `grep` exits 1 with `pipefail` | `grep -c`, or `{ grep ... \|\| true; }` |
| Exit status 141 from a pipeline with `head` | SIGPIPE in an earlier stage | Expected; avoid `pipefail` there or handle 141 |
| `set -e` in a sourced library changed the caller | Options are shell-wide | Libraries should not set options |

**Diagnosing "success while doing the wrong thing":** do not trust the exit status; inspect the result (archive size, `tar -tzf`, row counts). Then trace with `bash -x` and look for the step whose output is empty. Inject the suspected failure deliberately (rename a directory, put a failing command first in `PATH`) and see whether the script notices.

## 10. Best practices

- `set -euo pipefail` and `shopt -s inherit_errexit` at the top of every Bash script, as a net.
- A `die` function; `|| die "what failed"` after every command whose failure matters.
- Declare and assign separately for command substitutions.
- Copy `PIPESTATUS` immediately when you need per-stage statuses.
- Validate all required configuration before doing anything; use `${VAR:?}` in destructive paths and `--` before path arguments.
- Verify results (sizes, counts, a test restore), not only exit statuses.
- Test failure paths on purpose and keep those tests.

## 11. Knowledge check

1. **(Multiple choice)** With `set -e` but without `pipefail`, what does `tar -cf - /missing | gzip > a.tgz; echo done` do? a) exits at tar b) exits at gzip c) prints `done` and leaves a small, empty archive d) refuses to start
2. **(Practical)** Name four situations in which `set -e` does not stop a script, with a one-line example of each.
3. **(Scenario)** `deploy() { build; migrate; restart; }` relies on `set -e`. A colleague changes the call to `deploy || rollback`. What changes, and how do you make `deploy` correct however it is called?
4. **(Practical)** Rewrite `local count=$(grep -c ERROR "$log")` so that a missing log file stops the function with a clear message. (Careful: `grep -c` also exits 1 when the count is 0.)
5. **(Conceptual)** What does `set -u` protect against, and what does it not protect against? Give an example of each.
6. **(Practical)** After `curl -fsS "$url" | tar -xzf - -C "$dir"`, print which stage failed, if any.
7. **(Scenario)** A script's clean-up line is `rm -rf "$WORK_DIR/"*`. List three guards you would add.
8. **(Conceptual)** Some engineers say "never use `set -e`". Give one argument for and one against strict mode, and the position you would take.

Answers with explanations: [`../exercises/L07_answers.md`](../exercises/L07_answers.md)

## 12. Practical assignment

**Write `prune-archives.sh`, a safe retention script for the backup folder.**

**Requirements.**

1. Usage `prune-archives.sh [--dry-run] DIR KEEP`: delete `DIR/menu-*.tar.gz` except the `KEEP` newest. The archive names contain a timestamp (`menu-YYYYMMDD-HHMMSS.tar.gz`), so name order is date order.
2. Strict mode plus explicit checks: wrong argument count, `DIR` not a directory, `DIR` resolving to `/` or your home directory, or `KEEP` not a whole number of at least 1 must each exit 2 with a message on stderr, before anything is deleted.
3. `--dry-run` prints `would delete NAME` lines and deletes nothing; otherwise print `deleted NAME` for each file. Only `menu-*.tar.gz` files are touched.
4. If a deletion fails, report it, continue, and exit 1 at the end. With nothing to delete, say so and exit 0.
5. The `rm` uses `--` and a `:?` guard. ShellCheck clean.

**Acceptance criteria** (test with five empty files `menu-20261101-020000.tar.gz` ... `menu-20261105-020000.tar.gz` in `bk/`):

- `--dry-run bk 3` lists the 1st and 2nd archives and deletes nothing.
- `bk 3` deletes them; a second run says there is nothing to prune; both exit 0.
- `/ 3`, `bk 0` and `bk x` exit 2 with messages.

Hints (open only after a real attempt): [`../exercises/L07_hints.md`](../exercises/L07_hints.md) · Reference solution (open last): [`../exercises/L07_solution.md`](../exercises/L07_solution.md)

## 13. Lesson summary

- `set -e` exits on failure **except** in conditions, `&&`/`||` lists, after `!`, inside functions called from those, in non-last pipeline stages, in substitutions used as arguments or with `local`, and before the last command of a substitution.
- `set -u` catches unset variables (not empty ones); `${var-}` for optional values.
- `pipefail` makes pipelines fail when any stage fails; `PIPESTATUS` says which.
- `inherit_errexit` makes substitutions inherit `set -e`.
- Strict mode is a net; check what matters explicitly with `|| die`, declare-then-assign, and result checks.
- Destructive commands get `${var:?}`, `--` and validated configuration.
- A script that reports success must be proved by checking its result and by injecting failures.

## 14. Further learning

Optional. Our lesson is complete without these.

- [Greg's Wiki BashGuide (with Bash FAQ & Pitfalls)](https://mywiki.wooledge.org/BashGuide) (Greg Wooledge and the #bash community): the FAQ entry on why `set -e` does not do what you expect lists further surprising cases.
- [GNU Bash Reference Manual](https://www.gnu.org/software/bash/manual/) (GNU Project): "The Set Builtin" (`-e` and its exceptions, `pipefail`) and "The Shopt Builtin" (`inherit_errexit`).
- [ShellCheck (shell script linter)](https://www.shellcheck.net/) (Vidar Holen): wiki pages SC2155 and SC2115 explain the two bugs ShellCheck finds in the lab script.
