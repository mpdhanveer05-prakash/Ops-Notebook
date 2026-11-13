#!/usr/bin/env bash
# C05-LAB11 check: renders all three environments from ~/c05-lab11 into a temporary folder, runs the
# shipped validator, checks the staging values, re-runs to prove nothing changes, tests --diff, and
# proves that a missing variable and unquoted NO / 1.10 make gen.py fail instead of rendering.
# Usage: bash check.sh            check your work
#        bash check.sh --cleaned  confirm cleanup removed everything
set -euo pipefail
work="$HOME/c05-lab11"
fails=0
pass() { echo "PASS $*"; }
fail() { echo "FAIL $*"; fails=$((fails + 1)); }
if [[ ${1:-} == --cleaned ]]; then
  if [[ -e $work ]]; then fail "$work still exists"; else pass "$work has been removed"; fi
  exit $(( fails > 0 ))
fi
py="$work/.venv/bin/python"
[[ -x $py && -f $work/gen.py ]] || { fail "run setup.sh first ($work/gen.py or .venv missing)"; exit 1; }
cd "$work"
tmp=$(mktemp -d); trap 'rm -rf "$tmp"' EXIT
out="$tmp/out"

# 1. all environments render and validate
for env in dev staging prod; do
  if "$py" gen.py "$env" --out "$out" > "$tmp/run1-$env.txt" 2>&1; then pass "$env renders"
  else fail "$env does not render: $(tail -n 1 "$tmp/run1-$env.txt")"; fi
done
if "$py" nginx_check.py "$out"/*/nginx-upstream.conf > /dev/null 2> "$tmp/nginx.txt"; then
  pass "nginx_check accepts all three nginx-upstream.conf files"
else
  fail "nginx_check rejects the output: $(head -n 1 "$tmp/nginx.txt")"
fi

# 2. staging values are what the YAML author meant
envf="$out/staging/orders-api.env"
for want in COUNTRY=NO API_VERSION=1.10 FEATURE_NORDIC_PRICING=on; do
  key=${want%%=*}
  if grep -qx "$want" "$envf" 2> /dev/null; then pass "staging orders-api.env has $want"
  else fail "staging orders-api.env should contain $want (has: $(grep "^$key=" "$envf" 2> /dev/null || echo nothing))"; fi
done
if grep -q 'X-Api-Version 1.10;' "$out/staging/nginx-upstream.conf" 2> /dev/null; then pass "staging NGINX header carries version 1.10"
else fail "staging NGINX header should say X-Api-Version 1.10"; fi

# 3. idempotent: a second run changes nothing
touch "$tmp/marker"
sleep 1
for env in dev staging prod; do "$py" gen.py "$env" --out "$out" > "$tmp/run2-$env.txt" 2>&1 || true; done
if grep -qi 'unchanged' "$tmp/run2-staging.txt" && ! grep -qiE '^(changed|wrote)' "$tmp/run2-staging.txt"; then
  pass "second run reports unchanged"
else
  fail "second run should report every file as unchanged (got: $(head -n 1 "$tmp/run2-staging.txt"))"
fi
rewritten=$(find "$out" -type f -newer "$tmp/marker" | wc -l)
if (( rewritten == 0 )); then pass "second run did not rewrite any file"; else fail "second run rewrote $rewritten file(s)"; fi

# 4. --diff shows the difference and writes nothing
sed -i 's/^DB_POOL_SIZE=.*/DB_POOL_SIZE=999/' "$envf"
rc=0; "$py" gen.py staging --out "$out" --diff > "$tmp/diff.txt" 2>&1 || rc=$?
if grep -q '^-DB_POOL_SIZE=999' "$tmp/diff.txt" && grep -q '^+DB_POOL_SIZE=20' "$tmp/diff.txt"; then pass "--diff shows a unified diff"
else fail "--diff should print a unified diff with -DB_POOL_SIZE=999 and +DB_POOL_SIZE=20"; fi
if (( rc == 1 )); then pass "--diff exits 1 when there are differences"; else fail "--diff exited $rc with differences (expected 1)"; fi
if grep -qx 'DB_POOL_SIZE=999' "$envf"; then pass "--diff did not write the file"; else fail "--diff must not write files"; fi
"$py" gen.py staging --out "$out" > /dev/null 2>&1 || true
rc=0; "$py" gen.py staging --out "$out" --diff > "$tmp/diff2.txt" 2>&1 || rc=$?
if (( rc == 0 )) && [[ ! -s $tmp/diff2.txt ]]; then pass "--diff is silent and exits 0 when up to date"
else fail "--diff should print nothing and exit 0 when up to date (exit $rc)"; fi

# 5. faults fail loudly
cp -r values "$tmp/v1"; sed -i '/proxy_read_timeout/d' "$tmp/v1/staging.yaml" "$tmp/v1/base.yaml"
rc=0; "$py" gen.py staging --values "$tmp/v1" --out "$tmp/o1" > "$tmp/e1.txt" 2>&1 || rc=$?
if (( rc != 0 )) && grep -q proxy_read_timeout "$tmp/e1.txt"; then pass "missing proxy_read_timeout makes gen.py fail and name it"
else fail "a missing template variable must make gen.py fail (exit was $rc) and name the variable"; fi
cp -r values "$tmp/v2"; sed -i -E 's/^country:.*/country: NO/' "$tmp/v2/staging.yaml"
rc=0; "$py" gen.py staging --values "$tmp/v2" --out "$tmp/o2" > /dev/null 2>&1 || rc=$?
if (( rc != 0 )); then pass "unquoted country NO is rejected"; else fail "gen.py should refuse country: NO (a boolean), but exited 0"; fi
cp -r values "$tmp/v3"; sed -i -E 's/^api_version:.*/api_version: 1.10/' "$tmp/v3/staging.yaml"
rc=0; "$py" gen.py staging --values "$tmp/v3" --out "$tmp/o3" > /dev/null 2>&1 || rc=$?
if (( rc != 0 )); then pass "unquoted api_version 1.10 is rejected"; else fail "gen.py should refuse api_version: 1.10 (a float), but exited 0"; fi
echo "---"
if (( fails == 0 )); then echo "All checks passed."; else echo "$fails check(s) failed."; fi
exit $(( fails > 0 ))
