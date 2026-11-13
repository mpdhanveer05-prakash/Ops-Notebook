#!/usr/bin/env bash
# C05-LAB10 check: runs ~/c05-lab10/summarise.py on a fresh copy of the manifests and compares its
# JSON summary with files/expected-summary.json (services, latest-tagged list and the four planted
# schema errors by file, document and path), then checks exit codes and stderr.
# Usage: bash check.sh            check your work
#        bash check.sh --cleaned  confirm cleanup removed everything
set -euo pipefail
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
work="$HOME/c05-lab10"
fails=0
pass() { echo "PASS $*"; }
fail() { echo "FAIL $*"; fails=$((fails + 1)); }
if [[ ${1:-} == --cleaned ]]; then
  if [[ -e $work ]]; then fail "$work still exists"; else pass "$work has been removed"; fi
  exit $(( fails > 0 ))
fi
py="$work/.venv/bin/python"
[[ -x $py ]] || { fail "$py missing - run setup.sh"; exit 1; }
[[ -f $work/summarise.py ]] || { fail "$work/summarise.py missing"; exit 1; }
tmp=$(mktemp -d); trap 'rm -rf "$tmp"' EXIT
cp -r "$here/files/manifests" "$here/files/schemas" "$tmp/"

rc=0; "$py" "$work/summarise.py" "$tmp/manifests" --schemas "$tmp/schemas" > "$tmp/out.json" 2> "$tmp/err.txt" || rc=$?
if (( rc == 1 )); then pass "exit 1 when schema errors exist"; else fail "exit $rc with schema errors (expected 1): $(head -n 1 "$tmp/err.txt")"; fi
if "$py" "$here/files/compare.py" "$tmp/out.json" "$here/files/expected-summary.json"; then :; else fails=$((fails + 1)); fi
for spec in "compose.yaml services.worker" "k8s/inventory-api.yaml spec.replicas" \
            "k8s/orders-api.yaml containers[0].env[1].value" "k8s/orders-api.yaml containers[0].ports[0].containerPort"; do
  f=${spec%% *}; p=${spec#* }
  if grep -F "$f" "$tmp/err.txt" | grep -qF "$p"; then pass "stderr names $f and $p"; else fail "stderr should have a line naming $f and $p"; fi
done

mkdir -p "$tmp/good"; cp "$tmp/manifests/k8s/payments.yaml" "$tmp/good/"
rc=0; "$py" "$work/summarise.py" "$tmp/good" --schemas "$tmp/schemas" > "$tmp/good.json" 2> /dev/null || rc=$?
if (( rc == 0 )); then pass "exit 0 for a valid manifest set"; else fail "exit $rc for a valid manifest set (expected 0)"; fi

if grep -v '^[[:space:]]*#' "$work/summarise.py" | grep -qE 'yaml\.load\(|yaml\.load_all\(|Loader *= *yaml\.(Unsafe|Full)?Loader'; then
  fail "use yaml.safe_load / safe_load_all, not yaml.load"; else pass "only safe YAML loading"; fi
echo "---"
if (( fails == 0 )); then echo "All checks passed."; else echo "$fails check(s) failed."; fi
exit $(( fails > 0 ))
