#!/usr/bin/env bash
# C15-LAB29 check: Argo CD installed, all Applications Synced and Healthy, self-heal on, Git revert in history.
# Run with --cleaned after cleanup.sh to confirm nothing is left.
set -uo pipefail
LAB_DIR="$(cd "$(dirname "$0")" && pwd)"
FAILS=0
pass() { echo "PASS $*"; }
fail() { echo "FAIL $*"; FAILS=$((FAILS + 1)); }

if [ "${1:-}" = "--cleaned" ]; then
  if kind get clusters 2>/dev/null | grep -qx c15-gitops; then fail "kind cluster c15-gitops still exists"; else pass "kind cluster c15-gitops removed"; fi
  [ ! -d "$LAB_DIR/.work" ] && pass "working copy removed" || fail "working copy .work still exists"
  [ "$FAILS" -eq 0 ] && exit 0 || exit 1
fi

K="kubectl --context kind-c15-gitops"
for d in argocd-server argocd-repo-server argocd-applicationset-controller; do
  if [ "$($K -n argocd get deployment "$d" -o jsonpath='{.status.availableReplicas}' 2>/dev/null)" -ge 1 ] 2>/dev/null; then
    pass "deployment $d available"
  else fail "deployment $d is not available"; fi
done

for app in root platform-addons brewbase-dev brewbase-staging; do
  st="$($K -n argocd get application "$app" -o jsonpath='{.status.sync.status}/{.status.health.status}' 2>/dev/null || true)"
  if [ "$st" = "Synced/Healthy" ]; then pass "application $app is Synced/Healthy"; else fail "application $app is '${st:-missing}' (want Synced/Healthy)"; fi
done

for pair in "brewbase-dev 1" "brewbase-staging 2"; do
  set -- $pair
  got="$($K -n "$1" get deployment web -o jsonpath='{.status.readyReplicas}' 2>/dev/null || true)"
  if [ "$got" = "$2" ]; then pass "$1/web has $2 ready replica(s)"; else fail "$1/web ready replicas '${got:-none}' (want $2)"; fi
done

sh_="$($K -n argocd get application brewbase-dev -o jsonpath='{.spec.syncPolicy.automated.selfHeal}' 2>/dev/null || true)"
[ "$sh_" = "true" ] && pass "brewbase-dev has selfHeal enabled" || fail "brewbase-dev selfHeal is '${sh_:-unset}'"

track="$($K -n brewbase-dev get deployment web -o go-template='{{index .metadata.annotations "argocd.argoproj.io/tracking-id"}}' 2>/dev/null || true)"
if [ -n "$track" ] && [ "$track" != "<no value>" ]; then pass "web is tracked by Argo CD (annotation tracking)"; else fail "web has no Argo CD tracking-id annotation"; fi

$K get namespace brewbase-platform >/dev/null 2>&1 && pass "namespace brewbase-platform exists (sync wave -1)" || fail "namespace brewbase-platform missing"

if [ -d "$LAB_DIR/.work/fleet/.git" ] && git -C "$LAB_DIR/.work/fleet" log --format=%s | grep -q '^Revert'; then
  pass "Git history contains a revert commit"
else fail "no revert commit found in the working copy's history"; fi

if [ "$FAILS" -eq 0 ]; then echo "All checks passed."; exit 0; fi
echo "$FAILS check(s) failed."; exit 1
