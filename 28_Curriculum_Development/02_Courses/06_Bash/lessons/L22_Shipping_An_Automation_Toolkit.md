---
id: C06-L22
course: C06
module: C06-M7
title: Shipping an automation toolkit
level: intermediate
type: hands-on
estimated_minutes: 150
prerequisites: [C06-L21, C06-L19]
environment: local-vm
cost: "Free"
tools: ["ubu1 and a fresh throwaway Ubuntu Server 24.04 VM (Multipass or a clone)", "rocky1: Rocky Linux 9", "GNU make 4.3, Git 2.43", "jq 1.7, mawk 1.3.4 (Ubuntu default awk), gawk 5 (Rocky default awk)", "ShellCheck, shfmt (C06-L20), bats-core 1.11.1 (C06-L21)"]
diagrams: [C06-D08]
labs: [C06-LAB22]
browser: null
deprecations: []
status: draft
last_reviewed: 2026-11-12
validated_on: null
---

# Shipping an automation toolkit

## 1. Lesson introduction

Over this course you built `bb-logs`, `check-orders`, `switch-release`, a nightly summary, timers and tests. They live in your home directory on ubu1, and they work. Then a colleague clones them onto a new server and writes: "`make test` says `bats: No such file`, `bb-config` cannot read `/home/admin/...`, the JSON report says `jq: command not found`, the summary dies with an awk syntax error, and `switch-release` complains that sed cannot read a file called `s/^current=...`." Every one of those worked on your machine.

**Shipping** a toolkit means making it work on a machine you have never seen: a predictable layout, an install and uninstall, explicit dependencies with clear messages, configuration that is not tied to your home directory, a declaration of which platforms are supported, tests that bring their own tools, and versioned releases. This is the Bash half of project P02 (the Python half comes from C05), and the habits apply to any code you hand to someone else.

This lesson teaches the layout and Makefile of a toolkit, dependency checks, configuration with defaults, installing to `/usr/local` or `~/.local`, the GNU-versus-BSD and gawk-versus-mawk differences that break scripts on other systems, versioning with release tags, and how to diagnose "passes locally, fails on a clean machine". It ends with the question every toolkit eventually meets: when should this be Python instead?

**The problem this lesson solves:** scripts that work only where they were written are a liability; a toolkit that installs and passes its tests on a clean machine from a fresh clone is an asset a team can depend on.

## 2. Prerequisites

- Tests with bats, stubs and pinned test libraries ([C06-L21](L21_Testing_Scripts_With_Bats.md)); linting ([C06-L20](L20_Linting_And_Formatting_With_ShellCheck_And_Shfmt.md)).
- Scheduled jobs and their failure modes ([C06-L19](L19_Troubleshooting_Jobs_That_Did_Not_Run.md)), because the toolkit's commands run from timers.
- Git basics (clone, commit, tag); release tags are covered fully in C09-L10.

**Self-check:**
1. What does `readlink -f "${BASH_SOURCE[0]}"` return when the script was started through a symlink?
2. Which `awk` runs when you type `awk` on a fresh Ubuntu Server?
3. What is the difference between `git tag v1.0.0` and `git tag -a v1.0.0 -m "..."`?

## 3. Learning objectives

After this lesson you will be able to:

1. **Organise** scripts as a toolkit with `bin`, `lib`, `tests`, a Makefile and documentation.
2. **Make** a toolkit portable by checking dependencies, avoiding hard-coded paths and declaring supported platforms.
3. **Diagnose** why a toolkit that passes locally fails on a clean machine.
4. **Decide**, with stated criteria, when a script should be rewritten in Python.

## 4. Conceptual explanation

### 4.1 A layout everyone recognises

