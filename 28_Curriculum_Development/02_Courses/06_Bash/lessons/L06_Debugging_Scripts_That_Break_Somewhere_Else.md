---
id: C06-L06
course: C06
module: C06-M2
title: Debugging scripts that break somewhere else
level: intermediate
type: hands-on
estimated_minutes: 120
prerequisites: [C06-L05]
environment: local-vm
cost: "Free"
tools: ["ubu1: Ubuntu Server 24.04 LTS (C02-L02); rocky1 for comparison", "GNU Bash 5.2 and dash 0.5.12", "ShellCheck (0.9.0 in the Ubuntu 24.04 archive)", "file, cat -A, dos2unix (optional), env, sudo"]
diagrams: [C06-D02]
labs: [C06-LAB06]
browser: {runtime: linux, mode: full}
deprecations: []
status: draft
last_reviewed: 2026-11-12
validated_on: null
---

# Debugging scripts that break somewhere else

## 1. Lesson introduction

"It works on my laptop." Every operations team hears it weekly. A script runs perfectly when its author types `./report.sh` in their own terminal, and fails when cron runs it at 02:00, when a colleague runs it with `sudo`, when the CI pipeline runs it, or when it is copied into a container. The error messages are cryptic (`$'\r': command not found`, `Syntax error: "(" unexpected`, `bbstat: command not found`) or there is no error at all, just wrong output.

The script did not change; its **context** did: the interpreter, the line endings, the permissions, `PATH`, aliases, the locale, the home directory, the current directory, the input data. Debugging such failures by staring at the code rarely works, because the code is fine in the author's context. What works is a routine: reproduce the failure *in the failing context*, read the first error message, trace, lint, compare environments, and narrow down, then fix the cause and add a guard so it cannot come back.

**The problem this lesson solves:** you will learn that routine, the tracing tools behind it (`bash -x`, `set -x` around a section, `PS4` with line numbers and function names, `bash -n`), the classic context failures (CRLF endings, `sh` instead of Bash, a missing execute bit or `noexec` mount, `PATH`, locale and `HOME` under `sudo`, cron and CI, unquoted variables meeting real data), and how to reproduce a minimal environment with `env -i`. In the lab you debug four "works on my laptop" scripts starting from their failure messages only.

## 2. Prerequisites

- C06-L01 (expansion, lookup order, shells compared), C06-L03 (exit statuses), C06-L05 (functions, `BASH_SOURCE`).
- C02-L06 (sudo) and C02-L07 (permissions, execute bit).
- Git line-ending settings are covered in C09-L01; this lesson only needs the idea that Windows text files end lines with CR LF.

**Self-check:**
1. What exit status does Bash give for "command not found", and for "permission denied"?
2. Where do aliases come from, and why do scripts not see them?
3. What does `/bin/sh` point to on Ubuntu?

## 3. Learning objectives

After this lesson you will be able to:

1. **Apply** a debugging routine: reproduce, trace with `bash -x` and `PS4`, lint, compare environments, bisect the script.
2. **Diagnose** failures caused by CRLF line endings, the wrong interpreter, a missing execute bit and `PATH` differences.
3. **Explain** why scripts behave differently under `sudo`, cron, CI and containers.
4. **Fix** each fault at its cause and **add** a guard that prevents it returning.

## 4. Conceptual explanation

### 4.1 The routine

1. **Reproduce exactly.** Run the script the way the failing context runs it: as the same user, with the same command line, from the same directory, with the same environment (`sudo`, `env -i`, the cron line, the CI step). Copy the *full* error text. A failure you cannot reproduce cannot be fixed with confidence.
2. **Read the first error.** Later errors are usually consequences. The message, the line number and the exit status (126, 127, 2) usually narrow it to one category (section 4.3 onwards).
3. **Trace.** `bash -x script args` shows every command after expansion. A good `PS4` adds file, line and function.
4. **Lint.** `bash -n script` checks syntax without running; `shellcheck script` finds quoting, portability and logic bugs.
5. **Compare environments.** Print `env`, `id`, `pwd`, `locale`, `type -a` of the commands involved in both contexts and diff them.
6. **Bisect.** When the failing line is still unclear, cut the script in half: put `exit` (or `set -x`/`set +x`) in the middle; whichever half still fails contains the bug; repeat.
7. **Fix the cause, add a guard, re-run in the failing context.** "Run it with `bash` instead" is a workaround; "the file had CRLF endings, it now has LF, and `.gitattributes` keeps it that way" is a fix.

