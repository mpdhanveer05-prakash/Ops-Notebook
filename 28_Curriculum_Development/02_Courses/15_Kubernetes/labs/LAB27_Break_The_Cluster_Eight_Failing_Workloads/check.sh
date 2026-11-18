#!/usr/bin/env bash
# C15-LAB27 check: all eight scenarios healthy and the incident notes name the right causes.
# Must FAIL after setup.sh and PASS after the fixes (or solution.sh).
set -uo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$HERE/files/lib.sh"
LAB_DIR="${LAB_DIR:-$HOME/c15-lab27}"
kubectl config use-context kind-c15-lab27 >/dev/null 2>&1 || { echo "FAIL cluster kind-c15-lab27 not found; run setup.sh"; exit 1; }
N=lab27

avail() { [ "$(kubectl -n $N get deploy "$1" -o jsonpath='{.status.availableReplicas}' 2>/dev/null)" = "$(kubectl -n $N get deploy "$1" -o jsonpath='{.spec.replicas}' 2>/dev/null)" ]; }
for pair in "S1 s1" "S2 s2" "S3 s3" "S4 s4" "S5 s5" "S7 s7" "S8 s8"; do
  set -- $pair
  if retry 18 5 avail "$2"; then pass "$1: deployment $2 is fully available"; else fail "$1: deployment $2 is not healthy"; fi
done
if kubectl -n $N get pod s6 >/dev/null 2>&1; then fail "S6: pod s6 still exists (stuck Terminating)"; else pass "S6: pod s6 is gone"; fi
addr=$(kubectl -n $N get endpointslices -l kubernetes.io/service-name=s8 -o jsonpath='{.items[*].endpoints[*].addresses[0]}' 2>/dev/null)
if [ -n "$addr" ]; then pass "S8: service s8 has endpoints ($addr)"; else fail "S8: service s8 has no endpoints"; fi
restarts=$(kubectl -n $N get pods -l app=s4 -o jsonpath='{.items[0].status.containerStatuses[0].lastState.terminated.reason}' 2>/dev/null)
if [ "$restarts" = "OOMKilled" ]; then fail "S4: the newest s4 pod was OOMKilled recently"; else pass "S4: no recent OOM kill on the current s4 pod"; fi

# ---- incident notes: each section needs real content and the right keyword ----
note() { # note N regex
  local sec
  sec=$(awk -v h="## S$1" '$0 ~ "^## S[0-9]" {p=($0==h)} p' "$LAB_DIR/incident.md" 2>/dev/null | tail -n +2)
  if [ "$(echo "$sec" | wc -w)" -lt 15 ]; then fail "note S$1 is missing or too short"; return; fi
  if echo "$sec" | grep -Eqi "$2"; then pass "note S$1 names the cause"; else fail "note S$1 does not name the cause (expected one of: $2)"; fi
}
if [ -f "$LAB_DIR/incident.md" ]; then
  note 1 'DB_HOST|environment variable|env var|exit code 1'
  note 2 'tag|manifest|not found|ErrImagePull|image'
  note 3 'secret|API_KEY|API_TOKEN|key'
  note 4 'OOM|137|memory limit|memory'
  note 5 'nodeSelector|node selector|disktype|FailedScheduling|label'
  note 6 'finalizer'
  note 7 'configmap|FailedMount|volume|mount'
  note 8 'selector|endpoint|label'
else fail "no $LAB_DIR/incident.md"; fi
finish
