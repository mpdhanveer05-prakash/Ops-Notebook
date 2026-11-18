#!/usr/bin/env bash
# C09-LAB01 reference solution: the commands a learner types, as a script.
# It sets the GLOBAL Git configuration (the purpose of the lab) but keeps an identity or editor you already set.
set -euo pipefail
WORK="${C09_WORK:-$HOME/c09-work}"
TEST="$WORK/lab01/line-endings-test"

echo "== Step 1: version"
git --version

echo "== Step 2: global baseline"
git config --global user.name  >/dev/null || git config --global user.name "Brewbase Learner"
git config --global user.email >/dev/null || git config --global user.email "learner@example.com"
git config --global init.defaultBranch main
if ! git config --global core.editor >/dev/null; then
  if command -v code >/dev/null; then git config --global core.editor "code --wait"
  elif command -v nano >/dev/null; then git config --global core.editor nano
  else git config --global core.editor vi
  fi
fi
case "$(uname -s)" in
  MINGW*|MSYS*|CYGWIN*) git config --global core.autocrlf true ;;
  *) git config --global core.autocrlf input ;;
esac
git config --global --list --show-origin

echo "== Step 3: the test repository"
cd "$TEST"
file deploy-menu.sh 2>/dev/null || true          # ... with CRLF line terminators
git init
git branch --show-current                         # main
printf '%s\n' '# Line-ending rules for everyone who clones this repository' \
  '* text=auto' '*.sh text eol=lf' '*.ps1 text eol=crlf' '*.png binary' > .gitattributes
git add .gitattributes NOTES.txt
git add --chmod=+x deploy-menu.sh                 # stores LF (eol=lf) and mode 100755 on any OS
git ls-files --eol
git ls-files -s deploy-menu.sh
git commit -q -m "chore: add deploy-menu script with LF line endings"

echo "== Step 4: evidence"
git log --oneline
git show HEAD:deploy-menu.sh | file - 2>/dev/null || true
rm deploy-menu.sh && git restore deploy-menu.sh  # let Git rewrite the working copy with LF
git ls-files --eol deploy-menu.sh
git status --short