### 4.2 Tracing: `bash -x`, `set -x`, PS4 and `bash -n`

- `bash -x script.sh args` traces the whole script. `bash -x` overrides the shebang's interpreter choice, so use it only for Bash scripts.
- `set -x` ... `set +x` traces one section, which keeps output readable in long scripts. Inside `$( )`, traced lines show one extra `+` per level of nesting.
- `PS4='+ ${BASH_SOURCE##*/}:${LINENO}:${FUNCNAME[0]:-main}: '` turns every trace line into a location. Set it at the top of the script or export it before `bash -x` (`PS4=... bash -x script.sh` works because Bash reads PS4 from the environment).
- `BASH_XTRACEFD=3` with `exec 3>>trace.log` sends the trace to a file instead of stderr, useful under cron.
- `bash -n script.sh` parses without executing: it finds unclosed quotes, missing `fi`/`done` and similar errors, reporting where the parser gave up (often the end of the file).

The trace shows values **after** expansion. If a variable is empty, you see an empty or missing word; if it contains a carriage return, Bash shows it as `$'value\r'`, which is one of the fastest ways to spot CRLF data.

### 4.3 CRLF line endings

Windows editors and some tools end lines with **CR LF** (`\r\n`); Linux uses LF only. To Bash, the CR is an ordinary character that becomes part of the last word on each line. Typical symptoms:

| Symptom | What happened |
|---|---|
| `/usr/bin/env: 'bash\r': No such file or directory` when run as `./script.sh` | The shebang line ends in CR, so the kernel looks for an interpreter called `bash\r` |
| `bash: ./script.sh: /bin/bash^M: bad interpreter: No such file or directory` | Same, with `#!/bin/bash` |
| `$'\r': command not found` | A line containing only a CR (an empty line in the editor) |
| `syntax error near unexpected token $'do\r'` or `then\r` | A keyword with CR attached is no longer a keyword |
| Output or file names with an invisible `^M` at the end | `value\r` was assigned and printed |

Diagnose with `cat -A file` (shows `^M$` at line ends), `file script.sh` ("with CRLF line terminators"), or `od -c`. Fix with `dos2unix script.sh` or `sed -i 's/\r$//' script.sh`, and configure the editor to save LF. **Guard:** a `.gitattributes` entry `*.sh text eol=lf` makes Git store and check out shell scripts with LF regardless of each developer's settings (C09-L01 explains it), and a pre-commit hook or CI step can reject CR in `*.sh` files.

### 4.4 The wrong interpreter: `sh script.sh`

`sh script.sh` and `bash script.sh` **ignore the shebang**: the named program interprets the file. On Ubuntu `sh` is dash (C06-L01), which stops at the first Bash feature with errors such as `Syntax error: "(" unexpected` (an array), `[[: not found`, `Bad substitution` (`${var,,}`, `${var//a/b}`) or `source: not found`. The same happens when the file itself starts with `#!/bin/sh` but uses Bash features. On Rocky Linux, `sh` is Bash in POSIX mode and the same script "works", which is why the fault often appears only when a script moves to Debian/Ubuntu or an Alpine container.

**Fix:** a Bash shebang and run the file as `./script.sh` or `bash script.sh`. **Guard:** the first lines of a Bash script can refuse other shells with a message, using only POSIX syntax so that every shell can read it:

```bash
if [ -z "${BASH_VERSION:-}" ]; then
  echo "${0##*/} needs bash; run it as ./${0##*/} or bash ${0##*/}" >&2
  exit 2
fi
```

