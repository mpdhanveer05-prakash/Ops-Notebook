---
id: C06-L20
course: C06
module: C06-M7
title: Linting and formatting with ShellCheck and shfmt
level: intermediate
type: hands-on
estimated_minutes: 90
prerequisites: [C06-L07]
environment: local-vm
cost: "Free"
tools: ["ubu1: Ubuntu Server 24.04 LTS", "ShellCheck 0.9.0 (Ubuntu 24.04 apt) or later; examples checked with 0.11.0", "shfmt 3.8.0 (Ubuntu 24.04 apt) or later; examples checked with 3.14.1", "Git 2.43", "pre-commit framework (optional, pip)", "bash-language-server (optional, editor)"]
diagrams: []
labs: [C06-LAB20]
browser: null
deprecations: []
status: draft
last_reviewed: 2026-11-12
validated_on: null
---

# Linting and formatting with ShellCheck and shfmt

## 1. Lesson introduction

Brewbase has inherited `provision.sh`, a 145-line script that has "worked for years". Point it at a directory whose name contains a space and it writes nothing, prints `ambiguous redirect`, then runs `cd` with too many arguments and deletes `*.old` files in **whatever directory you happened to be in**. Nobody noticed, because nobody had used a path with a space.

Every one of those bugs is visible without running the script. **ShellCheck**, a static analyser for shell scripts, reports 38 findings in that file, and the dangerous ones point straight at the lines above. A second tool, **shfmt**, rewrites the script into one consistent layout so that reviews show real changes, not whitespace.

This lesson teaches you to read ShellCheck's findings and fix the bug each one prevents (not just silence the warning), to suppress a finding properly when you really must, to agree a house style and enforce it with shfmt, and to run both automatically: in your editor while you type and in a Git pre-commit hook before anything reaches the repository. C06-L21 then adds tests, and C11 runs the same checks in CI.

**The problem this lesson solves:** shell scripts fail on input their author did not try. Linting catches most of those failures before they run, and formatting keeps a team's scripts readable and reviewable.

## 2. Prerequisites

- Strict mode, exit codes and failure handling ([C06-L07](L07_Strict_Mode_Exit_Codes_And_Failure_Handling.md)); quoting and word splitting ([C06-L02](L02_Variables_Quoting_And_Parameter_Expansion.md)).
- Basic Git: `git add`, `git commit`. The hook part includes a short refresher; Git hooks are covered fully in C09-L14.

**Self-check:**
1. What does `rm $dir/*.log` do when `dir="my logs"`?
2. Why is `local x=$(cmd)` a problem under `set -e`?
3. Where do Git hooks live in a repository?

## 3. Learning objectives

After this lesson you will be able to:

1. **Interpret** and **fix** common ShellCheck findings and **explain** the bug each prevents.
2. **Suppress** a finding correctly with a scoped directive and a justification.
3. **Format** scripts consistently with shfmt and **agree** a house style.
4. **Run** linting automatically in the editor and as a Git pre-commit hook.

## 4. Conceptual explanation

### 4.1 What a linter is, and what ShellCheck knows

A **linter** reads source code without running it and reports patterns that are probably wrong. ShellCheck understands Bash, POSIX sh, dash and ksh syntax, and has several hundred checks, each with a code like **SC2086** and a wiki page explaining it (`https://www.shellcheck.net/wiki/SC2086`).

Install it from the distribution:

```bash
sudo apt-get install -y shellcheck        # Ubuntu 24.04: 0.9.0
sudo dnf install -y ShellCheck            # Rocky 9: from EPEL (sudo dnf install epel-release first)
shellcheck --version
```

ShellCheck decides which shell to check for from the **shebang** (`#!/usr/bin/env bash`, `#!/bin/sh`), or from `--shell=bash` / a `# shellcheck shell=bash` directive for files without one (libraries you `source`).

Each finding has a **severity**:

| Severity | Meaning | Example |
|---|---|---|
| `error` | almost certainly broken | SC2068 unquoted `$@`; SC1009 parse errors |
| `warning` | very likely a bug | SC2155, SC2164, SC2034 |
| `info` | often a bug, depends on data | SC2086 unquoted variable |
| `style` | works, but there is a clearer or safer way | SC2006 backticks; SC2181 `$?` |

