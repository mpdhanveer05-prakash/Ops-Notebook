#!/usr/bin/env bash
# C11-LAB25 check: six static rules over .github/workflows (grep and awk only), then zizmor and actionlint if installed.
# Static rules are heuristics: they find the six planted weaknesses, not every possible one.
set -uo pipefail
LAB_DIR="${LAB_DIR:-$HOME/c11-lab25}"
FAILS=0
pass() { echo "PASS $*"; }
fail() { echo "FAIL $*"; FAILS=$((FAILS + 1)); }
W="$LAB_DIR/.github/workflows"
[ -d "$W" ] || { echo "FAIL no $W (run setup.sh)"; exit 1; }
shopt -s nullglob
FILES=("$W"/*.yml "$W"/*.yaml)
[ "${#FILES[@]}" -gt 0 ] || { echo "FAIL no workflow files"; exit 1; }

# 1. script injection: untrusted event text used directly in a command (an env: mapping line is fine)
if grep -hE '\$\{\{ *github\.(event\.(issue|pull_request|comment|review)\.(title|body)|head_ref|event\.pull_request\.head\.ref)' "${FILES[@]}" 2>/dev/null | grep -vE '^[[:space:]]+[A-Za-z_]+:[[:space:]]*\$\{\{' | grep -q .; then
  fail "1 script injection: untrusted event text is used inside a command (pass it through env)"
else pass "1 no untrusted event text in commands"; fi

# 2. pull_request_target must not check out or run fork code
bad=0
for f in "${FILES[@]}"; do
  if grep -q 'pull_request_target' "$f" && grep -qE 'ref:[[:space:]]*\$\{\{ *github\.event\.pull_request\.head' "$f"; then bad=1; fi
done
[ "$bad" -eq 0 ] && pass "2 no pull_request_target workflow checks out fork code" || fail "2 pull_request_target checks out the fork head (poisoned pipeline execution)"

# 3. permissions: no write-all, and every workflow declares permissions
if grep -qE 'permissions:[[:space:]]*write-all' "${FILES[@]}" 2>/dev/null; then fail "3 permissions: write-all found"; else pass "3 no write-all"; fi
for f in "${FILES[@]}"; do grep -qE '^permissions:' "$f" || fail "3 $(basename "$f") has no top-level permissions block (the default may be wider than needed)"; done

# 4. every uses: must be a local path or pinned to a full 40-character commit SHA
unpinned="$(grep -hE '^[[:space:]]*-?[[:space:]]*uses:' "${FILES[@]}" | grep -vE 'uses:[[:space:]]*\./' | grep -vE '@[0-9a-f]{40}([[:space:]]|$)' || true)"
[ -z "$unpinned" ] && pass "4 every action is pinned to a full commit SHA" || fail "4 actions not pinned to a SHA: $(echo "$unpinned" | tr -s ' ' | tr '\n' ';')"

# 5. secrets (other than GITHUB_TOKEN) must not reach workflows that run on pull_request
bad=0
for f in "${FILES[@]}"; do
  if grep -qE '^[[:space:]]+pull_request(_target)?:|^on:.*pull_request' "$f" && grep -E 'secrets\.' "$f" | grep -vq 'secrets\.GITHUB_TOKEN'; then bad=1; fi
done
[ "$bad" -eq 0 ] && pass "5 no secrets in pull-request-triggered workflows" || fail "5 a secret is available to a pull-request-triggered job"

# 6. self-hosted runners must not run pull-request jobs
bad=0
for f in "${FILES[@]}"; do
  if grep -qE '^[[:space:]]+pull_request(_target)?:|^on:.*pull_request' "$f" && grep -q 'self-hosted' "$f"; then bad=1; fi
done
[ "$bad" -eq 0 ] && pass "6 no self-hosted runner on pull-request jobs" || fail "6 a self-hosted runner label is used in a pull-request-triggered workflow"

# optional real analysers
if command -v actionlint >/dev/null 2>&1; then
  if (cd "$LAB_DIR" && actionlint) >/dev/null 2>&1; then pass "actionlint reports no problems"; else fail "actionlint reports problems (run it in $LAB_DIR)"; fi
else echo "SKIP actionlint is not installed"; fi
if command -v zizmor >/dev/null 2>&1; then
  if (cd "$LAB_DIR" && zizmor --min-severity=high .github/workflows) >/dev/null 2>&1; then pass "zizmor reports no high-severity findings"; else fail "zizmor reports high-severity findings (run it in $LAB_DIR)"; fi
else echo "SKIP zizmor is not installed"; fi

[ "$FAILS" -eq 0 ] && echo "ALL CHECKS PASSED" || echo "$FAILS check(s) failed"
exit $((FAILS > 0))