A version check works the same way: `(( BASH_VERSINFO[0] >= 4 )) || { echo "needs bash 4+" >&2; exit 2; }` (useful on macOS with Bash 3.2).

### 4.5 Permission denied: the execute bit and `noexec`

Running `./script.sh` asks the kernel to execute the file, which needs the **execute permission** for the user (C02-L07). Without it Bash prints `bash: ./script.sh: Permission denied` and the status is **126**. Files lose the bit when they are copied by tools that do not preserve modes, downloaded, extracted from some archives, created on Windows, or deployed by a step that sets `0644` on everything (as in the lab).

The same message appears when the file *does* have the bit but lives on a filesystem mounted **`noexec`**, a common hardening setting for `/tmp`, `/var/tmp`, `/dev/shm` and removable media. Check with `findmnt -no OPTIONS --target /tmp`. `bash script.sh` still works there (Bash only *reads* the file), which is why "it works with bash" is not a diagnosis.

**Fixes:** `chmod +x script.sh` (and make the deploy preserve or set modes: `install -m 0755`, `git update-index --chmod=+x`); do not run scripts from `noexec` mounts, put them in `/usr/local/bin`, `/opt/...` or the home directory instead.

### 4.6 Different contexts, different environments

A script inherits everything from whoever starts it. The usual differences:

