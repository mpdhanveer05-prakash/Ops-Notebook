# common.sh: shared helpers for the C16 minicloud labs. Sourced by setup/solution/check/cleanup; not run directly.
# Picks a Python 3.9+ interpreter (override with PYTHON=...) and converts paths for Windows Python under Git Bash.
if [[ -z ${PYTHON:-} ]]; then
  for _c in python3 python; do
    if command -v "$_c" >/dev/null 2>&1 && "$_c" -c 'import sys; sys.exit(sys.version_info < (3, 9))' >/dev/null 2>&1; then PYTHON=$_c; break; fi
  done
fi
[[ -n ${PYTHON:-} ]] || { echo "FAIL no Python 3.9+ found (set PYTHON=...)"; exit 1; }
winpath() { if command -v cygpath >/dev/null 2>&1; then cygpath -m "$1"; else printf '%s' "$1"; fi; }
mc() { "$PYTHON" "$base/minicloud.py" "$@"; }
pass() { echo "PASS $*"; }
fail() { echo "FAIL $*"; fails=$((fails + 1)); }
fails=0