```text
brewbase-ops/
├── bin/            executables, no .sh extension: bb-logs, check-orders, switch-release ...
├── lib/            sourced libraries: common.sh, config.sh (not executable)
├── etc/            default configuration: ops.conf
├── tests/          *.bats, test_helper.bash; pinned bats in tests/test_helper/
├── systemd/        unit files for the timers (C06-L18)
├── Makefile        lint, fmt, test, install, uninstall
├── README.md       what it is, supported platforms, dependencies, how to install and use
├── CHANGELOG.md    what changed in each version
└── DEPENDENCIES    commands needed at run time, one per line
```

The rules behind it: **commands** live in `bin/` and are named for what users type; **shared code** in `lib/` so scripts do not copy helpers; **data** (configuration defaults, units) separate from code; **tests** next to the code they test; and **metadata** (README, CHANGELOG, DEPENDENCIES) that answers a newcomer's first questions. The same shape works for Python projects (C05) and for most Go and Node tools, which is why reviewers find their way around it.

### 4.2 make as the front door

`make` reads a `Makefile` of **targets**, each with commands (indented with a **tab**, not spaces). A toolkit's Makefile is its front door: nobody needs to know the exact ShellCheck flags or where bats lives.

```make
PREFIX ?= $(HOME)/.local
LIBDIR  = $(PREFIX)/lib/brewbase-ops
BATS    = tests/test_helper/bats-core/bin/bats
SCRIPTS = $(wildcard bin/*) $(wildcard lib/*.sh)

.PHONY: lint fmt test test-deps install uninstall

lint:
	shellcheck -x $(SCRIPTS)
	shfmt -i 2 -ci -d $(SCRIPTS)

test: test-deps
	$(BATS) tests/

install:
	install -d $(LIBDIR)/bin $(LIBDIR)/lib $(LIBDIR)/etc $(PREFIX)/bin
	install -m 755 bin/* $(LIBDIR)/bin/
	install -m 644 lib/*.sh $(LIBDIR)/lib/
	install -m 644 etc/ops.conf $(LIBDIR)/etc/
	for f in bin/*; do ln -sfn $(LIBDIR)/$$f $(PREFIX)/bin/$${f#bin/}; done
```

Points worth knowing: `?=` sets a default that the caller can override (`make install PREFIX=/usr/local`); `.PHONY` marks targets that are not files; `$$` passes a literal `$` to the shell; each command line runs in its own shell, so `cd` on one line does not affect the next; `test: test-deps` makes `test` depend on another target. `make lint test install` runs three targets in order and stops at the first failure.

**Install layout.** `install` (from coreutils) copies with a mode in one step. The toolkit keeps its own tree in `$(PREFIX)/lib/brewbase-ops/` (so `lib/` and `etc/` stay next to `bin/`), and links each command into `$(PREFIX)/bin`, which is on users' `PATH`:

| PREFIX | For | Needs |
|---|---|---|
| `~/.local` (default here) | one user; `~/.local/bin` is on `PATH` on Ubuntu and Rocky once it exists (log in again) | nothing |
| `/usr/local` | every user, and system timers | `sudo make install PREFIX=/usr/local` |
| `/opt/brewbase-ops` | a self-contained tree, often with packaging | `sudo`, and a `PATH` entry |

Never install into `/usr/bin` or `/usr/lib`: those belong to the package manager. Always provide `make uninstall`, which removes exactly what `install` created.

### 4.3 Scripts that find their own files

The script in `/usr/local/bin/bb-config` is a symlink to `/usr/local/lib/brewbase-ops/bin/bb-config`. To find `lib/` and `etc/`, it must resolve the link:

```bash
here=$(cd -- "$(dirname -- "$(readlink -f -- "${BASH_SOURCE[0]}")")" && pwd)
source "$here/../lib/common.sh"
```

`readlink -f` follows every symlink to the real file, so `here` is the toolkit's `bin/` wherever it was installed and however it was called. Libraries can do the same for themselves with `${BASH_SOURCE[0]}`, which inside a sourced file is the library's path.

What not to do is the first fault in the lab:

```bash
BB_OPS_CONF=/home/admin/brewbase-ops/etc/ops.conf      # works for exactly one user on one machine
```

### 4.4 Configuration: files, environment and defaults