| Context | What changes |
|---|---|
| **Your terminal** | Interactive Bash: `.bashrc` was read, so your aliases, functions, extra `PATH` entries (`~/.local/bin`, tool installers' additions) and `LANG` are present; current directory is wherever you are |
| **`sudo cmd`** | Runs as root with a **reset environment** (`env_reset`): `PATH` becomes `secure_path` from `/etc/sudoers` (on Ubuntu `/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin:/snap/bin`), so `~/.local/bin` disappears; `HOME` is `/root` (Ubuntu has reset `HOME` under sudo by default since 19.10); your variables are gone unless listed in `env_keep` or passed with `sudo VAR=value cmd`; files the script creates are owned by root |
| **cron** | A minimal environment: `PATH=/usr/bin:/bin`, `SHELL=/bin/sh`, `HOME` from `/etc/passwd`, usually no `LANG`; current directory is `HOME`; no terminal; output goes to mail or nowhere (C06-L18 covers it fully) |
| **systemd service or timer** | Environment only from the unit (`Environment=`, `EnvironmentFile=`); `PATH` is systemd's default; working directory `/` unless `WorkingDirectory=`; may run as a different user with a read-only filesystem view |
| **CI runner** | A fresh machine or container: different user (often `runner` or root), different tool versions or tools missing, `HOME` elsewhere, no interactive files, `CI=true`; the working directory is the checkout |
| **Container** | Whatever the image provides: often no Bash (`/bin/sh` is BusyBox), no `sudo`, root by default, minimal `PATH` and no locale |

Consequences for scripts:

- **Never rely on aliases or functions from `.bashrc`**; scripts do not read it. Write the full command, or define the function in the script or a sourced library.
- **Never rely on your `PATH`.** Either set `PATH` at the top of the script to what it needs (`PATH=/usr/local/bin:/usr/bin:/bin`), call tools by absolute path, or locate the script's own helpers relative to `BASH_SOURCE` (C06-L05). Check for each external tool with `command -v tool >/dev/null || die 3 "tool not found"`, so the failure message names the problem instead of appearing as exit 127 deep in the script.
- **Never rely on `HOME`, the current directory or the user.** Use paths derived from the script's location or from configuration; `cd` to a known directory explicitly (with `|| exit`).
- **Locale changes behaviour:** sort order, the decimal separator, character classes such as `[a-z]`, and the language of tool messages that a script might `grep` for. Set `LC_ALL=C` (or `C.UTF-8`) when a script parses output or depends on ordering.

### 4.7 Reproducing a minimal environment with `env -i`

`env -i` starts a command with an **empty** environment; you add back only what you choose. It is the quickest way to simulate cron, systemd or CI on your own machine:

```bash
env -i PATH=/usr/bin:/bin HOME="$HOME" ./script.sh       # roughly cron
env -i PATH=/usr/bin:/bin bash -c 'env'                   # what is left
sudo env -i PATH=/usr/bin:/bin ./script.sh                # as root, minimal
```

If a script works in your terminal and fails under `env -i`, the cause is something in your environment; add variables back one at a time until it works, and you have found the dependency. Make that dependency explicit in the script, or document it as required configuration and check it with `${VAR:?}`.

### 4.8 Unquoted variables meeting real data

The last classic "works on my machine" bug is not about the machine at all but the **data**. The author tested with `Dee` and `Bob`; production has `Ana Ruiz`, `O'Neil`, `-x`, an empty line and a name with a trailing space. An unquoted `$name` or a `for name in $(cat file)` loop splits and globs those values (C06-L01, C06-L04). Symptoms are wrong counts, files named after half a customer name, or `rm` deleting something unexpected. The debugging routine finds it quickly: `set -x` shows the split words. The fix is the habits of the previous lessons: quote, read lines with `while IFS= read -r`, use arrays and `--`. The guard is a test fixture with nasty data, kept next to the script and run in CI.

### Key terms

- **Context**: everything a script inherits: interpreter, environment, user, directory, permissions, data.
- **xtrace / PS4**: `set -x` tracing and its prefix; `bash -n`: syntax check only.
- **CRLF**: Windows line endings, `\r\n`; the `\r` breaks shebangs, keywords and values.
- **`env_reset` / `secure_path`**: sudo's environment cleaning and its fixed PATH.
- **`noexec`**: mount option that forbids executing files from a filesystem.
- **`env -i`**: run a command with an empty environment.
- **Bisecting**: halving the suspect region repeatedly until the failing line is isolated.
- **Guard**: a check or configuration that turns a silent fault into an immediate, clear failure.

## 5. Architecture and working principles

### 5.1 The debugging routine

```mermaid
%% C06-D02 Script debugging routine
%% Used in: C06-L06. Alt text: A flowchart of the debugging routine. Reproduce the failure exactly as the failing context runs it, then read the first error message. Quick checks for interpreter, line endings, execute bit and syntax lead to their fixes. Otherwise trace with bash -x and a PS4 with line numbers, lint with ShellCheck, compare the environment with env -i, and bisect the script until the failing line is found. Fix the cause, add a guard so it cannot return, and re-run in the failing context.
flowchart TD
    A["Report: script fails there<br/>(cron, sudo, CI, container, another host)"] --> B["1 Reproduce exactly<br/>same user, same command, same directory,<br/>env -i or sudo; save the full error text"]
    B --> C{"First error message<br/>says what?"}
    C -->|"bad interpreter / bash\r /<br/>$'\r': command not found"| D["Line endings: cat -A, file<br/>fix: dos2unix or sed 's/\r$//'<br/>guard: .gitattributes eol=lf"]
    C -->|"Syntax error / [[: not found /<br/>Bad substitution"| E["Wrong shell: sh script.sh or #!/bin/sh<br/>fix: bash shebang, run ./script<br/>guard: BASH_VERSION check"]
    C -->|"Permission denied (126)"| F["Execute bit or noexec mount<br/>ls -l, findmnt -o OPTIONS<br/>fix: chmod +x or bash script"]
    C -->|"command not found (127)"| G["PATH, alias or function from .bashrc<br/>type -a, compare PATH<br/>fix: full path or set PATH in script<br/>guard: command -v check"]
    C -->|"no error, wrong result"| H["2 Trace: bash -x with<br/>PS4='+ ${LINENO}:${FUNCNAME[0]:-main}: '"]
    H --> I["3 Lint: bash -n, shellcheck"]
    I --> J["4 Compare environments:<br/>env, locale, HOME, PWD, user;<br/>env -i PATH=/usr/bin:/bin ./script"]
    J --> K["5 Bisect: exit or set -x around halves<br/>until one line is left"]
    D --> L["Fix the cause, not the symptom"]
    E --> L
    F --> L
    G --> L
    K --> L
    L --> M["Add a guard or test so it cannot return"]
    M --> N["Re-run in the failing context<br/>(sudo, env -i, cron, CI)"]
```

*Figure C06-D02: Script debugging routine.*

How to read it:

1. Start by reproducing the failure in the failing context, not in your own terminal.
2. The first error message usually sorts the problem into one of four quick categories: line endings, wrong shell, permissions, or command lookup. Each has a direct diagnostic command, fix and guard.
3. When there is no clear message (the script runs but does the wrong thing), trace with `bash -x` and a location-rich PS4.
4. Then lint, compare environments with `env -i`, and bisect until one line is left.
5. Every path ends the same way: fix the cause, add a guard, and prove it in the failing context.

*Alt text: A flowchart of the debugging routine. Reproduce the failure exactly as the failing context runs it, then read the first error message. Quick checks for interpreter, line endings, execute bit and syntax lead to their fixes. Otherwise trace with bash -x and a PS4 with line numbers, lint with ShellCheck, compare the environment with env -i, and bisect the script until the failing line is found. Fix the cause, add a guard so it cannot return, and re-run in the failing context.*

### 5.2 Working principles

- **Reproduce before you reason.** Same user, command, directory and environment.
- **The first message is the most useful one;** read it completely, including the line number.
- **Make scripts self-sufficient:** explicit interpreter, explicit `PATH` or tool checks, paths from `BASH_SOURCE`, no aliases, `LC_ALL` when parsing.
- **Every fix gets a guard** (a check in the script, a repository setting, a CI test) so the same fault fails loudly next time.
- **Test with nasty data and minimal environments** before deploying: spaces, quotes, leading dashes, empty lines, `env -i`, `sudo`.

## 6. Real-world engineering examples

**The cron job that never ran a line.** A script edited on a Windows laptop and copied to a server with a file-sharing tool ran fine with `bash backup.sh` during testing (the engineer had typed `bash`, which ignored the broken shebang), but cron executed it directly and logged `/usr/bin/env: 'bash\r': No such file or directory` every night into a mailbox nobody read. `file backup.sh` showed "with CRLF line terminators". The fix was `dos2unix` plus `*.sh text eol=lf` in `.gitattributes`, and a monitoring check for the backup's age (like C06-L03's assignment) so a silent cron failure would be noticed.