`-S warning` hides `info` and `style`. Do not use it to make a script "pass": SC2086, the most important check of all, is `info`.

Useful options: `-x` follows files you `source` (see SC1091 below); `-f gcc` prints one line per finding (good for counting and editors); `-f diff` prints a patch for the findings ShellCheck can fix automatically; `-e SC2034` excludes a code for one run.

### 4.2 The findings you will meet most often

**SC2086: double quote to prevent globbing and word splitting.**

```bash
base=$ROOT/$svc
mkdir -p $base/log          # SC2086
```

With `ROOT="/srv/brew base"`, the unquoted expansion is split into `/srv/brew` and `base/orders/log`, creating two wrong directories; with a `*` in the value it is also expanded as a glob. Fix: `mkdir -p "$base/log"`. Inside `[[ ]]` and on the right of a plain assignment no splitting happens, so ShellCheck does not complain there, but quoting is still harmless.

**SC2046: quote this to prevent word splitting** is the same problem for command substitution: `rm $(find . -name '*.tmp')` breaks on file names with spaces. Fix with `find ... -delete`, `-exec`, or `mapfile -d ''` with `-print0`.

**SC2068 / SC2145: `$@` unquoted or mixed into a string.** `run() { $@; }` re-splits every argument, so `run cp "my file" dest` copies `my` and `file`. Use `"$@"`. In a message, `echo "DRY: $@"` mixes an array into a string; use `"$*"`.

**SC2155: declare and assign separately.** `local port=$(port_for "$svc")` sets `$?` to the status of `local`, which is always 0, so a failing `port_for` is invisible even under `set -e`. Fix:

```bash
local port
port=$(port_for "$svc")
```

**SC2164: `cd` without a failure check.** `cd "$dir"; rm -f ./*.old` deletes in the **current** directory when `cd` fails. Fix: `cd "$dir" || return 1` (or `exit`), or avoid `cd` entirely and use full paths.

**SC2181: check the exit code directly.** `cmd; if [ $? -ne 0 ]` is fragile (any command added in between changes `$?`) and wordy. Write `if ! cmd; then`.

**SC2034: variable appears unused.** Either a typo (`SERVCIES=...` then `$SERVICES`) or dead code. Delete it, fix the name, or, for variables used by a script that sources this one, `export` it or add a justified directive.

**SC1090 / SC1091: cannot follow a sourced file.** `source "$here/../lib/common.sh"` uses a path ShellCheck cannot compute (SC1090), or a file it was not given (SC1091). Tell it where to look:

```bash
# shellcheck source=SCRIPTDIR/../lib/common.sh
source "${BB_LIB_DIR:-$here/../lib}/common.sh"
```

and run `shellcheck -x`. `SCRIPTDIR` means "the directory of the script being checked". Then functions and variables from the library are known and their misuse is checked too.

Also common: **SC2006** (backticks; use `$(...)`, which nests and reads better), **SC2045** (`for f in $(ls dir)` breaks on spaces; use `for f in dir/*`), **SC2035** (`rm *.old` treats a file named `-rf.old` as an option; use `./*.old`), **SC2003** (`expr`; use `$(( ))`), **SC2124** (assigning `$@` to a string; use an array).

### 4.3 Suppressing a finding, properly

Sometimes ShellCheck is wrong about your intent. Example: a check script where `[[ -f $f ]] && pass "..." || fail "..."` triggers SC2015 ("A && B || C is not if-then-else"), but `pass` always returns 0, so C never runs after A succeeds. Suppress it with a **directive** that is **scoped** as narrowly as possible and **says why**:

```bash
# shellcheck disable=SC2015  # pass() always returns 0, so "A && pass || fail" is safe
[[ -f $f ]] && pass "found $f" || fail "missing $f"
```

A directive placed **before a command** applies to that command (an `if` block, a function, a single line). Placed right after the shebang, before the first command, it applies to the whole file. Rules for a team:

