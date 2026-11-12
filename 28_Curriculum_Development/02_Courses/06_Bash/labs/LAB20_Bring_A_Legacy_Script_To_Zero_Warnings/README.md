# C06-LAB20 Bring a legacy script to zero warnings

> Lesson: [C06-L20 Linting and formatting with ShellCheck and shfmt](../../lessons/L20_Linting_And_Formatting_With_ShellCheck_And_Shfmt.md) · Tier: `local-vm` · Cost: free · About 60 minutes · Status: draft

## Objective

The inherited `provision.sh` (145 lines) produces 38 ShellCheck findings and breaks on paths with spaces. Fix every finding (one justified suppression allowed), format it with shfmt, and add a pre-commit hook. Success: `shellcheck` and `shfmt -d` report nothing, the provided behaviour tests pass, and committing a bad script is blocked.

## Environment and cost

ubu1 (Ubuntu 24.04), or any Linux with Bash 5 and Git. Free. About 60 minutes. `setup.sh` uses `sudo apt-get` only if ShellCheck, shfmt or Git are missing. The scripts also run in Git Bash on Windows when ShellCheck and shfmt are on `PATH` (for example `pip install shellcheck-py shfmt-py`).

## Prerequisites

C06-L20 read; C06-L02 (quoting) and C06-L07 (strict mode).

## Tools and versions

| Tool | Version | Notes |
|---|---|---|
| ShellCheck | 0.9.0 (Ubuntu 24.04) or later | the finding count was measured with 0.11.0 |
| shfmt | 3.8.0 (Ubuntu 24.04) or later | flags `-i 2 -ci` |
| Git | 2.43 | the work directory is a repository |

## What you will build (sketch)

```text
~/c06-lab20/                 (Git repository, or $C06_LAB20_DIR)
  provision.sh               legacy -> zero findings, shfmt -i 2 -ci clean
  templates/logging.conf     copied into each service's etc/
  tests/behaviour-tests.sh   19 cases: usage, defaults, spaces, dry run, bad names, old-log cleanup
  .git/hooks/pre-commit      shellcheck + shfmt -d on staged *.sh, refuses the commit on findings
```

## Steps

### Step 1: set up and measure

```bash
cd ~/c06-labs/LAB20_Bring_A_Legacy_Script_To_Zero_Warnings
bash setup.sh
cd ~/c06-lab20
shellcheck -f gcc provision.sh | grep -o 'SC[0-9]*' | sort | uniq -c | sort -rn
bash tests/behaviour-tests.sh provision.sh | grep FAIL
```

The legacy script fails the two "spaces" cases. The tests describe what the script must do; your clean-up must make all of them pass without changing anything else.

### Step 2: see the damage for yourself

Run lesson section 7.2 in a scratch directory. Note which finding caused each symptom.

### Step 3: format first, in its own commit

```bash
shfmt -i 2 -ci -w provision.sh
bash tests/behaviour-tests.sh provision.sh | grep -c PASS
git commit -am "Format provision.sh with shfmt; no behaviour change"
```

### Step 4: fix the dangerous findings

SC2068 and SC2145 (`run`), SC2124 (`SERVICES=$@`: make it an array), SC2045 (the `ls` loop), SC2164 and SC2035 (`cleanup_old`), SC2155 (`local port=$(...)`), SC2181. Run the tests after each.

### Step 5: quoting, backticks, expr, unused variable

Work through the SC2086 lines; replace backticks, `expr` and the unused variable. Consider `set -euo pipefail` and `[[ ]]`, and re-run the tests: strict mode exposes `$1` being unset when no argument is given (use `${1:-}`).

### Step 6: zero and clean

```bash
shellcheck provision.sh && shfmt -i 2 -ci -d provision.sh && bash tests/behaviour-tests.sh provision.sh
git commit -am "provision.sh: fix all ShellCheck findings"
```

### Step 7: the pre-commit hook

Write `.git/hooks/pre-commit` as in lesson section 4.7 (or copy `files/pre-commit` from this lab after writing your own), `chmod +x` it, and try to commit a bad script. Keep a copy in `tests/` or `tools/` so it is versioned.

## Validation

```bash
bash check.sh
```

```text
PASS shellcheck reports nothing
PASS 0 suppression(s) (at most 1 allowed)
PASS shfmt -i 2 -ci -d reports no differences
PASS behaviour tests pass (19 cases)
PASS pre-commit hook installed and executable
PASS the hook blocked a commit of a bad script
```

The hook test stages a temporary `zz-check-bad.sh`, expects the commit to be refused, and removes it again. A suppression must carry a reason on the same line.

## Troubleshooting

| Symptom | Cause | Fix |
|---|---|---|
| `summary counts 6 files` fails | `total` computed from strings, or templates not copied | Use `$((total + n))`; check `copy_templates` |
| `dry run creates nothing` fails | `mkdir -p "$ROOT"` not routed through `run` | Use `run mkdir -p "$ROOT"` |
| Default services become one service called `orders menu inventory` | Quoted a string list | Use an array |
| Hook never runs | Not executable | `chmod +x .git/hooks/pre-commit` |
| check.sh: shfmt differences after you formatted | Edited after formatting | `shfmt -i 2 -ci -w provision.sh` again |

## Cleanup

```bash
bash cleanup.sh
bash check.sh --cleaned
```

ShellCheck and shfmt stay installed; C06-LAB21 and C06-LAB22 use them.

## Stretch goals

- Replace the hand-written hook with the pre-commit framework and a pinned `.pre-commit-config.yaml`.
- Enable the optional check `require-variable-braces` in `.shellcheckrc` and decide as a team whether to keep it.
- Run `shellcheck -f diff` on the original file and compare its automatic fixes with yours.