**The deploy step that used `sh`.** A CI pipeline step ran `sh ./scripts/migrate.sh`. The script had a Bash shebang and arrays. On the old Rocky-based runner `sh` was Bash and everything worked; after a move to Ubuntu runners the step failed with `Syntax error: "(" unexpected`. The fix was to call `./scripts/migrate.sh` (execute bit committed with `git update-index --chmod=+x`) and add the `BASH_VERSION` guard so the next misuse would print a clear message.

**The tool that only existed in one user's PATH.** A maintenance script called `kubectl`, installed in the author's `~/.local/bin`. Under `sudo` the `secure_path` did not include it: `kubectl: command not found`, exit 127, halfway through a maintenance window. The script now starts with `command -v kubectl >/dev/null || die 3 "kubectl not found in PATH=$PATH"`, and the team installs shared tools in `/usr/local/bin`.

## 7. Technical demonstration

Commands for **ubu1** (Bash 5.2, dash). Work in the lab folder after `bash setup.sh`: `cd ~/c06-lab06/bin`.

> **About the outputs:** the `cat -A`, `file`, dash, `env -i`, PS4 and `bash -n` outputs below were produced in Git Bash (Bash 5.3, dash, file 5.x) on the author's workstation. The CRLF and permission *error messages* in 7.1 and 7.3 could **not** be reproduced there, because Git Bash's Bash ignores carriage returns and Windows does not enforce the execute bit; they are the messages Ubuntu 24.04 prints for these faults and are marked as such. Run them on ubu1 to see them yourself.

