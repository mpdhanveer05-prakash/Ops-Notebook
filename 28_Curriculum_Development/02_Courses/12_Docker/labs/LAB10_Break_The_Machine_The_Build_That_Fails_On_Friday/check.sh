#!/usr/bin/env bash
# C12-LAB10 check. Static checks simulate each fault offline; the docker part runs ci.sh twice.
# After setup.sh this script must FAIL; after the fixes (or solution.sh) it must PASS.
set -uo pipefail
LAB_DIR="${LAB_DIR:-$HOME/c12-lab10}"
R="$LAB_DIR/repo"
FAILS=0; SKIPS=0
pass() { echo "PASS $*"; }
fail() { echo "FAIL $*"; FAILS=$((FAILS + 1)); }
skip() { echo "SKIP $*"; SKIPS=$((SKIPS + 1)); }
[ -f "$R/ci.sh" ] || { fail "run setup.sh first"; exit 1; }
cd "$R"
DF=services/orders/Dockerfile

# context from the last argument of the docker build line in ci.sh
ctx=$(grep -E '^docker build' ci.sh | head -1 | awk '{print $NF}')
[ -n "$ctx" ] || ctx=.
[ -f "$ctx/.dockerignore" ] && IGN="$ctx/.dockerignore" || IGN=""

# 1 COPY sources must exist inside the build context
missing=""; excluded=""
while read -r line; do
  set -- ${line#COPY }
  args=(); for a in "$@"; do case "$a" in --*) ;; *) args+=("$a") ;; esac; done
  n=${#args[@]}; [ "$n" -ge 2 ] || continue
  for ((i = 0; i < n - 1; i++)); do
    s="${args[$i]}"; s="${s%/}"
    case "$s" in .|\*|*"*"*) continue ;; esac
    [ -e "$ctx/$s" ] || missing="$missing $s"
    if [ -n "$IGN" ]; then
      while read -r e; do e="${e%/}"; [ -n "$e" ] || continue
        if [ "$s" = "$e" ] || [ "${s#"$e"/}" != "$s" ]; then excluded="$excluded $s"; fi
      done < <(tr -d '\r' < "$IGN")
    fi
  done
done < <(grep -E '^COPY ' "$DF" | grep -v -- '--from=')
if [ -z "$missing" ]; then pass "every COPY source exists in the build context ($ctx)"; else fail "COPY source(s) not found in the build context '$ctx':$missing"; fi
# 2 .dockerignore must not exclude a COPY source
if [ -z "$excluded" ]; then pass "no COPY source is excluded by .dockerignore"; else fail ".dockerignore excludes a COPY source:$excluded"; fi
# 3 cache order: manifests, npm ci, then source; no early COPY . .
ci_line=$(grep -n 'npm ci' "$DF" | head -1 | cut -d: -f1)
all_line=$(grep -n -E '^COPY( --[a-z]+=[^ ]+)* \. ' "$DF" | head -1 | cut -d: -f1)
if [ -n "$ci_line" ] && { [ -z "$all_line" ] || [ "$ci_line" -lt "$all_line" ]; }; then pass "npm ci runs before any COPY . ."; else fail "COPY . . comes before npm ci: every source change reinstalls dependencies"; fi
# 4 line endings
if [ "$(tr -cd '\r' < services/orders/docker-entrypoint.sh | wc -c)" -eq 0 ]; then pass "entrypoint uses LF line endings"; else fail "docker-entrypoint.sh has CRLF line endings"; fi
if [ -f .gitattributes ] && grep -Eq '\*\.sh +text +eol=lf' .gitattributes; then pass ".gitattributes pins *.sh to LF"; else fail "add .gitattributes with: *.sh text eol=lf"; fi
# 5 ownership for the non-root user
if grep -Eq '^USER +[^ ]+' "$DF" && ! grep -Eq '^USER +(root|0)' "$DF"; then
  if grep -q 'chown' "$DF" && grep -q '/app/data' "$DF"; then pass "non-root USER and /app/data is created and chowned"; else fail "USER is non-root but /app/data is not created and chowned for it"; fi
else
  pass "no non-root USER (nothing to chown)"
fi
# 6 healthcheck target must not be a foreign-architecture binary
probe=$(grep -E '^HEALTHCHECK' "$DF" | grep -oE '/app/[^" ]+' | head -1)
pf="services/orders/${probe#/app/}"
magic=$(head -c 4 "$pf" 2>/dev/null | od -An -tx1 | tr -d ' \n')
if [ -n "$probe" ] && [ -f "$pf" ] && [ "$magic" != "7f454c46" ]; then pass "HEALTHCHECK runs a script, not a foreign binary ($probe)"; else fail "HEALTHCHECK target '$probe' is an ELF binary for another architecture (or missing)"; fi

# ---- docker checks ----
if ! command -v docker >/dev/null 2>&1 || ! docker info >/dev/null 2>&1; then
  skip "docker not available: clean build, healthy container and warm-build time NOT verified"
else
  if bash ci.sh >/tmp/c12-lab10-run1.log 2>&1; then pass "ci.sh: clean build and healthy container"; else fail "ci.sh failed (see /tmp/c12-lab10-run1.log)"; fi
  t0=$(date +%s)
  bash ci.sh >/tmp/c12-lab10-run2.log 2>&1 || true
  t1=$(date +%s)
  warm=$((t1 - t0))
  if [ "$warm" -lt 20 ]; then pass "second (warm) run took ${warm}s (under 20 s)"; else fail "second run took ${warm}s, expected under 20 s"; fi
  step=$(grep -E '^#[0-9]+ \[.*npm ci' /tmp/c12-lab10-run2.log | head -1 | sed -E 's/^#([0-9]+) .*/\1/')
  if [ -n "$step" ] && grep -Eq "^#$step CACHED" /tmp/c12-lab10-run2.log; then pass "npm ci step is CACHED on the second run"; else fail "npm ci step was not CACHED on the second run (cache is being busted)"; fi
fi
echo "---"
if [ "$FAILS" -eq 0 ]; then echo "RESULT: all executed checks passed ($SKIPS skipped)"; else echo "RESULT: $FAILS check(s) failed ($SKIPS skipped)"; fi
exit $((FAILS > 0))