- One code per directive where possible; never disable everything.
- A reason after `#` on the same line, so a reviewer can disagree with it.
- Prefer fixing the code. Most "false positives" turn out to be real bugs on unusual input.

Project-wide settings go in **`.shellcheckrc`** at the repository root (ShellCheck looks in the script's directory and its parents, then your home directory):

```text
# .shellcheckrc for brewbase-ops
external-sources=true
source-path=SCRIPTDIR
enable=require-variable-braces
```

`external-sources=true` is the same as `-x`; `enable=` turns on optional checks, which are off by default. Keep project-wide `disable=` lines out of it unless the whole team agrees; a global suppression hides real bugs in every future file.

### 4.4 Formatting with shfmt

**shfmt** parses a script and prints it back in a consistent format. It never changes what the script does.

```bash
sudo apt-get install -y shfmt        # Ubuntu 24.04: 3.8.0. Rocky 9: release binary (C06-LAB22)
shfmt -i 2 -ci -d provision.sh       # show a diff of what would change (exit 1 if anything would)
shfmt -i 2 -ci -w provision.sh       # rewrite the file in place
shfmt -i 2 -ci -l .                  # list files under . that are not formatted
```

| Flag | Meaning |
|---|---|
| `-i 2` | indent with 2 spaces (`-i 0`, the default, uses tabs) |
| `-ci` | indent `case` patterns inside `case ... esac` |
| `-bn` | put `&&` and `\|` at the start of continued lines (default: end) |
| `-sr` | a space after redirection operators (`> file`) |
| `-d` / `-w` / `-l` | diff / write / list |

The diff from `-d` on the reference solution of this lesson's lab, for example, moved `||` from the start of a continued line to the end of the previous one, and wrote `((! DRYRUN))` with a space. Options can also live in **`.editorconfig`**, which shfmt reads when no flags are given, so editors and shfmt agree:

```ini
[*.sh]
indent_style = space
indent_size = 2
switch_case_indent = true
```

Format a legacy file **in a commit of its own**, with no other changes. Then `git blame` and code review stay readable.

### 4.5 A house style

Tools settle layout; humans still agree the rest. A short written style for Brewbase scripts:

- **Shebang and mode:** `#!/usr/bin/env bash`, then `set -euo pipefail`, then a header comment: purpose, usage, exit codes.
- **Names:** `lower_snake_case` for functions and local variables; `UPPER_CASE` only for exported environment variables and `readonly` constants; executables without `.sh` in `bin/`, libraries with `.sh` in `lib/`.
- **Function order:** helpers first (`die`, `warn`, `usage`), then the work functions, then `main`, then a guarded `main "$@"` so the file can be sourced by tests (C06-L21).
- **Errors:** to stderr, prefixed with the program name, saying what failed and what to do. Exit codes documented: 0 ok, 1 runtime error, 2 usage.
- **Comments:** why, not what. Every suppression and every non-obvious regular expression gets one.
- **Gates:** no ShellCheck findings (at most a justified, scoped suppression) and `shfmt -i 2 -ci -d` clean, enforced by the hook and CI.

### 4.6 Linting in the editor

Feedback while typing is cheaper than feedback at commit time. **bash-language-server** (an open-source language server for Bash) runs ShellCheck as you type and offers completion and go-to-definition; the VS Code "Bash IDE" extension and Neovim or Emacs language-server clients use it. Install ShellCheck where the editor runs (or on the VM if you edit over SSH), then the extension; most editors can also run shfmt on save. The editor is a convenience; the hook and CI are the gates.

### 4.7 A pre-commit hook

A **Git hook** is a script Git runs at certain moments. `.git/hooks/pre-commit` runs before a commit is created; if it exits non-zero, the commit is refused. Hooks are local: they are not cloned or pushed (C09-L14 covers them fully). A hook that lints only the shell scripts being committed:

```bash
#!/usr/bin/env bash
# .git/hooks/pre-commit - refuse commits whose staged shell scripts fail ShellCheck or shfmt
set -euo pipefail
mapfile -t files < <(git diff --cached --name-only --diff-filter=ACMR -- '*.sh')
((${#files[@]})) || exit 0
status=0
shellcheck -x "${files[@]}" || status=1
shfmt -i 2 -ci -d "${files[@]}" || status=1
exit "$status"
```

`git diff --cached --name-only --diff-filter=ACMR` lists staged files that were added, copied, modified or renamed, not deleted ones. Install with `cp tools/pre-commit .git/hooks/ && chmod +x .git/hooks/pre-commit`, and keep the source in the repository so teammates install the same file. `git commit --no-verify` skips hooks, which is why CI must run the same checks.

The **pre-commit framework** (a Python tool, `pip install pre-commit`) manages hooks from a versioned config file instead and installs the tools itself:

```yaml
# .pre-commit-config.yaml (example; pin rev to current release tags)
repos:
  - repo: https://github.com/shellcheck-py/shellcheck-py
    rev: v0.10.0.1
    hooks:
      - id: shellcheck
  - repo: https://github.com/scop/pre-commit-shfmt
    rev: v3.10.0-2
    hooks:
      - id: shfmt
        args: [-i, "2", -ci, -d]
```

`pre-commit install` writes the Git hook; `pre-commit run --all-files` checks everything once. Pin `rev:` to exact tags and update deliberately; the tags above are examples, check the projects' release pages.

### 4.8 Linting in CI (preview)

The same commands become a CI job (C11-L05): `shellcheck -x bin/* lib/*.sh` and `shfmt -i 2 -ci -d .`. Both exit non-zero on findings, failing the job. CI is the gate that `--no-verify` cannot skip.

### Key terms

- **linter / static analysis:** checking code without running it.
- **SC code:** ShellCheck's identifier for a check, each with a wiki page.
- **severity:** error, warning, info, style.
- **directive:** a `# shellcheck ...` comment that changes checking for the next command or the file.
- **`.shellcheckrc` / `.editorconfig`:** project-wide settings for ShellCheck and shfmt.
- **pre-commit hook:** `.git/hooks/pre-commit`; a non-zero exit refuses the commit.

## 5. Architecture and working principles

ShellCheck and shfmt both start the same way: they **parse** the script into a syntax tree, the same structure Bash builds before running a line (C06-L01). Neither ever executes the script.

1. **Parse.** The file is tokenised and parsed according to the shell dialect from the shebang or directive. A syntax error stops here (ShellCheck reports SC10xx parse codes; shfmt prints the position and refuses to format).
2. **ShellCheck: analyse.** It walks the tree with hundreds of checks. Some look at single nodes (an unquoted expansion in a word that will be split: SC2086). Some track data flow across the file (a variable assigned and never read: SC2034; `$?` read after another command: SC2181). With `-x` and `source=` directives it parses sourced files too, so it knows their functions and variables.
3. **ShellCheck: filter and report.** Directives and `.shellcheckrc` remove suppressed codes; `-S` filters by severity; the formatter (`tty`, `gcc`, `json`, `diff`) prints the rest. The exit status is 0 only when nothing is reported, which is what makes hooks and CI work.
4. **shfmt: print.** It prints the tree back using the chosen options. Because it prints from the tree, comments and heredoc bodies are kept as they are, and the result is guaranteed to parse to the same tree. With `-d` it compares the result with the file and prints a unified diff; exit status 1 means "would change".
5. **Gates.** Editor (advisory, while typing) → pre-commit hook (local, skippable) → CI (shared, mandatory). Each runs the same commands with the same versions, ideally pinned, because new ShellCheck releases add checks.

What linting cannot do: it does not know your data (a `grep` pattern can be wrong without being suspicious), it does not run external commands, and it cannot prove the script does the right thing. That is the job of tests (C06-L21).

## 6. Real-world engineering examples

Illustrative scenarios.

- **The deploy script and the space.** A release script did `rm -rf $DEPLOY_DIR/$RELEASE/*`. A misconfigured job left `RELEASE` empty and `DEPLOY_DIR` set to `/srv/app `, with a trailing space. The command became `rm -rf /srv/app /*`. ShellCheck flags this line with SC2086 and, since `${var:?}` is the fix, SC2115 ("use `${var:?}` to ensure this never expands to `/*`").
- **Formatting wars.** A team spent review time on tabs versus spaces and where `then` goes. Adding `shfmt -d` to CI with one agreed set of flags ended the discussion; a single "format everything" commit preceded it.
- **The suppression that hid a bug.** A repository's `.shellcheckrc` disabled SC2086 globally "because it is noisy". A year later a backup script lost files whose names contained spaces. Re-enabling the check found 140 unquoted expansions; most were harmless, three were not.
- **The hook nobody had.** A team put its hook in `.git/hooks` on one laptop and assumed everyone had it. Moving the checks to the pre-commit framework config file in the repository and to CI made them universal.

## 7. Technical demonstration

On **ubu1 (Ubuntu 24.04)**, or Git Bash on Windows with ShellCheck and shfmt installed (`pip install shellcheck-py shfmt-py` provides both); outputs below were produced with ShellCheck 0.11.0 and shfmt 3.14.1. Ubuntu's 0.9.0 reports the same codes for this file.

### 7.1 Count and group the findings

```bash
cd ~/c06-lab20          # created by the lab's setup.sh
shellcheck -f gcc provision.sh | wc -l
shellcheck -f gcc provision.sh | grep -o 'SC[0-9]*' | sort | uniq -c | sort -rn
```

```text
38
     25 SC2086
      3 SC2006
      1 SC2181
      1 SC2164
      1 SC2155
      1 SC2145
      1 SC2124
      1 SC2068
      1 SC2045
      1 SC2035
      1 SC2034
      1 SC2003
```

Fix the rare, dangerous ones first (SC2068, SC2145, SC2164, SC2045), then the quoting.

### 7.2 Prove a finding is a real bug

```bash
mkdir -p /tmp/demo && cd /tmp/demo && touch keep.old
bash ~/c06-lab20/provision.sh "/tmp/brew base" orders
ls /tmp/demo
```

```text
provision.sh: line 50: [: /tmp/brew: binary operator expected
provision.sh: line 124: [: /tmp/brew: binary operator expected
provision.sh: line 74: $conf: ambiguous redirect
cp: -r not specified; omitting directory '/tmp/brew'
provision.sh: line 118: cd: too many arguments
orders: 1 file(s)
total: 1 file(s) in /tmp/brew base
base
```

(Paths shortened; this run was in Git Bash with the lab's `templates/` folder next to the script.) Read the damage: the `[` tests broke (SC2086), the config file was never written, `mkdir -p $base/$d` created a stray `base/orders/...` tree **in the current directory**, `keep.old` in the current directory was **deleted** because `cd` failed (SC2164, SC2086) and `rm -f *.old` (SC2035) ran where you stood, and the summary counted the wrong thing. The script still exited 0.

### 7.3 Let ShellCheck propose fixes

```bash
shellcheck -f diff provision.sh > fixes.patch
git apply --stat fixes.patch
```

ShellCheck can generate patches for mechanical fixes such as adding quotes. Read the patch: it quotes `$@` where the right fix is an array, and it cannot fix SC2155 or SC2164 for you. Use it as a starting point, then review.

### 7.4 Format and see the diff

```bash
shfmt -i 2 -ci -d provision.sh | head -n 12
shfmt -i 2 -ci -w provision.sh && git diff --stat
```

The diff shows four-space indentation becoming two, `;;` moved onto their own lines in multi-command `case` branches, and backticks rewritten as `$(...)` (the same command, in the modern form). Commit this formatting change on its own.

### 7.5 The hook in action

```bash
cp ~/c06-labs/LAB20_Bring_A_Legacy_Script_To_Zero_Warnings/files/pre-commit .git/hooks/
chmod +x .git/hooks/pre-commit
printf '#!/bin/bash\nfor f in `ls`; do echo $f; done\n' > bad.sh
git add bad.sh && git commit -m "try"; echo "exit=$?"
```

```text
In bad.sh line 2:
for f in `ls`; do echo $f; done
         ^--^ SC2045 (error): Iterating over ls output is fragile. Use globs.
...
pre-commit: ShellCheck found problems (fix them, or justify a '# shellcheck disable=' line)
exit=1
```

The commit was refused. `git rm --cached bad.sh && rm bad.sh` to tidy up.

## 8. Hands-on lab

The full lab is in [`../labs/LAB20_Bring_A_Legacy_Script_To_Zero_Warnings/README.md`](../labs/LAB20_Bring_A_Legacy_Script_To_Zero_Warnings/README.md). Summary:

- **Objective:** the provided legacy `provision.sh` (145 lines) produces 38 ShellCheck findings. Fix them all (one justified suppression allowed), format with shfmt, and add a pre-commit hook.
- **Environment and cost:** ubu1, or any Linux with Bash; free; about 60 minutes. `setup.sh` installs ShellCheck and shfmt from Ubuntu's packages if missing and creates a Git repository in `~/c06-lab20`.
- **Validation:** `bash check.sh`: `shellcheck` and `shfmt -d` report nothing, the provided behaviour tests pass (including the cases with spaces that the legacy script fails), and committing a bad script is blocked by your hook.
- **Cleanup:** `bash cleanup.sh`.

## 9. Common mistakes and troubleshooting

| Symptom | Likely cause | Fix |
|---|---|---|
| Quoting `"$SERVICES"` makes the loop run once with all names | The value was a space-separated string used as a list | Use an array: `SERVICES=("$@")`, `for s in "${SERVICES[@]}"` |
| SC2155 still reported after "fixing" | `local x; x=$(...)` written on one line with `;` is fine; `readonly x=$(...)` and `export x=$(...)` also trigger it | Declare first, assign on its own line |
| SC1091 `Not following` | Sourced path not given or not computable | `# shellcheck source=SCRIPTDIR/...` and `-x` |
| A directive has no effect | Placed after the command, or a typo in the code | Put it on the line **before** the command; check the code |
| File-wide directive ignored | Placed after the first command | Directly after the shebang and header comments |
| shfmt changes the file every run | Two tools with different settings (editor vs CLI) | One source of truth: `.editorconfig` or the same flags everywhere |
| shfmt: `reached EOF without matching` | A syntax error | Fix the syntax (`bash -n` shows it too) |
| Hook does not run | Not executable, wrong name, or in a clone where it was never installed | `chmod +x .git/hooks/pre-commit`; install from the repository copy |
| Hook passes, CI fails | Different ShellCheck versions | Pin the version in both (package version, pre-commit `rev`) |
| `set -u` added and the script now dies on `$1` | Unset positional parameter | `${1:-}` with an explicit check and usage message |

**Security note:** ShellCheck catches several injection-shaped bugs (unquoted variables passed to `rm`, `eval`, `ssh`), but a clean report is not a security review. Review anything that builds commands from input.

## 10. Best practices

- **Zero findings is the standard**, at the severity ShellCheck defaults to; every exception is a scoped directive with a reason.
- **Fix the bug, not the message**: understand each code's wiki page before changing the line.
- **One formatting commit, then enforce**: format legacy code in a commit of its own, then make `shfmt -d` a gate.
- **Keep the settings in the repository** (`.shellcheckrc`, `.editorconfig`, the hook source or `.pre-commit-config.yaml`), with tool versions pinned.
- **Three layers:** editor for speed, pre-commit for habit, CI for enforcement.
- **Lint libraries too**, with `# shellcheck shell=bash` at the top and `-x` so sourced code is checked in context.
- **Write the house style down** in the repository's README or CONTRIBUTING file; tools cannot check names or error messages.

## 11. Knowledge check

1. **(Output interpretation)** ShellCheck reports `SC2164 (warning): Use 'cd ... || exit' or 'cd ... || return' in case cd fails.` on `cd $ROOT/$1/log` followed by `rm -f *.old`. Describe the worst case and give the fixed lines.
2. **(Multiple choice)** Which change fixes SC2155 on `local port=$(port_for "$svc")`? a) `local port="$(port_for "$svc")"` b) `local port; port=$(port_for "$svc")` c) `declare -r port=$(port_for "$svc")` d) `# shellcheck disable=SC2155`
3. **(Conceptual)** Why is running ShellCheck with `-S warning` to "get to zero" a bad idea?
4. **(Practical)** Write a correctly scoped and justified suppression for SC2034 on a variable `BB_LOG_FORMAT` that is used by the scripts that source this library.
5. **(Practical)** Give the shfmt command that shows what would change in all scripts under `bin/` with 2-space indentation and indented `case` patterns, and the one that applies it.
6. **(Scenario)** A teammate's commits contain lint errors although the repository "has a pre-commit hook". Give two possible reasons and a fix that does not depend on each laptop.
7. **(Conceptual)** What does SC1091 mean, and what two changes make ShellCheck check the sourced library properly?
8. **(Scenario)** `for f in $(ls "$dir"); do cp "$f" /backup/; done` triggers SC2045. Give an input that breaks it and the corrected loop.