A toolkit needs settings (log directory, orders URL, release directory). A predictable order of precedence, highest first:

1. a **command-line option** (`--config FILE`, `--log-dir DIR`);
2. an **environment variable** (`BB_OPS_CONF`, `BB_LOG_DIR`), convenient for cron, timers (`Environment=`) and tests;
3. a **configuration file** (system-wide `/etc/brewbase/ops.conf`, or the toolkit's `etc/ops.conf`);
4. a **built-in default** in the script.

In Bash, levels 2 and 4 are one expansion: `log_dir=${BB_LOG_DIR:-/var/log/brewbase}`. The lab's fixed `lib/config.sh`:

```bash
_bb_lib_dir=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
BB_OPS_CONF=${BB_OPS_CONF:-$_bb_lib_dir/../etc/ops.conf}
```

Read configuration files as data (`KEY=value` lines parsed with `read`), not with `source`: sourcing a configuration file executes whatever is in it, with the script's privileges. Validate values after loading (a URL that starts with `http`, a directory that exists) and fail with a message naming the file and key.

### 4.5 Dependencies: declare them, check them, explain them

Every external command a script runs is a dependency: `jq`, `curl`, `systemctl`, even `awk` (which one?) and `bats` for the tests. Three habits:

1. **Declare** them in one place a human and a machine can read: a `DEPENDENCIES` file, a README section, and for packages the package metadata.
2. **Check** them at the start of the script that needs them, with `command -v` (a builtin that prints the path, or fails, without running anything):

```bash
need_cmd() {
  local c
  for c in "$@"; do
    command -v "$c" >/dev/null 2>&1 || die "missing dependency '$c' (install it, then retry)" 4
  done
}
need_cmd jq curl
```

```text
bb-report-json: missing dependency 'jq' (install it, then retry)
```

That one line replaces `line 9: jq: command not found` in the middle of a pipeline, possibly after the script has half done its work. A distinct exit code (4 here) lets callers tell "not installed" from "failed".

3. **Bring test dependencies with the tests.** `make test` should not assume bats is installed. The fixed Makefile fetches the pinned tags on first use:

```make
test-deps:
	@test -x $(BATS) || git clone -q --depth 1 --branch $(BATS_CORE_TAG) https://github.com/bats-core/bats-core.git tests/test_helper/bats-core
```

(The alternative is to commit `tests/test_helper/`, which works offline.) Avoid `which`: it is an external program, absent on some minimal systems, and its exit status is unreliable on others; `command -v` is part of POSIX.

### 4.6 Platforms: GNU, BSD, mawk and gawk

"Linux" scripts quietly depend on **GNU** tool behaviour. macOS and the BSDs ship BSD versions; Alpine and many container images use **BusyBox**. Differences that break scripts:

| Need | GNU (Ubuntu, Rocky) | BSD (macOS) | Portable approach |
|---|---|---|---|
| In-place edit | `sed -i 's/a/b/' f` | `sed -i '' 's/a/b/' f` | write to a temp file and `mv`; or declare GNU |
| Extended regex in sed | `sed -E` (also `-r`) | `sed -E` | `-E` |
| Date arithmetic | `date -d yesterday +%F` | `date -v-1d +%F` | compute in the caller, or declare GNU |
| Resolve symlinks | `readlink -f` | `readlink -f` only on macOS 12.3+ | `realpath`, or declare |
| Replace a link atomically | `mv -T` | not available | declare |
| Recursive grep with `-P` (Perl regex) | `grep -P` | not available | `grep -E` |

The lab's `switch-release` was written on a Mac with `sed -i ''`. GNU sed reads the `''` as the **script** and the real script as a **file name**, hence `sed: can't read s/^current=.*/...: No such file or directory`. The fix depends on a decision: **declare** "Linux with GNU tools" (then use GNU syntax and say so in the README), or make it portable (temp file plus `mv`). Both are valid; leaving it undecided is not.

**awk** has the same trap within Linux. Ubuntu's default `awk` is **mawk** (fast, POSIX); Rocky's is **gawk** (GNU awk, many extensions). `asort`, `asorti`, `gensub`, `strftime` before mawk 1.3.4, `PROCINFO` and three-argument `match` are gawk-only. A script developed on Rocky (or on a machine where someone installed gawk) fails on a fresh Ubuntu with `function asorti never defined` or a syntax error. Either stay inside POSIX awk (the lab's fix: let `sort` do the sorting), or call `gawk` explicitly and declare it as a dependency.

**Declare supported platforms** in the README ("Ubuntu 24.04 and Rocky Linux 9; GNU coreutils, GNU sed; not macOS or BusyBox"), test on each of them (the lab uses a fresh Ubuntu VM and rocky1; CI can use containers), and refuse clearly elsewhere if it matters: `sed --version >/dev/null 2>&1 || die "GNU sed required"`.

### 4.7 Versions and releases

People install a **version**, not "whatever was on main that day". A minimal release process:

- **Semantic versioning:** `MAJOR.MINOR.PATCH`. Bump MAJOR for incompatible changes (an option removed, an exit code changed), MINOR for new features, PATCH for fixes. Scripts print it with `-V`.
- **CHANGELOG.md:** a section per version, newest first, saying what changed for users.
- **An annotated Git tag** on the release commit: `git tag -a v1.0.0 -m "brewbase-ops 1.0.0"`, then `git push origin v1.0.0`. Annotated tags record who tagged and when; C09-L10 covers tagging and release branches.
- **Install from a tag:** `git clone --branch v1.0.0 ...` or `git checkout v1.0.0`, so two servers installed a week apart run the same code.

### 4.8 When a script has outgrown Bash

Bash is excellent glue: run commands, connect their output, check exit codes, a few hundred lines. Signs that a tool should move to Python (C05):

| Sign | Why Bash struggles |
|---|---|
| **Data structures** beyond flat lists and one-level associative arrays: nested records, lists of objects | Bash has no nesting; you end up encoding structure in strings |
| **JSON-heavy logic**: more `jq` programs than shell lines, or building JSON by hand | quoting two languages at once; errors are hard to read |
| **Long-lived state or concurrency**: a daemon, retries with backoff across many targets, a queue | signals, `wait`, and subshell scoping become fragile |
| **Arithmetic** beyond integers, dates across time zones | only integer arithmetic; date handling relies on GNU `date` |
| **Unit-testable libraries** with many small functions and edge cases | possible with bats, but every function is global and every test forks processes |
| **Size**: more than about 300-500 lines, or many functions calling each other | no modules, no types, weak error handling |
| **Portability** to Windows or macOS users | GNU/BSD differences; no native Windows shell |

Criteria to **stay** in Bash: the work is mainly running other programs, the data is lines of text, the script is short, and the target machines are known Linux systems. A useful exercise for P02: write down which of `brewbase-ops`'s commands meet which signs. `bb-report-json` (JSON shaping) is the strongest candidate to move; `check-orders` and `switch-release` (run commands, check status) are good Bash.

### Key terms

- **toolkit:** a set of related commands with shared libraries, tests, an install and documentation.
- **PREFIX:** the root an install goes under (`/usr/local`, `~/.local`).
- **`command -v`:** POSIX way to ask whether a command exists and where.
- **GNU vs BSD tools:** different implementations of the same commands, with incompatible options.
- **mawk / gawk:** two awk implementations; Ubuntu's default is mawk, Rocky's gawk.
- **semantic versioning, annotated tag, CHANGELOG:** the pieces of a release.
- **clean machine:** a fresh install with only what the toolkit declares, the only honest test of portability.

## 5. Architecture and working principles

```mermaid
%% C06-D08 brewbase-ops toolkit structure and delivery
%% Used in: C06-L22. Alt text: The brewbase-ops Git repository holds bin, lib, etc, tests, systemd units, a Makefile, README, CHANGELOG and DEPENDENCIES. make lint and make test run on the developer's machine and in CI; a version tag marks a release. A fresh clone on a clean Ubuntu or Rocky machine runs make install, which copies the toolkit to PREFIX/lib/brewbase-ops and links the commands into PREFIX/bin; the scripts find lib and etc relative to themselves, check DEPENDENCIES with command -v, and the timers run the installed commands.
flowchart LR
    subgraph REPO["brewbase-ops Git repository"]
      BIN["bin/<br/>bb-logs, check-orders,<br/>bb-nightly-summary, switch-release"]
      LIB["lib/<br/>common.sh, config.sh"]
      ETC["etc/ops.conf"]
      TESTS["tests/*.bats<br/>pinned bats in test_helper/"]
      UNITS["systemd/<br/>*.service, *.timer"]
      META["Makefile, README,<br/>CHANGELOG, DEPENDENCIES"]
    end
    DEV["Developer machine<br/>make lint test"]
    CI["CI (C11)<br/>make lint test"]
    TAG["git tag v1.0.0<br/>(C09-L10)"]
    subgraph CLEAN["Clean machine: Ubuntu 24.04 or Rocky 9"]
      CLONE["git clone, checkout v1.0.0"]
      INST["make install PREFIX=/usr/local"]
      PREFIX["/usr/local/lib/brewbase-ops/{bin,lib,etc}<br/>links in /usr/local/bin"]
      RUN["timers and people run<br/>bb-nightly-summary, check-orders"]
    end
    REPO --> DEV
    REPO --> CI
    CI -->|"green"| TAG
    TAG --> CLONE
    CLONE --> INST
    INST --> PREFIX
    PREFIX -->|"scripts find lib/ and etc/ relative to themselves;<br/>command -v checks DEPENDENCIES"| RUN
```

*Figure C06-D08: the toolkit's repository, its checks, a tagged release, and installation on a clean machine.*

1. **The repository** is the single source: code, tests, units, defaults and metadata travel together.
2. **Checks** (`make lint test`) run on the developer's machine and in CI with the same pinned tools.
3. **A tag** marks a commit that passed as a release, with a CHANGELOG entry.
4. **Delivery** is a fresh clone of the tag on a clean machine, then `make install` into a PREFIX.
5. **At run time** the installed scripts resolve their own location, read configuration with defaults, and check their dependencies before doing anything; timers (C06-L18) call the installed paths.

Why things break between "here" and "there": anything that is true on the developer's machine but **not in the repository** (an installed tool, a file in their home directory, a gawk binary, a bats in `/usr/local/bin`, an environment variable in their `.bashrc`) is invisible to step 4. The lab's clean-machine test makes that boundary explicit.

**Alt text:** The brewbase-ops Git repository holds bin, lib, etc, tests, systemd units, a Makefile, README, CHANGELOG and DEPENDENCIES. make lint and make test run on the developer's machine and in CI; a version tag marks a release. A fresh clone on a clean Ubuntu or Rocky machine runs make install, which copies the toolkit to PREFIX/lib/brewbase-ops and links the commands into PREFIX/bin; the scripts find lib and etc relative to themselves, check DEPENDENCIES with command -v, and the timers run the installed commands.

## 6. Real-world engineering examples

Illustrative scenarios.

- **The laptop-only toolkit.** An ops team's scripts lived in one engineer's home directory and were run over SSH as that user. When the engineer was on holiday, the incident runbook's first step failed. Moving them to a repository with `make install PREFIX=/usr/local` and a README made them a team tool.
- **The container that had no bash.** A health-check script was copied into an Alpine-based image, where `/bin/sh` is BusyBox and bash is absent. The image's healthcheck failed with "not found" for the script itself (its shebang). Declaring "requires bash", and installing it in the image, fixed it; the README now says so.
- **The awk that sorted on Fridays.** A report used `asort` and ran on a jump host that had gawk installed for another tool. When the job moved to a fresh Ubuntu host it failed. The fix was ten lines of POSIX awk and `sort`.
- **The rewrite that paid off.** A 900-line Bash tool that reconciled JSON inventories from three APIs had more `jq` than Bash and no tests for its matching logic. Rewritten in Python with unit tests, it became shorter and its bugs became visible. Its small Bash wrapper that runs it from a timer stayed.

## 7. Technical demonstration

On **ubu1 (Ubuntu 24.04)** unless marked. The faults shown are the ones planted in the lab; reproduce them there.

### 7.1 Which awk, which sed?

```bash
readlink -f "$(command -v awk)"; awk -W version 2>/dev/null | head -n 1
sed --version | head -n 1
echo 'b a c' | awk '{ n = split($0, x); asort(x); print x[1] }'
```

```text
/usr/bin/mawk
mawk 1.3.4 20240123
sed (GNU sed) 4.9
mawk: line 1: function asort never defined
```

On rocky1 the same commands print `/usr/bin/gawk`, `GNU Awk 5.1.0` and `a`. (Exact mawk and sed versions vary with updates.)

### 7.2 A BSD habit on a GNU system

```bash
printf 'current=1.4.0\n' > /tmp/state
sed -i '' 's/^current=.*/current=1.5.0/' /tmp/state; echo "exit=$?"
sed -i 's/^current=.*/current=1.5.0/' /tmp/state && cat /tmp/state
```

```text
sed: can't read s/^current=.*/current=1.5.0/: No such file or directory
exit=2
current=1.5.0
```

The lab's tests produced exactly this message from `switch-release`.

### 7.3 Make a missing dependency explain itself

```bash
cd ~/c06-lab22/brewbase-ops
env PATH=/usr/bin:/bin bash -c 'command -v jq || echo "jq not found"'
```

Then compare the broken `bin/bb-report-json` (fails inside a pipeline with `jq: command not found`, exit 127) with one that calls `need_cmd jq` first (one clear line, exit 4).

### 7.4 A clean machine without a new VM

The lab's `files/cleanroom.sh` makes a disposable clean machine on the current one: a fresh `git clone` (so only committed files exist), an empty `HOME`, and a `PATH` with only a base set of tools plus those listed in `DEPENDENCIES`, with `awk` pointing at mawk. Then it runs `make install`, `make test`, and the tests again against the installed copy:

```bash
bash ~/c06-labs/LAB22_Works_Here_Fails_There/files/cleanroom.sh ~/c06-lab22/brewbase-ops
```

The real test is still a real clean machine: a throwaway VM (`multipass launch 24.04 --name clean1`, then clone and `make install test`) and rocky1. The simulation catches most faults in seconds and runs in CI; the VMs catch what a simulation cannot (packages, `/etc` defaults, SELinux on Rocky).

### 7.5 Install, use, uninstall

```bash
make install                                  # PREFIX=~/.local
command -v bb-config; bb-config
make uninstall; command -v bb-config || echo "gone"
```

```text
installed to /home/admin/.local/lib/brewbase-ops; commands linked in /home/admin/.local/bin
/home/admin/.local/bin/bb-config
config:      /home/admin/.local/lib/brewbase-ops/bin/../lib/../etc/ops.conf
log_dir:     /var/log/brewbase
...
gone
```

(Output from the fixed toolkit; the user name is the lab VM's.)

## 8. Hands-on lab

The full lab is in [`../labs/LAB22_Works_Here_Fails_There/README.md`](../labs/LAB22_Works_Here_Fails_There/README.md). Summary:

- **Starting state (broken):** `brewbase-ops` 0.9.0, assembled from this course's scripts with `make lint test install`, passes on its author's laptop. Installed on a clean Ubuntu VM and on rocky1 it fails: `jq` missing and undeclared, a hard-coded `/home` path, BSD `sed -i ''` syntax on GNU sed, a gawk-only awk function under mawk, and missing bats helper libraries.
- **Your task:** fix each cause **in the toolkit**, not on the machines; declare supported platforms; release 1.0.0 with a tag and CHANGELOG entry.
- **Validation:** `bash check.sh` checks each cause in the committed code, then runs `files/cleanroom.sh` on a fresh clone: `make install` and `make test` must pass, also against the installed copy. On your own VMs, `make install test` from a fresh clone on a new Ubuntu VM and rocky1 is the manual equivalent.
- **Cleanup:** `bash cleanup.sh`.

## 9. Common mistakes and troubleshooting

| Symptom on the clean machine | Cause | Fix in the toolkit |
|---|---|---|
| `X: command not found`, exit 127, deep in a pipeline | Undeclared dependency | `DEPENDENCIES`, README, `need_cmd X` at the start |
| `cannot read /home/someone/...` | Hard-coded path | Resolve relative to the script; env override; defaults |
| `function asort never defined` / awk syntax error | gawk-only feature under mawk | POSIX awk, or require and call `gawk` |
| `sed: can't read s/...: No such file` | BSD `sed -i ''` on GNU sed | GNU syntax and declare Linux, or temp file plus `mv` |
| `illegal option -- d` from `date` | GNU `date -d` on macOS/BSD | Declare GNU, or compute differently |
| `make: bats: No such file` | Test tools assumed installed | Pin and fetch in `make test`, or vendor them |
| Works after `make install` only for its author | Installed under the author's home, or `PATH` | PREFIX; `~/.local/bin` or `/usr/local/bin` |
| Fails only from cron or a timer | Environment (C06-L17, C06-L19) | Absolute paths in units; `PATH` set in the script |
| Works in your clone, not in a fresh one | Uncommitted or ignored file used | `git status`; test from a fresh clone |
| `bad interpreter: /bin/bash^M` | CRLF line endings | `.gitattributes` with `*.sh text eol=lf` (C06-L06) |

**Debugging procedure:** reproduce on a clean machine (or the clean-room script), read the **first** error, ask "what does this rely on that is not in the repository or not declared?", fix it in the repository, commit, and re-run from a fresh clone. Never fix by installing something by hand on the target: the next machine fails again.

**Security notes:** `make install` with `sudo` runs the Makefile as root: review it, and never pipe a remote script into `sudo bash`. Read configuration as data, not with `source`. Install root-run scripts as `root:root 755` so no other user can modify them.

## 10. Best practices

- **One repository, one layout:** `bin/`, `lib/`, `etc/`, `tests/`, `Makefile`, `README.md`, `CHANGELOG.md`, `DEPENDENCIES`.
- **`make lint test install uninstall`** as the only interface people need; the same targets in CI.
- **No absolute paths to your own files:** resolve from `BASH_SOURCE`; settings by option, environment, file, default.
- **Declare and check dependencies** with `command -v` and a distinct exit code; pin and fetch test tools.
- **Declare supported platforms** and test on each, from a fresh clone, on clean machines (VMs, containers or a clean-room script in CI).
- **Version every release:** semantic version in `-V`, CHANGELOG entry, annotated tag; install from tags.
- **Know when to stop:** apply the section 4.8 criteria and move parts to Python when they are met.

## 11. Knowledge check

1. **(Conceptual)** Why does the toolkit install into `$(PREFIX)/lib/brewbase-ops/` and link commands into `$(PREFIX)/bin`, rather than copying `bin/*` straight into `$(PREFIX)/bin`?
2. **(Output interpretation)** On a fresh Ubuntu VM, `bb-nightly-summary` prints `mawk: line 4: function asorti never defined`. It works on rocky1. Explain and give two fixes.
3. **(Practical)** Write a `need_cmd` function and the line that checks for `jq` and `curl`, with the exit code you would use and why.
4. **(Scenario)** `make test` passes in your clone, fails in a colleague's fresh clone with `tests/test_helper/bats-core/bin/bats: No such file or directory`. What is going on, and what are two fixes?
5. **(Multiple choice)** Which is the safest default PREFIX for a toolkit that each engineer installs for themselves? a) `/usr/bin` b) `/usr/local` c) `~/.local` d) `/opt`
6. **(Scenario)** `switch-release` fails on Ubuntu with `sed: can't read s/^current=.*/current=1.5.0/: No such file or directory`. Explain what sed received and the two ways to fix it.
7. **(Practical)** List the steps and commands to release brewbase-ops 1.1.0 after adding a new option.
8. **(Decision)** Using the criteria in section 4.8, decide for each of `check-orders`, `bb-report-json` and a planned "reconcile orders between the API and the database every minute with retries" tool whether it should stay in Bash. Justify each in one sentence.

