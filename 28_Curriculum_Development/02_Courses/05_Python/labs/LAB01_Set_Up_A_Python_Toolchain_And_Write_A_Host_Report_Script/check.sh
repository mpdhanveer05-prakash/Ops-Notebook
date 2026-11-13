#!/usr/bin/env bash
# C05-LAB01 check: prints PASS/FAIL lines and exits non-zero if anything fails.
# Usage: bash check.sh            check ~/c05-lab01/hostinfo.py
#        bash check.sh --cleaned  confirm cleanup removed everything
set -euo pipefail
work="$HOME/c05-lab01"
fails=0
pass() { echo "PASS $*"; }
fail() { echo "FAIL $*"; fails=$((fails + 1)); }

if [[ ${1:-} == --cleaned ]]; then
  if [[ -e $work ]]; then fail "$work still exists"; else pass "$work has been removed"; fi
  exit "$fails"
fi
script="$work/hostinfo.py"
[[ -f $script ]] || { fail "$script does not exist"; exit 1; }

first=$(head -n 1 "$script")
if [[ $first == '#!/usr/bin/env python3' ]]; then pass "shebang is #!/usr/bin/env python3"
else fail "first line should be #!/usr/bin/env python3, found: $first"; fi
if [[ -x $script ]]; then pass "hostinfo.py is executable"; else fail "hostinfo.py is not executable (chmod +x hostinfo.py)"; fi

out=""
if out=$(cd "$work" && ./hostinfo.py 2>&1); then pass "./hostinfo.py exits 0"
else fail "./hostinfo.py failed: $out"; fi

field() { sed -n "s/^$1: //p" <<< "$out" | head -n 1; }
expect() {   # expect FIELD EXPECTED
  local got; got=$(field "$1")
  if [[ $got == "$2" ]]; then pass "$1: $got"; else fail "$1: expected '$2', got '$got'"; fi
}
expect hostname "$(hostname)"
expect kernel "$(uname -r)"
expect user "$(whoami)"
pyver=$("${PYTHON:-python3}" -c 'import platform; print(platform.python_version())')
expect python "$pyver"
if [[ -r /etc/os-release ]]; then
  expect os "$(. /etc/os-release && echo "$PRETTY_NAME")"
elif [[ -n $(field os) ]]; then pass "os: $(field os) (no /etc/os-release on this system)"
else fail "no 'os:' line"; fi

echo "---"
if (( fails == 0 )); then echo "All checks passed."; else echo "$fails check(s) failed."; fi
exit $(( fails > 0 ))
