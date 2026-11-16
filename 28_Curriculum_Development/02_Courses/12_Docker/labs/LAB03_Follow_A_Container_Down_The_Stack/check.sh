#!/usr/bin/env bash
# C12-LAB03 check. Part A always; Part B when docker is usable. REQUIRE_DOCKER=1 makes a skipped Part B a failure.
set -uo pipefail
LAB_DIR="${LAB_DIR:-$HOME/c12-lab03}"
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
FAILS=0
pass() { echo "PASS $*"; }
fail() { echo "FAIL $*"; FAILS=$((FAILS + 1)); }
if python3 -c 'import sys' >/dev/null 2>&1; then PY=python3; else PY=python; fi

if [ "${1:-}" = "--cleaned" ]; then
  [ ! -d "$LAB_DIR" ] && pass "working folder removed" || fail "$LAB_DIR still exists"
  if command -v docker >/dev/null 2>&1 && docker info >/dev/null 2>&1; then
    left="$(docker ps -a --filter 'name=c12-lab03-' --format '{{.Names}}')"
    [ -z "$left" ] && pass "no c12-lab03-* containers remain" || fail "containers remain: $left"
  fi
  [ "$FAILS" -eq 0 ]; exit $?
fi

T="$LAB_DIR/trace.txt"
if [ ! -f "$T" ] || [ ! -d "$LAB_DIR/sample" ]; then fail "run setup.sh first (missing trace.txt or sample layout)"; exit 1; fi
tv() { grep "^$1=" "$T" | head -n 1 | cut -d= -f2- | tr -d ' \r'; }

# ---- Part A: recompute from the sample layout
if A="$("$PY" "$HERE/files/oci_inspect.py" "$LAB_DIR/sample" --kv)"; then pass "sample layout: every blob verifies"; else fail "sample layout does not verify (regenerate with setup.sh)"; fi
av() { printf '%s\n' "$A" | grep "^$1=" | head -n 1 | cut -d= -f2-; }
for pair in "a_index_sha256:index_sha256" "a_manifest_digest:manifest_digest" "a_config_digest:config_digest" "a_layer_count:layer_count"; do
  k="${pair%%:*}"; src="${pair##*:}"
  got="$(tv "$k")"; want="$(av "$src")"
  if [ -z "$got" ]; then fail "$k is empty"; elif [ "$got" = "$want" ]; then pass "$k matches the layout"; else fail "$k is '$got' but the layout gives '$want'"; fi
done

WORDS=$(wc -w < "$LAB_DIR/note.md" 2>/dev/null || echo 0)
if [ "$WORDS" -ge 120 ] && [ "$WORDS" -le 220 ]; then pass "note.md has $WORDS words"; else fail "note.md needs 120 to 200 words (has $WORDS)"; fi

# ---- Part B
if [ -z "$(tv b_container_id)" ]; then
  if [ "${REQUIRE_DOCKER:-0}" = "1" ]; then fail "Part B is empty and REQUIRE_DOCKER=1"; else echo "SKIP Part B: b_container_id is empty (no Docker). Part B was not verified."; fi
  [ "$FAILS" -eq 0 ]; exit $?
fi
id="$(tv b_container_id)"
if printf '%s' "$id" | grep -Eq '^[0-9a-f]{64}$'; then pass "b_container_id is a full 64-hex ID"; else fail "b_container_id must be the full 64-hex container ID"; fi
d="$(tv b_docker_pid)"; c="$(tv b_ctr_pid)"; r="$(tv b_runc_pid)"; s="$(tv b_shim_child_pid)"
if [ -n "$d" ] && [ "$d" = "$c" ] && [ "$d" = "$r" ] && [ "$d" = "$s" ]; then pass "Docker, containerd, runc and the shim's child report the same PID ($d)"; else fail "PIDs differ: docker=$d ctr=$c runc=$r shim_child=$s"; fi
case "$(tv b_bundle)" in /run/containerd/*/moby/*) pass "bundle path looks right";; *) fail "b_bundle should be a path under /run/containerd/.../moby/<id>";; esac
ns="$(tv b_namespace_count)"
if [ -n "$ns" ] && [ "$ns" -ge 5 ] 2>/dev/null; then pass "config.json lists $ns namespaces"; else fail "b_namespace_count should be 5 or more, got '$ns'"; fi
case "$(tv b_image_store)" in classic|containerd) pass "image store recorded";; *) fail "b_image_store must be classic or containerd";; esac
case "$(tv b_save_manifest_mediatype)" in *manifest*) pass "docker save manifest media type recorded";; *) fail "b_save_manifest_mediatype should name a manifest media type (or none only for very old Docker)";; esac
if docker info >/dev/null 2>&1 && [ "$(docker inspect --format '{{.State.Running}}' c12-lab03-web 2>/dev/null)" = "true" ]; then
  live="$(docker inspect --format '{{.Id}}' c12-lab03-web)"; lp="$(docker inspect --format '{{.State.Pid}}' c12-lab03-web)"
  [ "$live" = "$id" ] && pass "container ID matches the live container" || fail "ID differs from the live c12-lab03-web"
  [ "$lp" = "$d" ] && pass "PID matches the live container" || fail "PID $d differs from live PID $lp"
else
  echo "NOTE c12-lab03-web is not running or docker is not usable: live comparison skipped"
fi
[ "$FAILS" -eq 0 ]