Answers with explanations: [`../exercises/L22_answers.md`](../exercises/L22_answers.md)

## 12. Practical assignment

**Prepare the Bash half of project P02.** Turn your own course scripts into a toolkit you would hand to a colleague:

1. Assemble `bb-logs`, `check-orders`, `switch-release`, `bb-nightly-summary` (and any others) with the layout of section 4.1, your tests from C06-LAB21 and the timer units from C06-LAB18 in `systemd/`.
2. Write the Makefile with `lint`, `fmt`, `test` (fetching pinned bats), `install`, `uninstall`, and an `install-units` target that installs and enables the timers when run with `sudo` and `PREFIX=/usr/local`.
3. Write README sections: purpose, supported platforms, dependencies, install, configuration (precedence order), usage per command, exit codes.
4. Test from a fresh clone on a clean Ubuntu 24.04 VM and on rocky1; record the commands and results in `docs/TESTED.md`.
5. Tag v1.0.0 with a CHANGELOG entry. Add `docs/PYTHON.md`: for each command, stay in Bash or move to Python, with the criteria you applied.

**Acceptance criteria:**

- On both clean machines: `git clone --branch v1.0.0 ...; make install test` passes; `make uninstall` leaves nothing behind (show `find` output).
- `make lint` is clean; every script supports `-h` and `-V`.
- A missing dependency produces a one-line message naming it, never `command not found`.
- `docs/PYTHON.md` applies at least four criteria from section 4.8.

