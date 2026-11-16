#!/usr/bin/env bash
# C12-LAB09 check. Static checks always run; bake, registry and imagetools checks need docker.
set -uo pipefail
LAB_DIR="${LAB_DIR:-$HOME/c12-lab09}"
FAILS=0; SKIPS=0
pass() { echo "PASS $*"; }
fail() { echo "FAIL $*"; FAILS=$((FAILS + 1)); }
skip() { echo "SKIP $*"; SKIPS=$((SKIPS + 1)); }
[ -d "$LAB_DIR/orders-api" ] || { fail "run setup.sh first"; exit 1; }
BK="$LAB_DIR/docker-bake.hcl"; LINT="$LAB_DIR/lint/Dockerfile"; RES="$LAB_DIR/results.csv"

# ---- bake file (static) ----
if [ -f "$BK" ]; then
  pass "docker-bake.hcl exists"
  grep -Eq '^target +"orders-api"' "$BK" && pass "target orders-api" || fail "define target \"orders-api\""
  grep -Eq '^target +"inventory-api"' "$BK" && pass "target inventory-api" || fail "define target \"inventory-api\""
  grep -Eq '^group +"default"' "$BK" && pass "group default" || fail "define group \"default\" listing both targets"
  grep -Eq '^variable +"' "$BK" && pass "a variable is declared" || fail "declare at least one variable (for example REGISTRY or TAG)"
  grep -q 'linux/amd64' "$BK" && grep -q 'linux/arm64' "$BK" && pass "platforms include amd64 and arm64" || fail "platforms must include linux/amd64 and linux/arm64"
  grep -Eq 'inherits' "$BK" && pass "inheritance used" || fail "use inherits to avoid repeating platforms"
  grep -Eq ':latest' "$BK" && fail "do not tag with :latest" || pass "no :latest tag"
else
  fail "docker-bake.hcl missing in $LAB_DIR"
fi
# ---- cross-compile pattern (static, given Dockerfile) ----
grep -q 'BUILDPLATFORM' "$LAB_DIR/inventory-api/Dockerfile" && pass "inventory Dockerfile cross-compiles with BUILDPLATFORM" || fail "inventory-api/Dockerfile should pin the SDK stage with --platform=\$BUILDPLATFORM"
# ---- lint Dockerfile (static): none of the seeded problems may remain ----
if [ -f "$LINT" ]; then
  grep -Eq '^FROM .* as ' "$LINT" && fail "lint: lowercase 'as' in FROM (FromAsCasing)" || pass "lint: FROM ... AS casing"
  grep -Eq '^MAINTAINER' "$LINT" && fail "lint: MAINTAINER is deprecated (use a LABEL)" || pass "lint: no MAINTAINER"
  grep -Eq '^ENV +[A-Za-z_]+ +[^=]' "$LINT" && fail "lint: ENV key value form (LegacyKeyValueFormat), use key=value" || pass "lint: ENV uses key=value"
  grep -Eq '^WORKDIR +[^/$]' "$LINT" && fail "lint: relative WORKDIR (WorkdirRelativePath)" || pass "lint: WORKDIR is absolute"
  grep -Eq '^CMD +[^[]' "$LINT" && fail "lint: shell-form CMD (JSONArgsRecommended)" || pass "lint: CMD in exec form"
  undefined=0
  for v in $(grep -oE '\$\{?[A-Z_]+' "$LINT" | tr -d '${' | sort -u); do
    grep -Eq "^(ARG|ENV) +$v([= ]|\$)" "$LINT" || undefined=1
  done
  [ "$undefined" = 0 ] && pass "lint: every \$VARIABLE is defined by ARG or ENV" || fail "lint: a variable is used but never defined (UndefinedVar)"
else
  fail "lint/Dockerfile missing"
fi
# ---- results ----
val() { awk -F, -v k="$1" '$1==k {print $2}' "$RES" 2>/dev/null | tr -d ' \r'; }
if [ -f "$RES" ] && printf '%s' "$(val emulated_arm64_seconds)" | grep -Eq '^[0-9]+([.][0-9]+)?$' && printf '%s' "$(val cross_arm64_seconds)" | grep -Eq '^[0-9]+([.][0-9]+)?$'; then
  pass "results.csv has both timings"
else
  fail "results.csv needs numeric emulated_arm64_seconds and cross_arm64_seconds"
fi

# ---- docker checks ----
if ! command -v docker >/dev/null 2>&1 || ! docker info >/dev/null 2>&1; then
  skip "docker not available: bake --print, registry contents, imagetools platforms and docker build --check NOT verified"
else
  cd "$LAB_DIR"
  if docker buildx bake --print >/dev/null 2>&1; then pass "docker buildx bake --print parses the file"; else fail "docker buildx bake --print failed"; fi
  for img in orders-api inventory-api; do
    out=$(docker buildx imagetools inspect "localhost:5001/$img:lab" 2>&1 || true)
    if printf '%s' "$out" | grep -q 'linux/amd64' && printf '%s' "$out" | grep -q 'linux/arm64'; then pass "$img in the local registry has amd64 and arm64"; else fail "$img: imagetools does not show both platforms (run docker buildx bake --push)"; fi
  done
  if docker build --check "$LAB_DIR/lint" >/dev/null 2>&1; then pass "docker build --check reports no warnings for lint/"; else fail "docker build --check still reports warnings for lint/"; fi
fi
echo "---"
if [ "$FAILS" -eq 0 ]; then echo "RESULT: all executed checks passed ($SKIPS skipped)"; else echo "RESULT: $FAILS check(s) failed ($SKIPS skipped)"; fi
exit $((FAILS > 0))