Answers with explanations: [`../exercises/L20_answers.md`](../exercises/L20_answers.md)

## 12. Practical assignment

**Set up linting for the brewbase-ops repository.** Using your scripts from C06-LAB03 to C06-LAB19 (or the reference copies in `/opt/brewbase-ops`):

1. Put them in a Git repository with `bin/` and `lib/`.
2. Add `.shellcheckrc` (sourced files followed, `source-path=SCRIPTDIR`) and `.editorconfig` for shfmt (2 spaces, indented `case`).
3. Bring every script to zero findings and shfmt-clean, with at most one justified suppression in the whole repository. Format in a separate commit from the fixes.
4. Add a `tools/pre-commit` hook (or `.pre-commit-config.yaml`) and a `make lint` target that runs exactly the same checks.
5. Write `CONTRIBUTING.md` with your house style in at most 15 bullet points.

**Acceptance criteria:**

- `shellcheck -x bin/* lib/*.sh` and `shfmt -d .` both exit 0 in a fresh clone.
- `git log --oneline` shows a formatting-only commit separate from the lint fixes.
- Installing the hook and committing a script containing `rm -rf $dir/*` is refused.
- `make lint` and the hook give the same result on the same files.

Hints (open only after a real attempt): [`../exercises/L20_hints.md`](../exercises/L20_hints.md) · Reference solution (open last): [`../exercises/L20_solution.md`](../exercises/L20_solution.md)