### 7.1 Line endings

```bash
cat -A disk-report.sh | head -2
file disk-report.sh menu-count.sh
./disk-report.sh            # on ubu1
```

```text
#!/usr/bin/env bash^M$
# disk-report.sh - one-line summary of local filesystems (author: works on my laptop)^M$
disk-report.sh: Bourne-Again shell script, ASCII text executable, with CRLF line terminators
menu-count.sh:  POSIX shell script, ASCII text executable
```

On ubu1 the last command prints `/usr/bin/env: 'bash\r': No such file or directory` (expected message, not captured here; coreutils may add a second line suggesting `-S`). Fix and verify:

```bash
sed -i 's/\r$//' disk-report.sh && file disk-report.sh
```

### 7.2 The wrong shell

```bash
dash menu-count.sh; echo "rc=$?"
```

```text
menu-count.sh: 3: Syntax error: "(" unexpected
rc=2
```

Line 3 is the array assignment. `sh menu-count.sh` on ubu1 gives the same message, because `sh` is dash.

### 7.3 Permission denied and command not found

```bash
ls -l welcome-letters.sh
./welcome-letters.sh x y; echo "rc=$?"          # on ubu1: Permission denied, rc=126
env -i PATH=/usr/bin:/bin ./sync-status.sh; echo "rc=$?"
```

On ubu1 the second command prints `bash: ./welcome-letters.sh: Permission denied` and `rc=126` (expected, not captured here), and the last prints a line ending in `bbstat: command not found` followed by `sync-status: bbctl says ` with an empty status and `rc=0`: the script failed *and* reported success. That combination is what C06-L07 is about.

### 7.4 What `env -i` leaves

```bash
env -i PATH=/usr/bin:/bin bash -c 'echo "HOME=${HOME-unset} USER=${USER-unset} LANG=${LANG-unset} PATH=$PATH"'
```

```text
HOME=unset USER=unset LANG=unset PATH=/usr/bin:/bin
```

### 7.5 PS4 and a section trace

```bash
cat > ps4.sh <<'EOF'
#!/usr/bin/env bash
PS4='+ ${BASH_SOURCE##*/}:${LINENO}:${FUNCNAME[0]:-main}: '
total() { local sum=0 n; for n in "$@"; do sum=$((sum + n)); done; echo "$sum"; }
set -x
t=$(total 3 4)
set +x
echo "t=$t"
EOF
bash ps4.sh
```

```text
++ ps4.sh:5:main: total 3 4
++ ps4.sh:3:total: local sum=0 n
++ ps4.sh:3:total: for n in "$@"
++ ps4.sh:3:total: sum=3
++ ps4.sh:3:total: for n in "$@"
++ ps4.sh:3:total: sum=7
++ ps4.sh:3:total: echo 7
+ ps4.sh:5:main: t=7
+ ps4.sh:6:main: set +x
t=7
```

The doubled `++` marks commands inside the command substitution.

### 7.6 Syntax check without running

```bash
printf 'echo "unterminated\n' > bad.sh
bash -n bad.sh; echo "rc=$?"
```

