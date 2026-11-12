#!/usr/bin/env bash
# C06-LAB16 check: runs ~/c06-lab16/bump.sh on fresh copies of the sample repository: a normal bump to
# 1.6.0 (values, comments, untouched files), a second run (must change nothing) and a repository with
# one invalid file (must exit non-zero and write nothing). Prints PASS/FAIL lines.
# Usage: bash check.sh            check your work
#        bash check.sh --cleaned  confirm cleanup removed everything
set -euo pipefail
export LC_ALL=C.UTF-8
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
work="$HOME/c06-lab16"
fails=0
pass() { echo "PASS $*"; }
fail() { echo "FAIL $*"; fails=$((fails + 1)); }

if [[ ${1:-} == --cleaned ]]; then
  if [[ -e $work ]]; then fail "$work still exists"; else pass "$work has been removed"; fi
  exit "$fails"
fi
[[ -s $work/bump.sh ]] || { fail "$work/bump.sh is missing or empty"; exit 1; }
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
snapshot() { (cd "$1" && find . -type f -exec sha256sum {} + | sort); }

# 1. normal bump
cp -a "$here/files/repo" "$tmp/repo"
rc=0
(cd "$work" && bash bump.sh "$tmp/repo" 1.6.0 "$here/files/action-majors.yaml") > "$tmp/out1" 2>&1 || rc=$?
if (( rc == 0 )); then pass "bump.sh exits 0 on a valid repository"
else fail "bump.sh exited $rc: $(tail -n 2 "$tmp/out1" | tr '\n' ' ')"; fi
rc=0
python3 "$here/files/verify.py" "$tmp/repo" "$here/files/repo" 1.6.0 || rc=$?
fails=$((fails + rc))

# 2. idempotence
before=$(snapshot "$tmp/repo")
(cd "$work" && bash bump.sh "$tmp/repo" 1.6.0 "$here/files/action-majors.yaml") > /dev/null 2>&1 || true
if [[ $(snapshot "$tmp/repo") == "$before" ]]; then pass "a second run with the same tag changes nothing"
else fail "a second run with the same tag changed files"; fi

# 3. refuse to write when a file does not validate
cp -a "$here/files/repo" "$tmp/bad"
printf 'apiVersion: v1\nkind: ConfigMap\ndata:\n\tkey: value\n' > "$tmp/bad/k8s/broken.yaml"
before=$(snapshot "$tmp/bad")
rc=0
(cd "$work" && bash bump.sh "$tmp/bad" 1.6.0 "$here/files/action-majors.yaml") > "$tmp/out3" 2>&1 || rc=$?
if (( rc != 0 )); then pass "bump.sh exits non-zero ($rc) when a file fails validation"
else fail "bump.sh should refuse a repository with an invalid file"; fi
if [[ $(snapshot "$tmp/bad") == "$before" ]]; then pass "no file was written in the invalid repository"
else fail "files were changed although validation failed"; fi

if command -v shellcheck > /dev/null; then
  if shellcheck "$work/bump.sh" > /dev/null; then pass "ShellCheck reports nothing for bump.sh"
  else fail "ShellCheck has findings for bump.sh"; fi
fi

echo "---"
if (( fails == 0 )); then echo "All checks passed."; else echo "$fails check(s) failed."; fi
exit $(( fails > 0 ))
