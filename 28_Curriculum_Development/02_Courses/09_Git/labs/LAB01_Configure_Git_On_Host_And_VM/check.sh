#!/usr/bin/env bash
# C09-LAB01 check: is Git configured to the course baseline, and does the test repository store
# deploy-menu.sh with LF line endings and as executable? Run it on the host AND on ubu1.
#   bash check.sh            check this machine
#   bash check.sh --cleaned  check that cleanup.sh removed the test folder
set -euo pipefail
WORK="${C09_WORK:-$HOME/c09-work}"
DIR="$WORK/lab01"
TEST="$DIR/line-endings-test"

if [[ "${1:-}" == --cleaned ]]; then
  if [[ -e "$DIR" ]]; then echo "FAIL $DIR still exists"; exit 1; fi
  echo "PASS $DIR removed"; exit 0
fi

fails=0
pass() { echo "PASS $*"; }
fail() { echo "FAIL $*"; fails=$((fails + 1)); }
gget() { git config --global --get "$1" 2>/dev/null || true; }

case "$(uname -s)" in
  MINGW*|MSYS*|CYGWIN*) os=windows; want_crlf=true ;;
  *) os=unix; want_crlf=input ;;
esac

# 1. Git version 2.40 or later
ver=$(git --version | sed -n 's/^git version \([0-9]*\)\.\([0-9]*\).*/\1 \2/p')
read -r major minor <<< "${ver:-0 0}"
if (( major > 2 || (major == 2 && minor >= 40) )); then pass "git $major.$minor (2.40 or later)"; else fail "git version is '$(git --version)': install 2.40 or later"; fi

# 2. Global identity
name=$(gget user.name); email=$(gget user.email)
if [[ -n $name ]]; then pass "global user.name is '$name'"; else fail "global user.name is not set: git config --global user.name \"Your Name\""; fi
if [[ $email =~ ^[^@[:space:]]+@[^@[:space:]]+\.[^@[:space:]]+$ ]]; then pass "global user.email is '$email'"; else fail "global user.email '$email' is missing or not an email address"; fi

# 3. Default branch, editor, line endings
db=$(gget init.defaultBranch)
if [[ $db == main ]]; then pass "global init.defaultBranch is main"; else fail "global init.defaultBranch is '${db}', expected main"; fi
ed=$(gget core.editor)
if [[ -z $ed ]]; then
  fail "global core.editor is not set (nano, vim or \"code --wait\")"
elif command -v "${ed%% *}" >/dev/null 2>&1; then
  pass "global core.editor is '$ed' and '${ed%% *}' exists on this machine"
else
  fail "global core.editor is '$ed' but '${ed%% *}' is not installed here"
fi
if [[ $ed == code* && $ed != *--wait* ]]; then fail "core.editor uses VS Code without --wait: Git would see an empty message"; fi
ac=$(gget core.autocrlf)
if [[ $ac == "$want_crlf" ]]; then pass "global core.autocrlf is $ac (right for $os)"; else fail "global core.autocrlf is '${ac}', expected $want_crlf on $os"; fi

# 4. The test repository
if [[ ! -e "$DIR/.c09-lab01" ]]; then
  fail "$DIR not found: run setup.sh first"
elif ! git -C "$TEST" rev-parse --verify -q HEAD >/dev/null 2>&1; then
  fail "$TEST is not a repository with at least one commit (git init, then add and commit)"
else
  br=$(git -C "$TEST" branch --show-current)
  if [[ $br == main ]]; then pass "test repository is on branch main"; else fail "test repository is on branch '$br', expected main"; fi

  aemail=$(git -C "$TEST" log -1 --format=%ae)
  if [[ $aemail == "$email" ]]; then pass "last commit's author email matches your global identity"; else fail "last commit was made as '$aemail', not your global '$email'"; fi

  if git -C "$TEST" ls-files --error-unmatch .gitattributes >/dev/null 2>&1; then pass ".gitattributes is committed"; else fail ".gitattributes is not tracked in the repository"; fi
  eol=$(git -C "$TEST" check-attr eol -- deploy-menu.sh | sed 's/.*: //')
  if [[ $eol == lf ]]; then pass ".gitattributes gives deploy-menu.sh eol=lf"; else fail "deploy-menu.sh has eol '$eol': add a rule such as '*.sh text eol=lf'"; fi

  if blob=$(git -C "$TEST" cat-file -p HEAD:deploy-menu.sh 2>/dev/null); then
    if grep -q $'\r' <<< "$blob"; then
      fail "the committed deploy-menu.sh still contains CRLF (git ls-files --eol shows i/crlf; use git add --renormalize .)"
    else
      pass "the committed deploy-menu.sh has LF line endings only"
    fi
    if command -v file >/dev/null; then
      desc=$(git -C "$TEST" show HEAD:deploy-menu.sh | file -b -)
      if [[ $desc == *CRLF* ]]; then fail "file reports: $desc"; else pass "file reports: $desc"; fi
    fi
  else
    fail "deploy-menu.sh is not in the last commit"
  fi

  mode=$(git -C "$TEST" ls-tree HEAD -- deploy-menu.sh | cut -d' ' -f1)
  if [[ $mode == 100755 ]]; then pass "deploy-menu.sh is committed as executable (100755)"; else fail "deploy-menu.sh is committed with mode '${mode}', expected 100755 (git update-index --chmod=+x)"; fi

  if git -C "$TEST" ls-files --error-unmatch NOTES.txt >/dev/null 2>&1; then pass "NOTES.txt is committed"; else fail "NOTES.txt is not committed"; fi

  dirty=$(git -C "$TEST" status --porcelain)
  if [[ -z $dirty ]]; then pass "working tree is clean"; else fail "uncommitted changes remain: $(tr '\n' ' ' <<< "$dirty")"; fi
fi

echo "INFO identity on this machine: $name <$email> (it must be identical on the host and on ubu1)"
if (( fails > 0 )); then echo "RESULT: $fails check(s) failed"; exit 1; fi
echo "RESULT: all checks passed"