```text
bad.sh: line 1: unexpected EOF while looking for matching `"'
rc=2
```

### 7.7 Unquoted data, seen in a trace

```bash
bash -x ./welcome-letters.sh ../data/customers.txt /tmp/letters 2>&1 | grep 'Dear' | head -3
```

The trace shows `echo 'Dear Ana, welcome to Brewbase.'` and `echo 'Dear Ruiz, ...'`: the loop split the name. (On ubu1 run `chmod +x` first or prefix with `bash`.)

## 8. Hands-on lab

The full lab is in [`../labs/LAB06_It_Works_On_My_Laptop/README.md`](../labs/LAB06_It_Works_On_My_Laptop/README.md). Summary:

- **Objective:** four scripts work in their author's shell but fail when deployed: one saved with CRLF endings, one run with `sh`, one relying on an alias and a `PATH` entry from `.bashrc`, one breaking on customer names with spaces (and deployed without its execute bit). Starting from the failure messages only, find each cause, fix it and add a guard.
- **Environment and cost:** ubu1 (tier `local-vm`); free; about 60 minutes; `sudo` for the root runs.
- **You will:** run `setup.sh` (deploys the scripts to `~/c06-lab06/bin`), run `check.sh` and read its failures, apply the routine from section 5.1 to each script, fix and guard it.
- **Validation:** this is a broken-start lab: `check.sh` fails after setup. After your fixes it runs every script under `env -i` and under `sudo env -i`, checks the output, and checks the guards (no CR, `.gitattributes`, the `BASH_VERSION` refusal under dash, a `command -v` check) and ShellCheck.

**Browser practice:** the in-browser terminal has no `sudo`; there you can do everything except the root runs.

## 9. Common mistakes and troubleshooting

| Symptom | Cause | Fix |
|---|---|---|
| `/usr/bin/env: 'bash\r': No such file or directory`, `bad interpreter: ^M` | CRLF endings | `dos2unix` or `sed -i 's/\r$//'`; `.gitattributes` `*.sh text eol=lf` |
| `$'\r': command not found`, `syntax error near unexpected token $'do\r'` | CRLF endings | Same |
| `Syntax error: "(" unexpected`, `[[: not found`, `Bad substitution` | dash ran a Bash script (`sh script`, `#!/bin/sh`) | Bash shebang, run `./script`; `BASH_VERSION` guard |
| `Permission denied`, exit 126 | No execute bit, or `noexec` mount | `chmod +x`; move off `/tmp`; `findmnt` to check |
| `command not found`, exit 127, only under sudo/cron/CI | PATH differs; tool in `~/.local/bin` | Absolute path, set PATH in script, `command -v` check |
| `alias: command not found` behaviour in scripts | Aliases are interactive only | Full command or a function in the script |
| Works as you, fails as root: files not found | `HOME` is `/root`, relative paths start elsewhere | Paths from `BASH_SOURCE` or configuration |
| Sorting or `[a-z]` differs between hosts | Locale | `LC_ALL=C` |
| Wrong counts, half names in output | Unquoted variables or `$(cat file)` loops | Quote, `while IFS= read -r` |
| Trace is unreadable | Tracing the whole script | `set -x`/`set +x` around the section; `PS4` with line numbers |

**Debugging summary:** reproduce in the failing context; read the first error; `bash -x` with PS4; `bash -n` and ShellCheck; `env -i` comparison; bisect.

## 10. Best practices

- Shebang `#!/usr/bin/env bash`, executable bit committed, run as `./script`.
- `.gitattributes` with `*.sh text eol=lf` in every repository that holds scripts.
- No aliases, no reliance on interactive `PATH`, `HOME` or current directory; locate helpers via `BASH_SOURCE`.
- Check tools and required settings at the start (`command -v`, `${VAR:?}`) and fail with a clear message.
- Set `LC_ALL=C` when parsing or sorting.
- Test under `env -i`, `sudo` and with hostile sample data before deploying; keep those tests in CI.
- Keep a PS4 line ready to paste: `PS4='+ ${BASH_SOURCE##*/}:${LINENO}:${FUNCNAME[0]:-main}: '`.

## 11. Knowledge check

1. **(Multiple choice)** `./backup.sh` fails with `/usr/bin/env: 'bash\r': No such file or directory`, but `bash backup.sh` "works". The cause is: a) Bash is not installed b) the file has CRLF line endings c) the execute bit is missing d) `env` is broken
2. **(Practical)** Give two commands that show whether a file has Windows line endings, and one that fixes it.
3. **(Scenario)** A script works when you run it and fails under `sudo` with `aws: command not found`. Explain the most likely cause and two fixes.
4. **(Conceptual)** Why does "it works with `bash script.sh`" not prove that a script is fine? Give two faults that `bash script.sh` hides.
5. **(Practical)** Write the PS4 assignment that prints file name, line number and function in front of each traced command, and the command that traces only lines 40-60 of a script.
6. **(Scenario)** A cron job's script works with `env -i PATH=/usr/bin:/bin HOME=$HOME ./job.sh` but not under cron. Which differences between that command and cron remain? Name two.
7. **(Multiple choice)** Which guard stops a Bash script with a clear message when someone runs it with `sh`? a) `set -euo pipefail` b) `[[ -n $BASH_VERSION ]] || exit 2` c) `if [ -z "${BASH_VERSION:-}" ]; then echo "needs bash" >&2; exit 2; fi` d) `#!/bin/bash`
8. **(Conceptual)** Describe how you would bisect a 300-line script that produces a wrong total but no error.

