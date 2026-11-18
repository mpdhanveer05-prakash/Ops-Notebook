# C09-L01 Practical assignment: reference solution

Open only after you have a complete answer of your own. The script and the attribute checks below were run in Git Bash (Git for Windows 2.56) with `GIT_CONFIG_GLOBAL` pointing at a test file; on ubu1 the only expected difference is `core.autocrlf=input` and `core.editor=nano`.

## 1. `git-baseline.sh`

```bash
#!/usr/bin/env bash
# git-baseline.sh: apply the Brewbase Git baseline to this machine (safe to run again).
# Usage: bash git-baseline.sh "Full Name" "email@example.com"
set -euo pipefail

if [[ $# -ne 2 ]]; then
  echo "usage: $0 \"Full Name\" \"email@example.com\"" >&2
  exit 2
fi
name=$1 email=$2

git config --global user.name "$name"
git config --global user.email "$email"
git config --global init.defaultBranch main

if command -v code >/dev/null 2>&1; then
  git config --global core.editor "code --wait"
else
  git config --global core.editor nano
fi

case "$(uname -s)" in
  MINGW*|MSYS*|CYGWIN*) git config --global core.autocrlf true ;;   # Git Bash on Windows
  *)                    git config --global core.autocrlf input ;;  # Linux, macOS
esac

git config --global --list --show-origin
```

Testing the acceptance criteria:

```bash
bash git-baseline.sh; echo "exit $?"
```

```text
usage: git-baseline.sh "Full Name" "email@example.com"
exit 2
```

```bash
bash git-baseline.sh "Ravi Kumar" "ravi@example.com" >/dev/null
bash git-baseline.sh "Ravi Kumar" "ravi@example.com" >/dev/null
git config --global --list | sort | uniq -d | wc -l      # 0: no duplicate keys
git config --global core.autocrlf                        # true in Git Bash, input on ubu1
```

## 2. `.gitattributes` for brewbase-ops

```text
# Line-ending and binary rules for everyone who clones brewbase-ops
* text=auto

*.sh      text eol=lf
*.py      text eol=lf
Makefile  text eol=lf

*.ps1     text eol=crlf

*.png     binary
*.jpg     binary
*.jpeg    binary
*.pdf     binary
```

```bash
git check-attr text eol -- x.sh x.ps1 x.png Makefile
printf 'echo hi\r\n' > t.sh && git add t.sh && git ls-files --eol t.sh
```

```text
x.sh: text: set
x.sh: eol: lf
x.ps1: text: set
x.ps1: eol: crlf
x.png: text: unset
x.png: eol: unspecified
Makefile: text: set
Makefile: eol: lf
i/lf    w/crlf  attr/text eol=lf        t.sh
```

## 3. `README-git-setup.md` (example)

> **Why we have a Git baseline.** Git records your name and email in every commit, so we all set them the same way on every machine, and we name the first branch `main` like our hosting platform. Your editor must exist on the machine you are using, or Git cannot ask you for a commit message. Windows and Linux end lines differently, and a Bash script with Windows line endings fails on our servers, so each machine gets the right `core.autocrlf` (`true` on Windows, `input` elsewhere). Run `git-baseline.sh "Your Name" "your@email"` on every new laptop and server.
>
> **Why the repository has a `.gitattributes`.** Personal settings can be wrong or forgotten. The `.gitattributes` file is committed, so it applies to everyone automatically and overrides personal settings: scripts are always stored and checked out with LF, PowerShell scripts with CRLF, and images and PDFs are never converted.

## Marking notes

- Full marks need: argument check with non-zero exit; quoted variables; idempotence shown; correct OS detection; the editor fallback; a `.gitattributes` that passes the `check-attr` test; and an explanation in the learner's own words.
- A common partial answer sets `core.autocrlf` in `.gitattributes`: that is not possible (it is a configuration setting, not an attribute). The attribute equivalents are `text` and `eol`.
- Using `--add` with `git config` breaks idempotence (duplicate keys); deduct and point to hint 3.
