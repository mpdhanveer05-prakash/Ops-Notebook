#!/usr/bin/env bash
# C13-LAB05 check: every fault folder must init, apply and then plan clean; the lock file needs several platforms;
# a second tool (when installed) must also pass on a clean copy; notes.md needs six sections.
# Broken-start lab: this script FAILS right after setup.sh and PASSES after solution.sh.
set -uo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
LAB_DIR="${LAB_DIR:-$HOME/c13-lab05}"
. "$HERE/files/lib.sh"
find_tools || exit 1
FAULTS="f1_cycle f2_foreach f3_constraints f4_lockfile f5_types f6_partial"
FAILS=0
pass() { echo "PASS $*"; }
fail() { echo "FAIL $*"; FAILS=$((FAILS + 1)); }

[ -d "$LAB_DIR" ] || { fail "$LAB_DIR missing (run setup.sh)"; exit 1; }

for d in $FAULTS; do
  cd "$LAB_DIR/$d" 2>/dev/null || { fail "$d: folder missing"; continue; }
  if ! "$TF" init -input=false -no-color >/dev/null 2>&1; then fail "$d: init fails ($TF)"; continue; fi
  if ! "$TF" apply -auto-approve -input=false -no-color >/dev/null 2>&1; then fail "$d: apply fails ($TF)"; continue; fi
  "$TF" plan -detailed-exitcode -input=false -no-color >/dev/null 2>&1
  RC=$?
  if [ "$RC" -eq 0 ]; then pass "$d: init, apply and a clean plan with $TF"; else fail "$d: plan after apply exits $RC (0 expected)"; fi
done

# F4: the lock file must now carry checksums for more than one platform
if [ -f "$LAB_DIR/f4_lockfile/.terraform.lock.hcl" ] && [ "$(grep -c 'h1:' "$LAB_DIR/f4_lockfile/.terraform.lock.hcl")" -ge 2 ]; then
  pass "f4_lockfile: lock file has checksums for several platforms"
else
  fail "f4_lockfile: lock file lacks multi-platform h1 checksums (use providers lock -platform=...)"
fi
# F6: nothing may stay tainted
if [ -f "$LAB_DIR/f6_partial/terraform.tfstate" ] && grep -q '"status": "tainted"' "$LAB_DIR/f6_partial/terraform.tfstate"; then
  fail "f6_partial: a resource is still tainted"
else
  pass "f6_partial: no tainted resources in state"
fi

# the other tool, on clean copies (no .terraform, no state, no lock file)
for T2 in $TOOLS; do
  [ "$T2" = "$TF" ] && continue
  for d in $FAULTS; do
    TMP="$(mktemp -d)"
    (cd "$LAB_DIR/$d" && tar --exclude='.terraform' --exclude='*.tfstate*' --exclude='.terraform.lock.hcl' --exclude='out' -cf - .) | tar -xf - -C "$TMP"
    if (cd "$TMP" && "$T2" init -input=false -no-color >/dev/null 2>&1 && "$T2" apply -auto-approve -input=false -no-color >/dev/null 2>&1 && "$T2" plan -detailed-exitcode -input=false -no-color >/dev/null 2>&1); then
      pass "$d: also clean with $T2 (fresh copy)"
    else
      fail "$d: fails with $T2 on a fresh copy"
    fi
    (cd "$TMP" && "$T2" destroy -auto-approve -input=false -no-color >/dev/null 2>&1)
    rm -rf "$TMP"
  done
done

# notes
if [ -f "$LAB_DIR/notes.md" ]; then
  N="$(grep -c '^## F[1-6]' "$LAB_DIR/notes.md")"
  W="$(wc -w < "$LAB_DIR/notes.md")"
  if [ "$N" -eq 6 ] && [ "$W" -ge 150 ]; then pass "notes.md has six fault sections ($W words)"; else fail "notes.md needs six '## F1'..'## F6' sections and about 150 words (found $N sections, $W words)"; fi
else
  fail "notes.md missing"
fi

if [ "${KEEP:-0}" != "1" ]; then
  for d in $FAULTS; do (cd "$LAB_DIR/$d" 2>/dev/null && "$TF" destroy -auto-approve -input=false -no-color >/dev/null 2>&1); done
fi
[ "$FAILS" -eq 0 ] && { echo "All checks passed."; exit 0; }
echo "$FAILS check(s) failed."; exit 1
