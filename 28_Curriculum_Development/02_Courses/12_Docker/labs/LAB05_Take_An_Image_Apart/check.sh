#!/usr/bin/env bash
# C12-LAB05 check. Part A always; Part B when docker is usable. REQUIRE_DOCKER=1 makes a skipped Part B a failure.
set -uo pipefail
LAB_DIR="${LAB_DIR:-$HOME/c12-lab05}"
NODE_IMAGE="${NODE_IMAGE:-node:24-alpine}"
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
FAILS=0
pass() { echo "PASS $*"; }
fail() { echo "FAIL $*"; FAILS=$((FAILS + 1)); }
if python3 -c 'import sys' >/dev/null 2>&1; then PY=python3; else PY=python; fi

if [ "${1:-}" = "--cleaned" ]; then
  [ ! -d "$LAB_DIR" ] && pass "working folder removed" || fail "$LAB_DIR still exists"
  if docker info >/dev/null 2>&1; then
    imgs="$(docker image ls c12-lab05 --format '{{.Repository}}:{{.Tag}}')"
    [ -z "$imgs" ] && pass "no c12-lab05 images remain" || fail "images remain: $imgs"
  else
    echo "NOTE docker not usable: image cleanup not verified"
  fi
  [ "$FAILS" -eq 0 ]; exit $?
fi

A="$LAB_DIR/answers.txt"
if [ ! -f "$A" ] || [ ! -f "$LAB_DIR/refs.txt" ]; then fail "run setup.sh first"; exit 1; fi
av() { grep "^$1=" "$A" | head -n 1 | cut -d= -f2- | tr -d ' \r'; }

# ---- Part A
if "$PY" "$HERE/files/imageref.py" --selftest >/dev/null; then pass "reference parser self-test"; else fail "reference parser self-test failed"; fi
EXP="$("$PY" "$HERE/files/imageref.py" --file "$LAB_DIR/refs.txt" --kv | tr -d '\r')"
while IFS='=' read -r key want; do
  [ -n "$key" ] || continue
  got="$(av "$key")"
  if [ -z "$got" ]; then fail "$key is empty"; elif [ "$got" = "$want" ]; then pass "$key = $got"; else fail "$key is '$got' but the rules give '$want'"; fi
done <<< "$EXP"
W=$(wc -w < "$LAB_DIR/explain.md" 2>/dev/null || echo 0)
if [ "$W" -ge 120 ] && [ "$W" -le 260 ]; then pass "explain.md has $W words"; else fail "explain.md needs 120 to 220 words (has $W)"; fi
for term in "digest" "tag" "Bitnami"; do
  if grep -qi "$term" "$LAB_DIR/explain.md" 2>/dev/null; then pass "explain.md mentions $term"; else fail "explain.md should mention $term"; fi
done

# ---- Part B
if [ -z "$(av b_index_digest)" ]; then
  if [ "${REQUIRE_DOCKER:-0}" = "1" ]; then fail "Part B is empty and REQUIRE_DOCKER=1"; else echo "SKIP Part B: b_index_digest is empty (no Docker). Part B was not verified."; fi
  [ "$FAILS" -eq 0 ]; exit $?
fi
for k in b_index_digest b_amd64_digest b_arm64_digest; do
  if printf '%s' "$(av $k)" | grep -Eq '^sha256:[0-9a-f]{64}$'; then pass "$k is a sha256 digest"; else fail "$k must be sha256:<64 hex>"; fi
done
if [ "$(av b_amd64_digest)" != "$(av b_arm64_digest)" ]; then pass "amd64 and arm64 manifests differ"; else fail "amd64 and arm64 digests must differ"; fi
if [ "$(av b_index_digest)" != "$(av b_amd64_digest)" ]; then pass "index digest differs from the platform manifest digest"; else fail "index digest must differ from the amd64 manifest digest"; fi
[ "$(av b_retag_same_id)" = "yes" ] && pass "re-tagged image has the same ID" || fail "b_retag_same_id should be yes"
x="$(av b_derived_extra_layers)"
if [ -n "$x" ] && [ "$x" -ge 1 ] 2>/dev/null; then pass "derived image adds $x layer(s)"; else fail "b_derived_extra_layers should be 1 or more"; fi
if [ "$(av b_shared_layers)" = "$(av b_layers_amd64)" ] && [ -n "$(av b_shared_layers)" ]; then pass "derived image shares all base layers"; else fail "b_shared_layers should equal b_layers_amd64"; fi
if docker info >/dev/null 2>&1 && docker image inspect c12-lab05:derived >/dev/null 2>&1 && docker image inspect "$NODE_IMAGE" >/dev/null 2>&1; then
  CMP="$("$HERE/files/compare_layers.sh" "$NODE_IMAGE" c12-lab05:derived)"
  cv() { printf '%s\n' "$CMP" | tr ' ' '\n' | grep "^$1=" | cut -d= -f2; }
  [ "$(cv shared_prefix)" = "$(av b_shared_layers)" ] && pass "b_shared_layers matches the live images" || fail "b_shared_layers is $(av b_shared_layers) but live value is $(cv shared_prefix)"
  [ "$(( $(cv derived_layers) - $(cv base_layers) ))" = "$x" ] && pass "b_derived_extra_layers matches the live images" || fail "b_derived_extra_layers differs from the live images"
else
  echo "NOTE live image comparison skipped (docker or images not available)"
fi
[ "$FAILS" -eq 0 ]