Hints (open only after a real attempt): [`../exercises/L22_hints.md`](../exercises/L22_hints.md) · Reference solution (open last): [`../exercises/L22_solution.md`](../exercises/L22_solution.md)

## 13. Lesson summary

- A **toolkit** has `bin/`, `lib/`, `etc/`, `tests/`, a **Makefile** (`lint fmt test install uninstall`), README, CHANGELOG and DEPENDENCIES.
- **Install** to a PREFIX (`~/.local`, `/usr/local`), keeping the toolkit's own tree and linking commands into `PREFIX/bin`; scripts find their `lib/` and `etc/` with `readlink -f` on `BASH_SOURCE`.
- **Configuration** by option, environment, file, then default (`${VAR:-default}`); read config as data.
- **Dependencies** are declared and checked with `command -v` up front; test tools are pinned and fetched.
- **Platforms:** GNU vs BSD (`sed -i`, `date -d`, `readlink -f`, `mv -T`) and mawk vs gawk (`asort`, `gensub`) break scripts; declare supported platforms and test on clean machines from a fresh clone.
- **Releases:** semantic versions, CHANGELOG, annotated tags (C09-L10).
- **Move to Python** when data structures, JSON logic, long-lived state, testable libraries or size outgrow Bash (C05).

## 14. Further learning

Optional. This lesson is complete without these.

- [GNU Bash Reference Manual](https://www.gnu.org/software/bash/manual/) (GNU Project): the "Bash POSIX Mode" and "Shell Builtin Commands" sections help decide what is portable.
- [The Art of Command Line](https://github.com/jlevy/the-art-of-command-line) (Joshua Levy, community): its "macOS only" section lists GNU-versus-BSD differences in practice.
- [DevOps Exercises (interview questions and exercises)](https://github.com/bregman-arie/devops-exercises) (Arie Bregman & community): the shell scripting exercises are a good source of small tools to add to your toolkit; verify answers against official docs.