Answers with explanations: [`../exercises/L06_answers.md`](../exercises/L06_answers.md)

## 12. Practical assignment

**Write `script-doctor.sh`, a pre-deploy check for the classic context faults.**

**Context.** After the lab, the team wants a quick check they can run (and later put in CI) on every script before it is deployed.

**Requirements.**

1. Usage `script-doctor.sh FILE...`; no arguments: usage on stderr, exit 2.
2. For each file report, one line per problem, as `FILE: problem`: not a readable file; CRLF line endings; no shebang on line 1 or an unusual interpreter; Bash features in a `#!/bin/sh` script (at least `[[`, array assignments `name=(`, `${var,,}`/`${var^^}`/`${var//`, `source`, `mapfile`, `declare`); not executable; syntax error (`bash -n`, or `sh -n` for `#!/bin/sh` scripts); ShellCheck findings if `shellcheck` is installed.
3. A file with no problems prints `FILE: OK`.
4. Exit 0 if no file had problems, 1 otherwise. Functions, `local`, header with exit codes, ShellCheck clean (the doctor must pass its own check).

**Acceptance criteria.**

- Run on a copy of the lab's four broken scripts it reports at least: CRLF for `disk-report.sh`, Bash features in `menu-count.sh`, the missing execute bit of `welcome-letters.sh`, and exit status 1.
- Run on itself it prints `script-doctor.sh: OK` and exits 0.

Hints (open only after a real attempt): [`../exercises/L06_hints.md`](../exercises/L06_hints.md) · Reference solution (open last): [`../exercises/L06_solution.md`](../exercises/L06_solution.md)

## 13. Lesson summary

- Debug context failures with a routine: reproduce in context, read the first error, trace, lint, compare environments, bisect, then fix the cause and add a guard.
- `bash -x`, `set -x`/`set +x` and a PS4 with `${LINENO}` and `${FUNCNAME[0]}` show what really ran; `bash -n` checks syntax.
- CRLF breaks shebangs and keywords: `cat -A`, `file`, `dos2unix`, `.gitattributes eol=lf`.
- `sh script` runs dash on Ubuntu: Bash shebang, `./script`, `BASH_VERSION` guard.
- Exit 126 means not executable (mode or `noexec`); 127 means not found (PATH, alias).
- sudo, cron, systemd, CI and containers each change PATH, HOME, user, directory and locale; `env -i` reproduces a minimal environment.
- Real data has spaces and quotes: quote, read lines properly, test with hostile fixtures.

## 14. Further learning

Optional. Our lesson is complete without these.

- [ShellCheck (shell script linter)](https://www.shellcheck.net/) (Vidar Holen): its wiki pages for SC1017 (CR characters) and SC2039/SC3xxx (non-POSIX features in sh) map directly to this lesson.
- [Greg's Wiki BashGuide (with Bash FAQ & Pitfalls)](https://mywiki.wooledge.org/BashGuide) (Greg Wooledge and the #bash community): the page on debugging and the FAQ about why a script works interactively but not from cron.
- [GNU Bash Reference Manual](https://www.gnu.org/software/bash/manual/) (GNU Project): "The Set Builtin" (`-x`, `-n`) and "Bash Variables" (`PS4`, `BASH_XTRACEFD`, `FUNCNAME`).