## 13. Lesson summary

- **ShellCheck** statically analyses shell scripts; each finding has an **SC code**, a severity and a wiki page. The default severity is the right gate; SC2086 is `info` and matters most.
- Know the common codes and the bug behind each: **SC2086/SC2046** splitting and globbing, **SC2068/SC2145** `$@` handling, **SC2155** masked exit status, **SC2164** unchecked `cd`, **SC2181** indirect `$?`, **SC2034** unused variables, **SC1090/SC1091** sourced files (`source=` directive and `-x`).
- **Suppress** with `# shellcheck disable=SCxxxx  # reason` placed before the command it applies to; keep project settings in **`.shellcheckrc`**.
- **shfmt** reformats from the syntax tree: `-i 2 -ci -d` to check, `-w` to write, `.editorconfig` to share settings. Format legacy code in its own commit.
- A **house style** covers what tools cannot: names, function order, error messages, exit codes, comments.
- Run checks in the **editor** (bash-language-server), as a **pre-commit hook** (local, skippable) and in **CI** (mandatory), with pinned versions.

## 14. Further learning

Optional. This lesson is complete without these.

- [ShellCheck (shell script linter)](https://www.shellcheck.net/) (Vidar Holen, open source): paste a script into the web page for instant feedback; every SC code links to a wiki page with the reasoning and fixes.
- [Greg's Wiki BashGuide (with Bash FAQ & Pitfalls)](https://mywiki.wooledge.org/BashGuide) (Greg Wooledge & the #bash community): the "Bash Pitfalls" page explains the bugs behind many ShellCheck codes in depth.
- [GNU Bash Reference Manual](https://www.gnu.org/software/bash/manual/) (GNU Project): the "Shell Expansions" chapter is the authority on why unquoted expansions split and glob.
