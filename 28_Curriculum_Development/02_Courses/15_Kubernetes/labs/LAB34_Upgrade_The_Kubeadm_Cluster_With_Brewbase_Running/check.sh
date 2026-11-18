#!/usr/bin/env bash
# C15-LAB34 check (run on cp1 with sudo available): every node on the target version, load loop clean, certificates fresh, runbook present.
# Usage: ./check.sh 1.37 [path/to/load.summary] [path/to/RUNBOOK.md]
set -uo pipefail
TARGET="${1:?usage: $0 TARGET_MINOR [load.summary] [RUNBOOK.md]}"
SUMMARY="${2:-load.summary}"
RUNBOOK="${3:-RUNBOOK.md}"
FAILS=0
pass() { echo "PASS $*"; }
fail() { echo "FAIL $*"; FAILS=$((FAILS + 1)); }

bad="$(kubectl get nodes -o jsonpath='{range .items[*]}{.metadata.name}={.status.nodeInfo.kubeletVersion}{"\n"}{end}' | grep -v "=v${TARGET}\." || true)"
[ -z "$bad" ] && pass "all nodes run kubelet v${TARGET}.x" || fail "nodes not on v${TARGET}.x: $(echo "$bad" | tr '\n' ' ')"
nr="$(kubectl get nodes --no-headers | awk '$2 != "Ready" {print $1}' | tr '\n' ' ')"
[ -z "$nr" ] && pass "all nodes Ready and schedulable" || fail "nodes not Ready: $nr"
kubectl get nodes --no-headers | grep -q SchedulingDisabled && fail "a node is still cordoned" || pass "no node is cordoned"

apiv="$(kubectl version -o json 2>/dev/null | python3 -c 'import sys,json; print(json.load(sys.stdin)["serverVersion"]["minor"])' 2>/dev/null || true)"
[ "${apiv%%+}" = "${TARGET#*.}" ] && pass "API server minor is ${apiv}" || fail "API server minor '${apiv:-unknown}' (want ${TARGET#*.})"

ready="$(kubectl -n brewbase get deploy web -o jsonpath='{.status.readyReplicas}' 2>/dev/null || true)"
[ "$ready" = "3" ] && pass "Brewbase web has 3 ready replicas" || fail "Brewbase web ready replicas '${ready:-none}' (want 3)"

if [ -f "$SUMMARY" ]; then
  . "$SUMMARY" 2>/dev/null || true
  if [ "${failed:-x}" = "0" ] && [ "${ok:-0}" -gt 100 ]; then pass "load loop: ${ok} requests, 0 failed"; else fail "load loop summary: ok=${ok:-?} failed=${failed:-?}"; fi
else fail "no load summary at $SUMMARY (stop the loop with Ctrl+C to write it)"; fi

end="$(sudo openssl x509 -enddate -noout -in /etc/kubernetes/pki/apiserver.crt 2>/dev/null | cut -d= -f2)"
if [ -n "$end" ] && [ "$(date -d "$end" +%s)" -gt "$(date -d '+300 days' +%s)" ]; then pass "API server certificate valid beyond 300 days ($end)"; else fail "API server certificate expiry '${end:-unreadable}' is within 300 days"; fi

if [ -f "$RUNBOOK" ]; then
  miss=""; for h in "Scope" "Pre-checks" "Steps" "Verification" "Rollback" "After"; do grep -qi "^#.*$h" "$RUNBOOK" || miss="$miss $h"; done
  [ -z "$miss" ] && pass "runbook has all six sections" || fail "runbook is missing:$miss"
else fail "runbook not found at $RUNBOOK"; fi

if [ "$FAILS" -eq 0 ]; then echo "All checks passed."; exit 0; fi
echo "$FAILS check(s) failed."; exit 1
